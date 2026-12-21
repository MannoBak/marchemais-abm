"""
Extraction automatisée et reproductible des données empiriques de prix du maïs blanc
à partir des 7 bulletins conjoints PAM-SONAGESS présents dans ../Collecte_bulletin/.

Sources exploitées :
- Courbes vectorielles (Graphique 2) d'Août 2021 et Décembre 2022 : séries nationales
  mensuelles 2018, 2020, 2021, 2022 et moyennes quinquennales (2016-2020 et 2017-2021).
- Tableau régional (p. 5) du bulletin de Janvier 2023 : prix par région (5ans, janv-22, janv-23).
- Valeurs textuelles vérifiées dans les bulletins d'Avril à Août 2021, Décembre 2022 et Janvier 2023.
"""

from __future__ import annotations

import os
from pathlib import Path
import numpy as np
import pandas as pd
import pdfplumber

MOIS_FR = [
    "Janvier", "Février", "Mars", "Avril", "Mai", "Juin",
    "Juillet", "Août", "Septembre", "Octobre", "Novembre", "Décembre",
]


def locate_bulletins_dir() -> Path:
    configured = os.getenv("BULLETINS_DIR", "").strip()
    if configured:
        bulletins_dir = Path(configured).expanduser().resolve()
        if bulletins_dir.is_dir():
            return bulletins_dir
        raise FileNotFoundError(f"BULLETINS_DIR n'est pas un dossier accessible : {bulletins_dir}")

    candidates = [
        Path(__file__).resolve().parents[2] / "Collecte_bulletin",
        Path.cwd() / "Collecte_bulletin",
        Path.cwd().parent / "Collecte_bulletin",
        Path.cwd().parents[1] / "Collecte_bulletin",
    ]
    for c in candidates:
        if c.exists():
            return c
    raise FileNotFoundError("Dossier Collecte_bulletin introuvable.")


def extract_monthly_series(bulletins_dir: Path) -> pd.DataFrame:
    """Extrait les séries mensuelles nationales depuis les graphiques vectoriels des PDFs."""
    # 1) Bulletin Août 2021 (page 3 -> index 2) : 2018, 2020, 2021 (janv-aout), 5ans (2016-2020)
    p_aout21 = bulletins_dir / "Bulletin-conjoint-dinformation-sur-les-marches-PAM-SONAGESS_-aout-2021.pdf"
    with pdfplumber.open(p_aout21) as pdf:
        page = pdf.pages[2]
        y_top, val_top = 644.88, 240.0
        y_bot, val_bot = 728.10, 100.0
        to_price = lambda y: round(val_bot + (y_bot - y) / (y_bot - y_top) * (val_top - val_bot), 1)
        color_map = {
            (0.929, 0.49, 0.192): "prix_2018",
            0.647: "prix_2020",
            (1.0, 0.753, 0.0): "prix_2021_aout_partiel",
            (0.357, 0.608, 0.835): "moy_5ans_2016_2020",
        }
        s21 = {}
        for c in page.curves:
            if c["x0"] > 300 and c["top"] > 640 and c["bottom"] < 735 and len(c.get("pts", [])) in (8, 12):
                sc = c.get("stroking_color")
                if sc in color_map:
                    s21[color_map[sc]] = [to_price(y) for (_, y) in c["pts"]]

    # 2) Bulletin Décembre 2022 (page 3 -> index 2) : 5ans (2017-2021), 2021 complet, 2022 complet
    p_dec22 = bulletins_dir / "Bulletin-conjoint-dinformation-sur-les-marches-PAM-SONAGESS_decembre-2022.pdf"
    with pdfplumber.open(p_dec22) as pdf:
        page = pdf.pages[2]
        y_top, val_top = 615.50, 320.0
        y_bot, val_bot = 698.65, 100.0
        to_price = lambda y: round(val_bot + (y_bot - y) / (y_bot - y_top) * (val_top - val_bot), 1)

        bars = sorted(
            [r for r in page.rects if r["x0"] > 350 and 610 < r["top"] < 699 and abs(r["bottom"] - 698.65) < 0.5],
            key=lambda r: r["x0"],
        )
        s22 = {"moy_5ans_2017_2021": [to_price(b["top"]) for b in bars]}
        for c in page.curves:
            if c["x0"] > 350 and c["top"] > 610 and c["bottom"] < 702 and len(c.get("pts", [])) == 12:
                sc = c.get("stroking_color")
                if sc == (0.894, 0.424, 0.0392):
                    s22["prix_2021"] = [to_price(y) for (_, y) in c["pts"]]
                elif sc == (0.753, 0.0, 0.0):
                    s22["prix_2022"] = [to_price(y) for (_, y) in c["pts"]]

    df = pd.DataFrame({"mois_num": range(1, 13), "mois": MOIS_FR})
    for col, vals in {**s21, **s22}.items():
        df[col] = vals + [np.nan] * (12 - len(vals))

    # Indice saisonnier sur la moyenne quinquennale 2017-2021 (la plus récente sur 12 mois)
    df["indice_saisonnier_5ans"] = (df["moy_5ans_2017_2021"] / df["moy_5ans_2017_2021"].mean()).round(4)
    # Indice saisonnier moyen multi-années normalisées (2018, 2020, 2021, 2022)
    norm_cols = []
    for c in ["prix_2018", "prix_2020", "prix_2021", "prix_2022"]:
        norm = df[c] / df[c].mean()
        norm_cols.append(norm)
    df["indice_saisonnier_moy_2018_2022"] = pd.concat(norm_cols, axis=1).mean(axis=1).round(4)
    return df


