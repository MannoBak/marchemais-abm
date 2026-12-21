# Reproduire les expériences

## Environnement

- Windows 10/11 ; Python 3.12.
- GAMA 2025.6.4, installé localement avec l’exécutable headless.
- Paquets Python listés dans `requirements.txt`.
- Pour générer de nouveaux appels LLM uniquement : clé OpenRouter configurée dans un fichier local `.env`.

Créer et activer l’environnement depuis la racine du dépôt :

```powershell
py -3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install --upgrade pip
pip install -r requirements.txt
```

## Lancement des expériences GAMA

Définir le dossier contenant `gama-headless.bat` si GAMA n’est pas à l’emplacement standard :

```powershell
$env:GAMA_HEADLESS_DIR = "$env:LOCALAPPDATA\Programs\Gama\headless"
# La mémoire maximale Java utilisée par le lanceur batch (4G par défaut) :
$env:GAMA_MEMORY = "4G"
```

Lancer l’ensemble des expériences déclarées dans le script :

```powershell
python python\run_all_batches.py
```

Ou sélectionner une ou plusieurs campagnes :

```powershell
python python\run_all_batches.py --batches Batch_TestCalib Batch_S0_S1
python python\run_all_batches.py --batches Batch_S2_LLM
```

Chaque nom donné à `--batches` doit correspondre à une expérience `type: batch` dans `gama/models/MarcheMais.gaml`.

## Plan expérimental déclaré dans le modèle

Toutes les campagnes principales utilisent les graines 101 à 120, sauf le test de calibration (101 à 103). Chaque expérience couvre 104 semaines.

| Expérience | Variation des paramètres | Réplicats par combinaison | Objet |
| --- | --- | ---: | --- |
| `Batch_TestCalib` | Part IA 0 ou 0,3 ; mode règles | 3 graines | Vérification exploratoire de la dynamique des prix. |
| `Batch_S0_S1` | Part IA 0, 0,1, 0,3 ou 0,5 ; mode règles | 20 graines | Comparaison témoin sans IA / IA à règles. |
| `Batch_S2_LLM` | Part IA 0,1, 0,3 ou 0,5 ; cinq modes IA | 20 graines | Comparaison règles, profils LLM individuels, ensemble et mélange hétérogène. |
| `Batch_S3_Choc` | Part IA 0, 0,3 ou 0,5 ; mode règles ou ensemble ; choc de rendement −30 % ; choc transport 0 ou +50 % | 20 graines | Robustesse sous choc combiné. |
| `Batch_S4_SONAGESS` | Part IA 0, 0,3 ou 0,5 ; mode règles ou ensemble ; choc de rendement −30 % ; SONAGESS activée | 20 graines | Interaction entre intermédiaires IA et régulation publique. |
| `Batch_Sensibilite` | Coût transport, part informée et perte de stockage, chacun à −20 %, base, +20 % | 10 graines | Sensibilité factorielle et interactions entre paramètres. |

Le nombre théorique de combinaisons est de 6 pour le test de calibration, 80 pour `Batch_S0_S1`, 300 pour `Batch_S2_LLM`, 240 pour `Batch_S3_Choc`, 120 pour `Batch_S4_SONAGESS` et 270 pour `Batch_Sensibilite`, soit 1 016 exécutions si toutes les combinaisons s’exécutent. `Batch_Sensibilite` croise les trois niveaux de chacun des trois paramètres (plan factoriel 3 × 3 × 3), avec 10 graines par combinaison.

## Générer ou mettre à jour les décisions LLM

Cette étape est facultative pour exécuter GAMA si le CSV fourni suffit. Pour la refaire :

1. Copier `.env.example` en `.env` et inscrire la clé OpenRouter dans ce fichier local.
2. Vérifier dans le script `python/genere_tables_llm.py` les modèles configurés, leur prix actuel et les limites OpenRouter du compte.
3. Lancer `python python\genere_tables_llm.py`.
4. Garder `gama/includes/table_decisions_llm.csv` comme entrée explicite des expériences et archiver localement le journal si l’on doit auditer les réponses.

Le générateur met en cache les réponses réussies par modèle et par état. Pour le modèle `:free`, il limite les appels d’une exécution et journalise les tentatives. La limite indiquée dans le script est une précaution locale ; les quotas effectifs du fournisseur peuvent changer. Les autres modèles configurés ne portent pas de suffixe `:free` et peuvent être payants. Ne pas lancer cette étape sans contrôler l’accès et les coûts dans OpenRouter.

Dans la configuration du dépôt, `llm_1` utilise `nvidia/nemotron-3.5-super-vl:free`, `llm_2` utilise `openai/gpt-4o-mini` et `llm_3` utilise `meta-llama/llama-3.3-70b-instruct`. Ces identifiants sont des valeurs de configuration, pas une garantie de disponibilité, de tarif ou de comportement futurs. Pour rendre une génération publiable, noter le modèle servi retourné par le fournisseur et les paramètres de la requête.

La génération actuelle a terminé avec 243 réponses valides sur 243 et aucun repli. Les décisions moyennes par profil sont reportées dans le rapport ODD+D. Pour les simulations, GAMA charge la table CSV versionnée dans le dépôt ; il ne réinterroge pas les modèles.

## Résultats et analyse

GAMA écrit les fichiers dans `results/runs/` :

- `hebdo_*.csv` : série hebdomadaire de prix, volumes, stocks, pertes et profits agrégés ;
- `prod_*.csv` : ventes, revenus, prix moyen et classe des producteurs ;
- `traders_*.csv` : profil du trader, destination, stock, profits, achats et ventes.

Ouvrir `python/02_analyse_resultats.ipynb` depuis la racine du dépôt pour agréger et tracer les résultats. Le notebook écrit les graphiques dans `figures/`. Les figures déjà présentes sont exploratoires et ne prouvent pas que toutes les expériences indiquées ci-dessus ont été exécutées avec succès.

Pour un rapport de résultats reproductible, conserver les CSV bruts, le commit du code, la version de GAMA, les graines exécutées et la version/date de la table LLM. Les CSV de runs et le journal brut sont volontairement exclus du dépôt Git par défaut ; les archiver séparément avant de nettoyer l’environnement local.
