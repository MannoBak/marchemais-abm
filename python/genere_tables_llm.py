"""
Générateur Multi-LLM (OpenRouter) des tables de décisions pour les traders IA.

Architecture :
- Espace d'états : 3 (prix_relatif) x 3 (tendance) x 3 (stock) x 3 (saison) = 81 états.
- 3 LLMs hétérogènes interrogés via OpenRouter (familles distinctes : Google, OpenAI, Meta/Mistral).
- 4ème couche « ensemble » : agrégation robuste (médiane + lissage) + calcul du désaccord inter-LLMs.
- Traçabilité complète : journal JSONL (prompts, réponses brutes, latence, modèle exact)
  et export CSV prêt pour GAMA (`gama/includes/table_decisions_llm.csv`).
"""

from __future__ import annotations

import itertools
import json
import os
import re
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import numpy as np
import pandas as pd
from dotenv import load_dotenv
from openai import OpenAI

PROJECT_ROOT = Path(__file__).resolve().parents[1]
load_dotenv(PROJECT_ROOT / ".env")
load_dotenv(PROJECT_ROOT.parent / ".env")

PRIX_ETATS = ["bas", "normal", "haut"]
TENDANCES = ["baisse", "stable", "hausse"]
STOCKS = ["vide", "moyen", "plein"]
SAISONS = ["recolte", "post_recolte", "soudure"]

# 3 familles distinctes sur OpenRouter (rapides, économiques, support JSON solide)
MODELES_DEFAULT = {
    # Variante gratuite pour éviter tout débit OpenRouter pendant le développement.
    # Le profil NVIDIA remplace le profil Google/Gemini payant.
    "llm_1": "nvidia/nemotron-3.5-super-vl:free",
    "llm_2": "openai/gpt-4o-mini",
    "llm_3": "meta-llama/llama-3.3-70b-instruct",
}

# Modèles gratuits OpenRouter : 20 requêtes/minute et souvent 50/jour.
# On garde une marge sous le plafond quotidien pour éviter les erreurs de quota.
MIN_REQUEST_INTERVAL_S = float(os.getenv("OPENROUTER_MIN_INTERVAL_S", "3.2"))
MAX_NEW_FREE_CALLS = int(os.getenv("OPENROUTER_FREE_CALLS_PER_RUN", "45"))

SYSTEM_PROMPT = (
    "Tu es un négociant professionnel de maïs blanc opérant entre la zone de production "
    "(Boucle du Mouhoun) et les marchés urbains (Ouagadougou, Bobo-Dioulasso) au Burkina Faso.\n"
    "Contexte économique réel : récolte d'octobre à décembre (prix bas, forte offre), "
    "post-récolte de janvier à mai (hausse progressive), soudure de juin à septembre (prix hauts, offre rare). "
    "Le coût de transport est d'environ 25-32 FCFA/kg et la perte hebdomadaire de stockage est de 0,15 %.\n"
    "Pour l'état de marché décrit, choisis ta politique hebdomadaire optimale et réponds "
    "UNIQUEMENT par un objet JSON valide avec exactement ces 4 clés :\n"
    '- "marge_cible": nombre entre 0.02 et 0.30 (marge visée sur le prix de revient)\n'
    '- "fraction_capital": nombre entre 0.0 et 1.0 (part de ta trésorerie engagée en achats cette semaine)\n'
    '- "taux_destockage": nombre entre 0.05 et 1.0 (part de ton stock mise en vente en ville cette semaine)\n'
    '- "justification": phrase courte (max 20 mots) expliquant ton choix.'
)


def parse_json_response(text: str) -> dict[str, Any]:
    """Extrait l'objet JSON même si le modèle l'entoure de balises markdown."""
    cleaned = text.strip()
    m = re.search(r"\{.*\}", cleaned, flags=re.DOTALL)
    if m:
        cleaned = m.group(0)
    data = json.loads(cleaned)
    marge = float(np.clip(float(data["marge_cible"]), 0.02, 0.30))
    frac = float(np.clip(float(data["fraction_capital"]), 0.0, 1.0))
    dest = float(np.clip(float(data["taux_destockage"]), 0.05, 1.0))
    justif = str(data.get("justification", "")).strip()[:200]
    return {
        "marge_cible": round(marge, 4),
        "fraction_capital": round(frac, 4),
        "taux_destockage": round(dest, 4),
        "justification": justif,
    }