def extract_regional_table_jan2023(bulletins_dir: Path) -> pd.DataFrame:
    """Extrait le tableau des prix régionaux du maïs blanc (Bulletin Janvier 2023, page 5)."""
    p_jan23 = bulletins_dir / "BULLETIN-CONJOINT-DE-SUIVI-DES-MARCHES-AU-BURKINA_janvier-2023-1.pdf"
    rows = []
    with pdfplumber.open(p_jan23) as pdf:
        table = pdf.pages[4].extract_tables()[0]
        for raw in table[1:]:
            # Certaines lignes fusionnent deux entrées séparées par '\n'
            regions = (raw[0] or "").split("\n")
            prods = (raw[1] or "").split("\n")
            p5s = (raw[2] or "").split("\n")
            j22s = (raw[3] or "").split("\n")
            j23s = (raw[4] or "").split("\n")
            n = max(len(regions), len(prods))
            for k in range(n):
                reg = regions[k].strip() if k < len(regions) else regions[-1].strip()
                prod = prods[k].strip() if k < len(prods) else ""
                if prod.lower() in ("maïs", "mais"):
                    p5 = float(p5s[k].replace(" ", ""))
                    j22 = float(j22s[k].replace(" ", ""))
                    j23 = float(j23s[k].replace(" ", ""))
                    rows.append({
                        "region": reg,
                        "produit": "Maïs blanc",
                        "prix_5ans_jan": p5,
                        "prix_jan_2022": j22,
                        "prix_jan_2023": j23,
                        "var_an_pct": round((j23 - j22) / j22 * 100, 1),
                        "var_5ans_pct": round((j23 - p5) / p5 * 100, 1),
                    })
    return pd.DataFrame(rows)


