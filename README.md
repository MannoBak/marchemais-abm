# MarchéMais — simulation multi-agents du marché du maïs blanc

**MarchéMais** est un modèle à base d’agents du commerce du maïs blanc au Burkina Faso. Il étudie comment les intermédiaires, leur accès à l’information et leurs règles de décision peuvent influer sur les prix, les flux entre marchés et les revenus des producteurs.

Le projet combine un modèle GAML exécuté dans GAMA, des scripts et analyses Python, et une génération hors ligne de politiques de négociation par plusieurs modèles de langage (Multi-LLM). La simulation ne contacte pas les LLM : GAMA lit les décisions préparées dans un CSV.

> **État scientifique :** le code et les données d’entrée sont présents dans le dépôt. Les résultats doivent être interprétés à partir des campagnes reproductibles et de leurs graines ; les graphiques existants sont des analyses exploratoires. Voir [reproduction et expériences](docs/reproduction.md).

![Prix et indices saisonniers du maïs blanc, d’après les bulletins PAM–SONAGESS](figures/fig01_saisonnalite_mais.png)

## Questions étudiées

- Comment une part croissante d’intermédiaires IA modifie-t-elle l’arbitrage entre la zone de production, Bobo-Dioulasso et Ouagadougou ?
- Quels effets les asymétries d’information et les contraintes de trésorerie ont-elles sur les ventes et les revenus des producteurs ?
- Les politiques de traders issues de règles, d’un LLM individuel ou d’un ensemble de LLM produisent-elles des résultats différents ?
- Comment ces effets changent-ils sous un choc de rendement, une hausse des coûts de transport ou une intervention de la SONAGESS ?

## Modèle en bref

Le monde GAMA représente trois marchés reliés par deux routes : la Boucle du Mouhoun, Bobo-Dioulasso et Ouagadougou. Il contient 150 producteurs, 50 acheteurs, 10 traders et un régulateur SONAGESS activable. Un cycle correspond à une semaine et une simulation couvre deux campagnes, soit 104 semaines.

Les traders peuvent suivre une politique traditionnelle, une politique à règles ou une politique pré-calculée par un LLM. La table LLM associe chaque combinaison de prix, tendance, stock et saison à trois décisions : marge cible, fraction de capital à engager et taux de déstockage. Le profil `ensemble` agrège les propositions des trois modèles par médiane.

```mermaid
flowchart LR
  D[Bulletins PAM–SONAGESS] --> P[CSV de prix de référence]
  P --> G[Modèle GAMA]
  O[OpenRouter, génération hors ligne] --> T[Table de décisions LLM]
  T --> G
  G --> R[CSV hebdomadaires et résultats agents]
  R --> A[Analyse Python et figures]
  A --> Q[Comparaison des scénarios]
```

La description détaillée suit le protocole **ODD+D** : [rapport LaTeX](rapport/latex/rapport_odd_d_marche_mais.tex) et [document de travail Markdown](rapport/ODD_D_marche_mais.md). Les références scientifiques et la provenance des bulletins sont dans [docs/references.md](docs/references.md).

## Structure du dépôt

```text
.
├── gama/
│   ├── models/MarcheMais.gaml       # modèle, agents et expériences batch
│   └── includes/                    # CSV de prix et table de décisions LLM
├── python/
│   ├── extraire_donnees_bulletins.py
│   ├── genere_tables_llm.py
│   ├── run_all_batches.py
│   ├── 01_donnees_entree.ipynb
│   └── 02_analyse_resultats.ipynb
├── rapport/                         # documentation ODD+D et source LaTeX
├── figures/                         # graphiques exploratoires
├── results/
│   └── runs/                         # résultats locaux des simulations (ignorés par Git)
├── .env.example
└── requirements.txt
```

## Démarrage rapide sous Windows

### 1. Préparer Python

Python 3.12 est la version utilisée pour le projet.

```powershell
py -3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install --upgrade pip
pip install -r requirements.txt
```

### 2. Ouvrir le modèle dans GAMA

Installer GAMA 2025.6.4, puis lancer `lancer_gama.bat` depuis la racine du projet. Le lanceur suppose une installation standard sous `%LOCALAPPDATA%\Programs\Gama`. On peut aussi ouvrir directement `gama/models/MarcheMais.gaml` dans GAMA et choisir l’expérience `Principal`.

La table `gama/includes/table_decisions_llm.csv` est fournie pour permettre le lancement de GAMA sans appel API. Pour générer une nouvelle table, suivre l’étape LLM ci-dessous.

### 3. Régénérer les décisions Multi-LLM (facultatif)

