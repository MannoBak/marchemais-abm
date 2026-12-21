# Modélisation multi-agents du marché du maïs blanc au Burkina Faso : impact des intermédiaires IA (règles et combinaison de LLMs)

**Auteur :** Hermann — Projet du cours d'IA agentique (EPO)  
**Plateforme :** GAMA 2025.6.4 (GAML) & Python 3.12  
**Protocole de description :** ODD+D (*Overview, Design concepts, Details + Decision*, Müller et al., 2013 / Grimm et al., 2010)

---

## I. Overview (Vue d'ensemble)

### I.i Purpose (Objectif)

#### I.i.a Objectif de l'étude et questions de recherche
Ce modèle à base d'agents (ABM) étudie l'effet de l'introduction d'intermédiaires automatisés (traders IA à règles et traders pilotés par une combinaison de grands modèles de langage — *Multi-LLM*) sur la formation des prix du maïs blanc, l'arbitrage spatial entre bassins de production et pôles urbains, la volatilité saisonnière et le revenu des petits producteurs dans un réseau stylisé de marchés céréaliers au Burkina Faso.

Trois hypothèses exploratoires sont testées :
- **H1 (Arbitrage spatial) :** L'augmentation de la proportion d'intermédiaires IA (`part_ia`) modifie l'écart de prix entre la zone de production et les villes en supprimant le délai d'information.
- **H2 (Asymétrie d'information et revenus) :** L'effet sur le revenu cumulé des producteurs dépend de leur classe socio-économique (`pauvre`, `moyen`, `aise`) et de leur accès à l'information (`informe`).
- **H3 (Hétérogénéité cognitive Règles vs Multi-LLM) :** Des négociants guidés par des LLMs (individuels, hétérogènes ou agrégés en comité *Ensemble*) adoptent des marges, engagements de capital et stratégies de déstockage distincts des agents à règles, affectant différemment la volatilité et les profits.

Le modèle est jugé empiriquement réaliste s'il reproduit quatre motifs stylisés (*Pattern-Oriented Modeling*) :
- **P1 :** Baisse des prix à la récolte (octobre–décembre) et hausse en période de soudure (juin–septembre), corrélée à l'indice saisonnier PAM–SONAGESS ;
- **P2 :** Ventes plus précoces (forte part des ventes pendant la récolte) et à prix moindre pour les producteurs contraints financièrement (`pauvre`) ;
- **P3 :** Écart de prix positif et croissant avec la distance entre la zone de production et les villes (`Ouagadougou > Bobo-Dioulasso > Boucle du Mouhoun`) ;
- **P4 :** Ordre de grandeur des prix cohérent avec les bulletins conjoints PAM–SONAGESS 2021–2023 (~190–220 FCFA/kg en zone de collecte, ~250–265 FCFA/kg au Centre/Ouagadougou en janvier 2022–2023).

#### I.i.b Public cible
Chercheurs en systèmes multi-agents et économie agricole, enseignants/évaluateurs, et décideurs publics impliqués dans la régulation céréalière et la sécurité alimentaire (ex. SONAGESS, PAM).

---

### I.ii Entities, state variables, and scales (Entités, variables d'état et échelles)

#### I.ii.a Types d'entités
1. **Entités spatiales / infrastructure :** `marche` (3 nœuds), `route` (2 arêtes reliant la production aux villes).
2. **Agents économiques (hiérarchie d'héritage `acteur` → sous-espèces) :**
   - `producteur` (150 agents) ;
   - `acheteur` (50 agents : 20 à Ouagadougou, 20 à Bobo-Dioulasso, 10 locaux) ;
   - `trader` (10 agents, dotés du `skill: [moving]`, répartis en `trad`, `regle`, `llm_1`, `llm_2`, `llm_3`, `ensemble`, `heterogene`) ;
   - `regulateur_sonagess` (1 agent institutionnel, activé dans le scénario `S4`).
3. **Environnement (`global`) :** calendrier saisonnier, forçages exogènes (`choc_rendement`, `choc_transport`), tables de décisions Multi-LLM.

#### I.ii.b Attributs (variables d'état et paramètres) et unités
Unités : **FCFA**, **kg**, **FCFA/kg**, **km**, **semaine**.

| Entité | Variables d'état principales | Paramètres clés |
| :--- | :--- | :--- |
| `acteur` (classe mère) | `stock` (kg), `tresorerie` (FCFA), `revenu_cumule`, `qte_offre`, `prix_offre`, `qte_demande`, `prix_demande` | `taux_perte_specifique` (par semaine) |
| `producteur` | `classe` (`pauvre`/`moyen`/`aise`), `informe` (bool), `dernier_prix_recu`, `volume_vendu_recolte` | `production_base` (kg/campagne), `besoin_cash` (FCFA/sem), `cout_prod` (120 FCFA/kg) |
| `acheteur` | `marche_ref`, `stock` (kg), `tresorerie` | `demande_hebdo` (120–190 kg/sem), `budget_semaine` |
| `trader` | `ia` (bool), `profil_llm`, `marche_dest`, `hist_dest`, `cout_moyen_stock`, `invendu_consecutif`, `marge_cible`, `fraction_capital`, `taux_destockage` | `delai_info` (4 sem. trad / 0 sem. IA), `tresorerie_initiale` (2 200 000 FCFA) |
| `marche` | `prix_courant` (FCFA/kg), `volume_semaine` (kg), `historique_prix` | `nom`, `est_production`, `dist_prod_km` (0 / 180 / 230 km) |
| `route` | `flux_semaine` (kg) | `origine`, `destination`, `distance_km` |
| `regulateur_sonagess` | `stock` (kg), `offre_ouaga`, `offre_bobo` | `prix_social_sonagess` (220 FCFA/kg), `stock_sonagess_annuel` (25 000 kg) |

#### I.ii.c Facteurs exogènes
- Saisonnalité agricole (`recolte` : semaines 0–11 ; `post_recolte` : 12–33 ; `soudure` : 34–51).
- Chocs exogènes : `choc_rendement` (ex. −30 % en `S3`), `choc_transport` (ex. +50 % simulant l'insécurité routière documentée dans les bulletins PAM–SONAGESS).

#### I.ii.d Espace
Espace stylisé **spatialement explicite** (monde de 100 × 100 m dans GAMA) représentant un graphe en étoile : Boucle du Mouhoun `{20, 50}` reliée à Bobo-Dioulasso `{64, 18}` (180 km) et Ouagadougou `{82, 74}` (230 km). Les `trader` se déplacent visuellement entre `m_prod` et `marche_dest` via le `skill: [moving]`.

#### I.ii.e Résolutions temporelle et spatiale
- **Pas de temps :** 1 cycle = 1 semaine.  
- **Horizon :** `duree_sim` = 104 semaines (2 campagnes agricoles complètes, début en octobre).

---

### I.iii Process overview and scheduling (Processus et ordonnancement)

L'ordonnancement est séquentiel entre phases et aléatoire (`shuffle(...)`) à l'intérieur de chaque phase (`reflex semaine` dans `MarcheMais.gaml`) :

```text
pour cycle = 0 .. 103 :
  1. saison_courante <- determiner_saison(cycle mod 52)
  2. si recolte (sem_an < 12) : chaque producteur (shuffle) -> recolter()
     si actif_sonagess et debut nouvelle campagne : reg_sonagess.stock <- stock_sonagess_annuel
  3. chaque producteur (shuffle) -> decider_vente()
     chaque trader (shuffle) -> decider_achat_amont()
     chaque acheteur local (shuffle) -> decider_achat()
  4. m_prod.compenser(vendeurs = producteurs, demandeurs = traders + acheteurs locaux)
  5. chaque trader (shuffle) -> decider_vente_aval() ; maj flux_semaine sur route ; goto marche_dest
  6. chaque acheteur urbain (shuffle) -> decider_achat()
     si actif_sonagess : reg_sonagess.intervenir()
  7. m_ouaga.compenser(...) puis m_bobo.compenser(...)
  8. mises à jour post-marché :
     - acteur.conserver() (pertes de stockage)
     - producteur.apprendre()
     - acheteur.consommer()
     - marche.historique_prix += prix_courant
     - trader : maj hist_dest, invendu_consecutif, goto m_prod
     - maj moyennes glissantes annuelles (52 semaines)
  9. enregistrer_sorties() -> CSV hebdo, et en fin de simulation CSV prod et traders
```

---

## II. Design Concepts (Concepts de conception ODD+D)

### II.i Fondements théoriques et empiriques
- **II.i.a Concepts généraux :** Enchère double simplifiée (*clearing* par tri croissant des offres et décroissant des demandes), arbitrage spatial (loi du prix unique sous coûts de transport), asymétrie d'information et contrainte de liquidité paysanne.
- **II.i.b Hypothèses de décision :** Rationalité limitée (*bounded rationality*) pour les producteurs et acheteurs ; heuristiques à règles vs politiques pré-calculées issues de LLMs pour les traders IA.
- **II.i.c Justification du choix des modèles de décision :** Modélisation orientée motifs (*Pattern-Oriented Modeling*) et reproductibilité scientifique (les tables Multi-LLM figent la politique apprise hors-ligne sur 81 états discrets et permettent 20 réplicats contrôlés par scénario).
- **II.i.d–e Sources des données empiriques :** 7 bulletins conjoints PAM–SONAGESS (avril–août 2021, décembre 2022, janvier 2023) au niveau national (courbes mensuelles 2018–2022 et moyenne quinquennale 2017–2021) et régional (tableau janvier 2023).

### II.ii Prise de décision individuelle
- **II.ii.a Sujets et objets :** Producteurs (prix de réserve et quantité offerte), Acheteurs (prix d'offre et quantité demandée), Traders (marge cible, fraction de capital engagée, taux de déstockage), Régulateur SONAGESS (quantité sociale libérée).
- **II.ii.b Rationalité :** Producteurs : couvrir `besoin_cash` puis valoriser le stock restant. Acheteurs : maintenir 2 semaines de stock de sécurité. Traders : maximiser le profit net sous contrainte de trésorerie et de rotation de stock.
- **II.ii.c Mécanismes :** Équations paramétriques pour producteurs/acheteurs/traders à règles ; table de correspondance discrète à 81 états pour les traders LLM.
- **II.ii.d Adaptation :** Adaptation dynamique aux prix courants, au déficit de trésorerie (`urgence`), aux invendus consécutifs (`decote`) et à l'état discret (`prix_relatif`, `tendance`, `stock`, `saison`).
- **II.ii.e Normes sociales :** Non modélisées explicitement (captées indirectement par la solidarité/contrainte de vente en récolte).
- **II.ii.f–g Aspects spatiaux et temporels :** Coûts de transport proportionnels à la distance (`dist_prod_km`), mémoire glissante des prix (`hist_dest`, 4 semaines de retard pour les traditionnels) et horizon saisonnier.
- **II.ii.h Incertitude :** Représentée par les tirages stochastiques initiaux et l'ordre aléatoire d'exécution des échanges.

### II.iii Apprentissage
- **II.iii.a–b :** Adaptation simple des anticipations de prix (`producteur.apprendre` met à jour `dernier_prix_recu` ; `trader` met à jour `hist_dest` et `cout_moyen_stock`). Pas d'apprentissage en ligne des poids du LLM en cours de simulation.

### II.iv Perception individuelle (`Sensing`)
- **II.iv.a–d :** Producteurs non informés : perçoivent uniquement `m_prod.prix_courant` passé. Producteurs informés : perçoivent les prix nets des deux villes. Traders traditionnels : perçoivent `marche_dest.prix_courant` avec `delai_info = 4` semaines ; traders IA : `delai_info = 0`.
- **II.iv.e Coûts d'information :** Modélisés implicitement via la différence d'accès (`part_informes = 0.30`, `delai_info = 4` vs `0`) et les coûts hors-ligne de requête LLM.

### II.v Prédiction individuelle
- **II.v.a–c :** Les traders traditionnels extrapolent le dernier prix perçu (retardé de 4 semaines, source d'erreur en phase de retournement saisonnier). Les traders LLM utilisent l'état discret `(prix_relatif, tendance, stock, saison)` pour anticiper l'opportunité d'achat/stockage.

### II.vi Interaction
- **II.vi.a–d :** Interactions **indirectes** médiées par les trois marchés (`compenser`) et le réseau routier (`route`). Aucune communication directe inter-agents.

### II.vii Collectifs
- **II.vii.a–b :** Groupes imposés par attributs : classes de producteurs (`pauvre`, `moyen`, `aise`), statut d'information (`informe`), et profils de traders (`trad`, `regle`, `llm_1..3`, `ensemble`).

### II.viii Hétérogénéité
- **II.viii.a–b :** Forte hétérogénéité paramétrique (dotations de production, besoins de trésorerie, accès à l'information) et cognitive (règles heuristiques vs 3 familles de LLMs vs comité Ensemble).

### II.ix Stochasticité
- **II.ix.a :** Tirage de la classe et de la `production_base` (loi normale tronquée), attribution de `informe` (Bernoulli), positionnement spatial local, et ordre de passage (`shuffle`) à chaque phase. Contrôlée par `graine` explicite.

### II.x Observation
- **II.x.a–b :** Exports CSV automatiques à chaque pas (`hebdo_*.csv`) et en fin de simulation (`prod_*.csv`, `traders_*.csv`), complétés en GUI par 4 affichages/graphiques et 5 moniteurs temps réel.

---

## III. Details (Détails d'implémentation)

### III.i Implementation Details
- **III.i.a :** Implémenté en **GAML (GAMA 2025.6.4)** (`gama/models/MarcheMais.gaml`) et analysé sous **Python 3.12** (`python/extraire_donnees_bulletins.py`, `python/genere_tables_llm.py`, `python/01_donnees_entree.ipynb`, `python/02_analyse_resultats.ipynb`).
- **III.i.b :** Dossier complet autonome `projet_marche_mais/` avec `README.md` et `requirements.txt`.

### III.ii Initialization
- **III.ii.a–c :** À $t = 0$ (début octobre), 150 producteurs (50 % pauvres, 35 % moyens, 15 % aisés ; 30 % informés ; stock nul ; trésorerie = $2 \times \text{besoin\_cash}$), 50 acheteurs (stock initial $= 1{,}5 \times \text{demande\_hebdo}$), 10 traders (trésorerie initiale $= 2\,200\,000$ FCFA, `hist_dest` pré-rempli à `prix_initial`), prix initiaux calibrés sur PAM–SONAGESS : 195 (Boucle du Mouhoun), 238 (Bobo-Dioulasso), 255 FCFA/kg (Ouagadougou).

### III.iii Input Data
- `gama/includes/prix_mais_hebdo.csv` : série de référence hebdomadaire (104 semaines) interpolée depuis les courbes vectorielles des bulletins PAM–SONAGESS (moyenne 5 ans 2017–2021) et calibrée sur les niveaux régionaux de janvier 2023.
- `gama/includes/table_decisions_llm.csv` : table des 81 états × 4 profils (`llm_1`, `llm_2`, `llm_3`, `ensemble`) générée via OpenRouter.
- Pour limiter les coûts en développement, le profil NVIDIA du générateur utilise `nvidia/nemotron-3.5-super-vl:free` (gratuit) ; il remplace le profil Google/Gemini payant. Les identifiants configurés et réellement servis sont consignés dans `results/journal_multi_llm.jsonl`.

#### Résumé descriptif des politiques générées

La génération actuelle a produit 243 réponses valides, soit 81 états pour chacun des trois profils LLM, sans repli. Le profil `ensemble` est ensuite calculé par médiane des propositions des trois modèles pour chaque état. Le tableau ci-dessous présente les moyennes des décisions sur les 81 états ; il décrit les politiques générées et ne constitue pas un résultat des simulations GAMA.

| Profil | Marge cible moyenne | Fraction de capital moyenne | Taux de déstockage moyen |
| :--- | ---: | ---: | ---: |
| `llm_1` (NVIDIA Nemotron gratuit) | 15,2 % | 51,2 % | 32,0 % |
| `llm_2` (OpenAI GPT-4o-mini) | 20,1 % | 62,5 % | 19,0 % |
| `llm_3` (Meta Llama 3.3 70B) | 16,4 % | 37,9 % | 55,9 % |
| `ensemble` | 17,2 % | 47,7 % | 31,8 % |

### III.iv Submodels & Paramètres

#### III.iv.a Équations des sous-modèles
- **Producteur (`decider_vente`) :**  
  $\text{ref} = 0{,}55\, p_{\text{local}} + 0{,}45 \max(p_{\text{local}}, \max_v(p_v - c_{\text{tr},v}) \times 0{,}92)$ si informé, sinon $p_{\text{local}}$.  
  $\text{urgence} = \min(0{,}28,\, -\text{trésorerie}/(4\,\text{besoin\_cash}))$ si trésorerie $< 0$.  
  $p_{\text{offre}} = \max(1{,}10\, c_{\text{prod}},\, \text{ref} \cdot f_{\text{saison}} \cdot (1 - \text{urgence}))$.
- **Acheteur (`decider_achat`) :**  
  $\text{cible} = 2\,\text{demande\_hebdo}$, $\text{manque} = \max(0, \text{cible} - \text{stock})$,  
  $p_{\text{demande}} = \min(320,\, p_{\text{marché}} \cdot (1 + 0{,}14\,\text{manque}/\text{cible}))$.
- **Trader (`decider_achat_amont`, `decider_vente_aval`) :**  
  $p_{\text{demande,amont}} = p_{\text{dest,perçu}} \cdot (1 - m) - c_{\text{tr}}$, quantité $= (\text{trésorerie} \cdot f_{\text{cap}}) / p_{\text{demande,amont}}$.  
  $q_{\text{offre,aval}} = \text{stock} \cdot \tau_{\text{destock}}$, avec décote progressive de 4 % par semaine d'invendu consécutif (plafonnée à 22 %).
- **Compensation (`marche.compenser`) :**  
  Appariement trié offre croissante / demande décroissante tant que $p_{\text{demande}} \ge p_{\text{offre}}$ au prix moyen $(p_{\text{offre}}+p_{\text{demande}})/2$. Si volume nul, tâtonnement modéré de $\pm 1\%$ à $\pm 1{,}5\%$ selon le déséquilibre offre/demande, borné dans $[100, 550]$ FCFA/kg.

#### III.iv.b Table des paramètres et statuts

| Paramètre | Valeur de base | Unité | Statut |
| :--- | :--- | :--- | :--- |
| `nb_producteurs` | 150 | agents | Hypothèse stylisée |
| Répartition classes (`pauvre`/`moyen`/`aise`) | 50 / 35 / 15 | % | Hypothèse |
| `production_base` | 1 800 / 3 800 / 8 500 | kg/campagne | Calibré (offre ≈ demande) |
| `besoin_cash` | 6 000 / 11 000 / 18 000 | FCFA/semaine | Hypothèse |
| `cout_prod` | 120 | FCFA/kg | Hypothèse |
| `demande_hebdo` (Ouaga / Bobo / Local) | 190 / 165 / 120 | kg/semaine | Calibré (offre ≈ demande) |
| `nb_traders` / `tresorerie_initiale` | 10 / 2 200 000 | agents / FCFA | Hypothèse |
| `dist_prod_km` (Prod / Bobo / Ouaga) | 0 / 180 / 230 | km | Géographie Burkina Faso |
| `cout_transport_km` | 0,14 | FCFA/kg/km | Calibré (~25–32 FCFA/kg) |
| `delai_info` (traditionnel / IA) | 4 / 0 | semaines | Hypothèse centrale |
| `perte_stockage` | 0,003 | /semaine | Hypothèse |
| `part_informes` | 0,30 | ratio | Hypothèse |
| `duree_recolte` / `duree_sim` | 12 / 104 | semaines | Calendrier agricole / choix |

## Références

- Grimm, V. et al. (2010). *The ODD protocol: A review and first update*. Ecological Modelling, 221(23), 2760–2768. https://doi.org/10.1016/j.ecolmodel.2010.08.019
- Müller, B. et al. (2013). *Describing human decisions in agent-based models — ODD + D, an extension of the ODD protocol*. Environmental Modelling & Software, 48, 37–48. https://doi.org/10.1016/j.envsoft.2013.06.003
- PAM et SONAGESS. Bulletins conjoints de suivi des marchés au Burkina Faso, notamment août 2021, décembre 2022 et janvier 2023. Archives : https://sonagess.bf/?page_id=239
