# Données et provenance

## Sources de prix

Les séries de prix proviennent des bulletins conjoints de suivi des marchés publiés par le Programme alimentaire mondial (PAM) et la SONAGESS au Burkina Faso. Le code d’extraction `python/extraire_donnees_bulletins.py` documente les bulletins lus, leurs pages, graphiques et tableaux utilisés.

Les extractions couvrent notamment :

- des courbes mensuelles nationales et des moyennes quinquennales lues dans les bulletins d’août 2021 et de décembre 2022 ;
- des prix régionaux du bulletin de janvier 2023 ;
- des vérifications textuelles dans les bulletins d’avril à août 2021, de décembre 2022 et de janvier 2023.

Les valeurs extraites sont en FCFA/kg. Le script construit une série de référence sur 104 semaines à partir de l’indice saisonnier et des niveaux régionaux de janvier 2023. L’interpolation et les hypothèses de calibration sont décrites directement dans les fonctions `extract_monthly_series`, `extract_regional_table_jan2023` et `build_weekly_reference_series`.

## Fichiers inclus

| Fichier | Contenu | Utilisation |
| --- | --- | --- |
| `gama/includes/prix_mensuels_bulletins.csv` | Séries mensuelles nationales extraites des bulletins. | Figures et calcul de l’indice saisonnier. |
| `gama/includes/prix_regionaux_jan2023.csv` | Prix régionaux et références de janvier 2023. | Calibration des niveaux initiaux régionaux. |
| `gama/includes/prix_mais_hebdo.csv` | Série hebdomadaire sur 104 semaines, dérivée des précédents. | Entrée du modèle GAMA. |
| `gama/includes/table_decisions_llm.csv` | Politiques LLM pré-calculées. | Entrée GAMA pour les profils `llm_1`, `llm_2`, `llm_3` et `ensemble`. |

Les CSV sont conservés dans le dépôt car ils permettent d’exécuter le modèle sans posséder les bulletins sources ou une clé API. Lorsqu’une table est régénérée, enregistrer la date, le nom exact des modèles, les paramètres de génération et le commit du code utilisé.

## Refaire l’extraction

Les PDF ne sont pas inclus. Les acquérir séparément auprès des organismes éditeurs, puis indiquer leur dossier à l’extracteur :

```powershell
$env:BULLETINS_DIR = "C:\chemin\vers\les\bulletins"
python python\extraire_donnees_bulletins.py
```

Les noms des fichiers attendus sont définis dans le script. L’extraction réécrit les trois CSV de prix dans `gama/includes/`. Contrôler les aperçus et les graphiques de saisonnalité après une mise à jour des bulletins.

## Limites et précautions

- Les données sont issues de courbes et de tableaux publiés, puis transformées en une série hebdomadaire interpolée ; elles ne constituent pas des transactions hebdomadaires observées.
- Certains niveaux urbains sont estimés/calibrés à partir des prix régionaux et d’hypothèses de transport documentées dans le code.
- Les bulletins restent la source primaire à consulter pour l’interprétation et les éventuelles corrections d’extraction.
- Les droits et conditions de redistribution des PDF restent ceux des éditeurs ; ils ne sont donc pas inclus dans le dépôt.
- La licence MIT du projet porte sur le code et la documentation rédigés pour ce dépôt ; elle ne couvre pas les droits des publications PAM–SONAGESS.

## Références et accès aux bulletins

- [Archives des bulletins conjoints PAM–SONAGESS (SONAGESS)](https://sonagess.bf/?page_id=239)
- [Bulletin conjoint de janvier 2023 (PDF)](https://sonagess.bf/wp-content/uploads/2023/04/BULLETIN-CONJOINT-DE-SUIVI-DES-MARCHES-AU-BURKINA_janvier-2023-1.pdf)
- Grimm, V. et al. (2010), [The ODD protocol: A review and first update](https://doi.org/10.1016/j.ecolmodel.2010.08.019), *Ecological Modelling*, 221(23), 2760–2768.
- Müller, B. et al. (2013), [Describing human decisions in agent-based models — ODD + D](https://doi.org/10.1016/j.envsoft.2013.06.003), *Environmental Modelling & Software*.