Créer un fichier local `.env` depuis `.env.example` s’il n’existe pas déjà, puis y mettre une clé OpenRouter personnelle :

```powershell
if (!(Test-Path .env)) { Copy-Item .env.example .env }
notepad .env
python python\genere_tables_llm.py
```

Ne jamais publier `.env`, une clé API ou le journal brut des appels. `.env` est exclu par `.gitignore`. Le profil NVIDIA configuré est gratuit, mais les autres modèles et les limites d’accès dépendent de leur disponibilité et de la tarification OpenRouter au moment de l’appel. Vérifier le tableau de bord et les tarifs avant la génération. Le script limite volontairement le nombre d’appels gratuits par jour et reprend les succès en cache dans `results/journal_multi_llm.jsonl`.

### 4. Lancer les campagnes GAMA en mode batch

Le script cherche GAMA headless dans `%LOCALAPPDATA%\Programs\Gama\headless`. Pour une autre installation, définir le dossier qui contient `gama-headless.bat` :

```powershell
$env:GAMA_HEADLESS_DIR = "C:\chemin\vers\Gama\headless"
python python\run_all_batches.py
```

Pour sélectionner certaines expériences :

```powershell
python python\run_all_batches.py --batches Batch_S0_S1 Batch_S2_LLM
```

Les expériences disponibles sont `Batch_TestCalib`, `Batch_S0_S1`, `Batch_S2_LLM`, `Batch_S3_Choc`, `Batch_S4_SONAGESS` et `Batch_Sensibilite`. Leurs paramètres, graines et interprétation sont décrits dans [docs/reproduction.md](docs/reproduction.md).

## Données et sorties

- `gama/includes/prix_mais_hebdo.csv` : référence hebdomadaire de prix utilisée par le modèle.
- `gama/includes/prix_mensuels_bulletins.csv` et `prix_regionaux_jan2023.csv` : extractions de prix utilisées dans l’analyse.
- `gama/includes/table_decisions_llm.csv` : politiques pré-calculées pour les profils LLM et le profil `ensemble`.
- `results/runs/` : fichiers de sortie des expériences GAMA (`hebdo_*.csv`, `prod_*.csv`, `traders_*.csv`). Ces résultats sont générés localement et ne sont pas suivis par Git.
- `results/desaccord_multi_llm.csv` : désaccord entre les sorties LLM, calculé par le générateur.
- `figures/` : graphiques issus de l’analyse exploratoire ; ils ne remplacent pas les réplications des expériences.

La table de décisions actuellement présente comprend 324 lignes : 81 états pour chacun des trois profils LLM et pour le profil `ensemble`.

Les documents PDF PAM–SONAGESS ne sont pas redistribués dans ce dépôt. Les CSV déjà extraits sont inclus. Pour relancer l’extraction depuis les bulletins, il faut disposer séparément des PDF sources décrits dans le script `python/extraire_donnees_bulletins.py`, les réunir dans un dossier, puis définir `$env:BULLETINS_DIR` vers ce dossier avant de lancer `python python\extraire_donnees_bulletins.py`. Les fichiers de sortie remplacent alors les trois CSV de prix dans `gama/includes/`.

## Reproductibilité et limites

- Les graines des expériences batch sont explicites et les mêmes graines sont utilisées pour comparer les scénarios.
- La génération LLM est faite hors ligne puis figée dans un CSV ; enregistrer le modèle exact, le journal et la date de génération pour toute nouvelle analyse.
- Les politiques LLM ne s’adaptent pas pendant la simulation : GAMA effectue une recherche dans une table de 81 états discrets.
- Les paramètres de marché et les agents représentent un système stylisé ; les prix des bulletins servent à calibrer des ordres de grandeur, pas à valider chaque transaction observée.
- Une différence entre scénarios simulés n’établit pas à elle seule un effet causal dans les marchés réels.

## Rapport et citation

Le rapport ODD+D est rédigé en LaTeX dans `rapport/latex/`. Pour compiler avec TeXstudio, sélectionner **XeLaTeX** comme compilateur et garder le dépôt à son emplacement (la page de garde utilise une figure dans `figures/`).

Si vous réutilisez le projet, citez le dépôt et le rapport ODD+D. Les métadonnées provisoires se trouvent dans [`CITATION.cff`](CITATION.cff). Le code et la documentation originaux sont sous [licence MIT](LICENSE) ; cette licence ne modifie pas les droits des bulletins sources ni des éventuels contenus de tiers.

## Auteur et outils

Projet de cours d’IA agentique (EPO), auteur : Hermann. Le modèle est développé en GAML pour GAMA ; les outils d’extraction, de génération des politiques et d’analyse sont en Python.