def build_weekly_reference_series(df_monthly: pd.DataFrame, df_reg: pd.DataFrame) -> pd.DataFrame:
    """
    Construit la série hebdomadaire de référence (104 semaines, 2 campagnes démarrant en octobre)
    par interpolation linéaire mensuelle-hebdomadaire, calibrée sur les niveaux régionaux 2022-2023 :
    - Boucle du Mouhoun (zone de production) : janv = 202-219 FCFA/kg
    - Centre / Ouagadougou : janv = 253-264 FCFA/kg
    - Hauts-Bassins / Bobo-Dioulasso (marché urbain intermédiaire) : moyenne entre Mouhoun et Centre
      pondérée par l'ordre de grandeur régional (~235 FCFA/kg en janvier, écart ~+30 à +35 FCFA/kg).
    """
    # Ordre calendaire d'une campagne agricole burkinabè : Oct(10), Nov(11), Dec(12), Jan(1)..Sep(9)
    campaign_months = [10, 11, 12, 1, 2, 3, 4, 5, 6, 7, 8, 9]
    m_indexed = df_monthly.set_index("mois_num").loc[campaign_months]

    # Indice saisonnier de référence (moyenne 5 ans 2017-2021)
    idx_5ans = m_indexed["indice_saisonnier_5ans"].to_numpy()

    # Niveaux de janvier issus du bulletin Janvier 2023 (moyenne janv-22 & janv-23)
    mouhoun_jan = float(df_reg.loc[df_reg["region"] == "Boucle du Mouhoun", ["prix_jan_2022", "prix_jan_2023"]].mean(axis=1).iloc[0])
    centre_jan = float(df_reg.loc[df_reg["region"] == "Centre", ["prix_jan_2022", "prix_jan_2023"]].mean(axis=1).iloc[0])
    # Bobo urbain (demande urbaine + transformation) estimé à mi-chemin spatial entre Mouhoun et Centre (documenté comme hypothèse calibrée)
    bobo_jan = round(0.55 * centre_jan + 0.45 * mouhoun_jan, 1)

    # Indice de janvier dans la campagne (position index 3 : Oct=0, Nov=1, Dec=2, Jan=3)
    jan_idx = idx_5ans[3]

    # Interpolation sur 52 semaines (centres mensuels espacés de 52/12 semaines)
    # Répétition périodique sur 2 campagnes (104 semaines)
    month_centers_2y = np.linspace(0, 104, 24, endpoint=False) + (52 / 24)
    idx_2y = np.tile(idx_5ans, 2)
    weeks = np.arange(104)
    # Interpolation périodique
    x_wrap = np.concatenate(([month_centers_2y[-1] - 104], month_centers_2y, [month_centers_2y[0] + 104]))
    y_wrap = np.concatenate(([idx_2y[-1]], idx_2y, [idx_2y[0]]))
    weekly_idx = np.interp(weeks, x_wrap, y_wrap)

    # Niveaux de référence hebdomadaires
    nat_2022_base = df_monthly["prix_2022"].mean()
    out = pd.DataFrame({
        "semaine": weeks,
        "mois_campagne": ((weeks // (52 / 12)).astype(int) % 12),
        "mois_nom": [MOIS_FR[campaign_months[int(w * 12 // 52) % 12] - 1] for w in weeks],
        "indice_saisonnier": np.round(weekly_idx, 4),
        "prix_prod_ref": np.round(mouhoun_jan * (weekly_idx / jan_idx), 1),
        "prix_bobo_ref": np.round(bobo_jan * (weekly_idx / jan_idx), 1),
        "prix_ouaga_ref": np.round(centre_jan * (weekly_idx / jan_idx), 1),
        "prix_national_2022_lisse": np.round(nat_2022_base * weekly_idx, 1),
    })
    return out


def main() -> None:
    b_dir = locate_bulletins_dir()
    project_root = Path(__file__).resolve().parents[1]
    inc_dir = project_root / "gama" / "includes"
    inc_dir.mkdir(parents=True, exist_ok=True)

    df_m = extract_monthly_series(b_dir)
    df_r = extract_regional_table_jan2023(b_dir)
    df_w = build_weekly_reference_series(df_m, df_r)

    df_m.to_csv(inc_dir / "prix_mensuels_bulletins.csv", index=False)
    df_r.to_csv(inc_dir / "prix_regionaux_jan2023.csv", index=False)
    df_w.to_csv(inc_dir / "prix_mais_hebdo.csv", index=False)

    print("Extraction terminée avec succès :")
    print(" -", inc_dir / "prix_mensuels_bulletins.csv", len(df_m), "lignes")
    print(" -", inc_dir / "prix_regionaux_jan2023.csv", len(df_r), "lignes")
    print(" -", inc_dir / "prix_mais_hebdo.csv", len(df_w), "lignes")
    print("\nAperçu références janvier (FCFA/kg) :")
    print(df_r[df_r["region"].isin(["Boucle du Mouhoun", "Hauts-Bassins", "Centre", "Nord", "Sahel"])].to_string(index=False))


if __name__ == "__main__":
    main()