def query_one_state(
    client: OpenAI,
    profil: str,
    model_id: str,
    etat: tuple[str, str, str, str],
    temperature: float = 0.2,
    retries: int = 2,
) -> dict[str, Any]:
    prix_rel, tendance, stock, saison = etat
    user_msg = (
        f"État du marché : prix de destination = {prix_rel} (par rapport à sa moyenne annuelle), "
        f"tendance récente sur 4 semaines = {tendance}, "
        f"ton niveau de stock actuel = {stock}, "
        f"saison = {saison}. "
        "Quelle politique (marge_cible, fraction_capital, taux_destockage) adoptes-tu ?"
    )
    last_err = None
    for attempt in range(retries):
        time.sleep(MIN_REQUEST_INTERVAL_S)
        t0 = time.time()
        try:
            resp = client.chat.completions.create(
                model=model_id,
                temperature=temperature,
                # Nemotron may spend its output budget on reasoning and return no JSON.
                max_tokens=800,
                # Pass OpenRouter-specific fields through the OpenAI Python SDK.
                extra_body={
                    "reasoning": {"max_tokens": 128, "exclude": True}
                },
                response_format={"type": "json_object"},
                messages=[
                    {"role": "system", "content": SYSTEM_PROMPT},
                    {"role": "user", "content": user_msg},
                ],
                extra_headers={
                    "HTTP-Referer": os.getenv("OPENROUTER_SITE_URL", "https://epo.bf"),
                    "X-Title": os.getenv("OPENROUTER_APP_NAME", "MarcheMais-GAMA-MultiLLM"),
                },
            )
            choice = resp.choices[0]
            raw = choice.message.content or ""
            usage = getattr(resp, "usage", None)
            parsed = parse_json_response(raw)
            return {
                "profil": profil,
                "modele": model_id,
                "modele_servi": getattr(resp, "model", model_id),
                "prix_relatif": prix_rel,
                "tendance": tendance,
                "stock": stock,
                "saison": saison,
                **parsed,
                "statut": "ok",
                "latence_s": round(time.time() - t0, 2),
                "reponse_brute": raw,
                "finish_reason": getattr(choice, "finish_reason", None),
                "completion_tokens": getattr(usage, "completion_tokens", None),
                "timestamp_utc": datetime.now(timezone.utc).isoformat(),
                "attempts": attempt + 1,
            }
        except Exception as exc:
            last_err = f"{type(exc).__name__}: {exc}"
            status_code = getattr(exc, "status_code", None)
            if status_code == 429 and model_id.endswith(":free") and attempt + 1 < retries:
                # Le fournisseur gratuit peut refuser temporairement une requête.
                retry_after = getattr(getattr(exc, "response", None), "headers", {}).get("retry-after")
                try:
                    delay_s = max(20.0, float(retry_after))
                except (TypeError, ValueError):
                    delay_s = 30.0
                time.sleep(delay_s)
                continue
            if status_code in (402, 429):
                # Crédit/quota épuisé : reprendre plus tard, sans autres appels.
                break
            if model_id.endswith(":free"):
                # Une réponse vide/incomplète peut être transitoire; le retry reste borné.
                if attempt + 1 < retries:
                    continue
                break
            delay_s = 2.0 * (attempt + 1)
            if attempt + 1 < retries:
                time.sleep(delay_s)

    # Repli explicite documenté si toutes les tentatives échouent
    return {
        "profil": profil,
        "modele": model_id,
        "prix_relatif": prix_rel,
        "tendance": tendance,
        "stock": stock,
        "saison": saison,
        "marge_cible": 0.08,
        "fraction_capital": 0.65,
        "taux_destockage": 0.85,
        "justification": f"Repli règle de base suite à erreur: {last_err}",
        "statut": "fallback",
        "latence_s": 0.0,
        "reponse_brute": str(last_err),
        "finish_reason": None,
        "completion_tokens": None,
        "timestamp_utc": datetime.now(timezone.utc).isoformat(),
        "attempts": attempt + 1,
    }


def main() -> None:
    api_key = os.getenv("OPENROUTER_API_KEY", "").strip()
    if not api_key or "VOTRE_CLE" in api_key:
        raise RuntimeError(
            "OPENROUTER_API_KEY manquante ou non configurée. "
            f"Créez {PROJECT_ROOT / '.env'} avec OPENROUTER_API_KEY=sk-or-v1-..."
        )

    client = OpenAI(base_url="https://openrouter.ai/api/v1", api_key=api_key, max_retries=0, timeout=60)
    states = list(itertools.product(PRIX_ETATS, TENDANCES, STOCKS, SAISONS))

    res_dir = PROJECT_ROOT / "results"
    res_dir.mkdir(parents=True, exist_ok=True)
    journal_path = res_dir / "journal_multi_llm.jsonl"

    # Réutilisation des appels déjà réussis pour le même couple (profil, modele, etat)
    cached: dict[tuple[str, str, tuple[str, str, str, str]], dict[str, Any]] = {}
    journal_history: list[dict[str, Any]] = []
    today_utc = datetime.now(timezone.utc).date().isoformat()
    used_free_today = 0
    if journal_path.exists():
        with open(journal_path, "r", encoding="utf-8") as fj:
            for line in fj:
                if not line.strip():
                    continue
                rec = json.loads(line)
                journal_history.append(rec)
                if rec.get("modele", "").endswith(":free") and rec.get("timestamp_utc", "").startswith(today_utc):
                    used_free_today += int(rec.get("attempts", 1))
                if rec.get("statut") == "ok":
                    k = (rec["profil"], rec["modele"], (rec["prix_relatif"], rec["tendance"], rec["stock"], rec["saison"]))
                    cached[k] = rec

    records: list[dict[str, Any]] = []
    new_records: list[dict[str, Any]] = []
    tasks = []
    for prof, mid in MODELES_DEFAULT.items():
        for st in states:
            k = (prof, mid, st)
            if k in cached:
                records.append(cached[k])
            else:
                tasks.append(k)

    print(f"Génération Multi-LLM : {len(records)} en cache OK, {len(tasks)} nouveaux appels à lancer...")

    if tasks:
        # Exécution séquentielle : respecte le débit et évite les appels simultanés.
        # Pour le modèle :free, on plafonne à 45 appels/jour et suit les essais dans le journal.
        free_model = any(mid.endswith(":free") for _, mid, _ in tasks)
        if free_model:
            daily_budget = max(0, MAX_NEW_FREE_CALLS - used_free_today)
        else:
            daily_budget = len(tasks)
        run_tasks = tasks[:daily_budget]
        if free_model and len(tasks) > len(run_tasks):
            print(f"Modèle gratuit : {used_free_today}/{MAX_NEW_FREE_CALLS} appels déjà comptés aujourd'hui; "
                  f"{len(run_tasks)} nouveaux appels autorisés. Le reste sera repris un autre jour.")
        for done, (prof, mid, st) in enumerate(run_tasks, start=1):
            rec = query_one_state(client, prof, mid, st, retries=2)
            records.append(rec)
            new_records.append(rec)
            if done % 10 == 0 or done == len(run_tasks) or rec["statut"] != "ok":
                print(f"  Progression : {done}/{len(run_tasks)} ({rec['profil']} -> {rec['statut']})")
            if rec["statut"] != "ok":
                # Le journal est écrit ci-dessous pour permettre la reprise ultérieure.
                break

    df_raw = pd.DataFrame(records)
    n_fallback = int((df_raw["statut"] != "ok").sum())
    print(f"Appels terminés. Succès : {len(df_raw) - n_fallback}/{len(df_raw)} | Repli : {n_fallback}")

    # Préserve les anciennes exécutions pour audit; seuls les succès du modèle configuré alimentent la table.
    res_dir = PROJECT_ROOT / "results"
    res_dir.mkdir(parents=True, exist_ok=True)
    journal_path = res_dir / "journal_multi_llm.jsonl"
    with open(journal_path, "w", encoding="utf-8") as fj:
        for r in [*journal_history, *new_records]:
            fj.write(json.dumps(r, ensure_ascii=False) + "\n")

    expected_records = len(MODELES_DEFAULT) * len(states)
    if n_fallback:
        raise RuntimeError(
            f"Génération interrompue : {n_fallback} repli(s). "
            f"Le journal est conservé dans {journal_path}; corrigez l'erreur puis relancez."
        )
    if len(df_raw) != expected_records:
        pending = expected_records - len(df_raw)
        print(
            f"Quota quotidien atteint : {len(df_raw)}/{expected_records} réponses valides, "
            f"{pending} à générer. Le journal est conservé dans {journal_path}. "
            "Relancez le script après le renouvellement du quota; les succès en cache seront réutilisés."
        )
        return

    # Construction de la politique Ensemble (médiane robuste des 3 LLMs par état)
    grp_cols = ["prix_relatif", "tendance", "stock", "saison"]
    ens = (
        df_raw.groupby(grp_cols, as_index=False)
        .agg(
            marge_cible=("marge_cible", "median"),
            fraction_capital=("fraction_capital", "median"),
            taux_destockage=("taux_destockage", "median"),
            std_marge=("marge_cible", "std"),
            std_frac_cap=("fraction_capital", "std"),
            std_destock=("taux_destockage", "std"),
        )
    )
    ens["profil"] = "ensemble"
    ens["desaccord_global"] = (
        ens["std_marge"] / 0.28 + ens["std_frac_cap"] + ens["std_destock"]
    ) / 3.0
    ens.to_csv(res_dir / "desaccord_multi_llm.csv", index=False)

    # Table consolidée pour GAMA (llm_1, llm_2, llm_3 + ensemble)
    cols_gama = ["profil", "prix_relatif", "tendance", "stock", "saison", "marge_cible", "fraction_capital", "taux_destockage"]
    df_gama = pd.concat([df_raw[cols_gama], ens[cols_gama]], ignore_index=True)
    df_gama["marge_cible"] = df_gama["marge_cible"].round(4)
    df_gama["fraction_capital"] = df_gama["fraction_capital"].round(4)
    df_gama["taux_destockage"] = df_gama["taux_destockage"].round(4)
    df_gama = df_gama.sort_values(["profil", "saison", "prix_relatif", "tendance", "stock"]).reset_index(drop=True)

    out_csv = PROJECT_ROOT / "gama" / "includes" / "table_decisions_llm.csv"
    df_gama.to_csv(out_csv, index=False)
    print("Fichiers générés :")
    print(" -", out_csv, f"({len(df_gama)} lignes)")
    print(" -", res_dir / "desaccord_multi_llm.csv")
    print(" -", journal_path)

    print("\nRésumé moyen par profil LLM :")
    print(df_gama.groupby("profil")[["marge_cible", "fraction_capital", "taux_destockage"]].mean().round(3).to_string())


if __name__ == "__main__":
    main()
