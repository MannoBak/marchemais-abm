# Architecture du modèle

## Système représenté

Le modèle décrit un réseau stylisé de marchés du maïs blanc au Burkina Faso. La Boucle du Mouhoun est la zone de production ; deux routes relient cette zone à Bobo-Dioulasso et Ouagadougou. Les distances utilisées sont respectivement 180 km et 230 km depuis la zone de production. L’espace GAMA sert à représenter ce réseau, tandis que le transport est aussi représenté par des coûts dans les décisions économiques.

### Espèces d’agents

| Agent | Effectif de base | Rôle |
| --- | ---: | --- |
| Producteur | 150 | Récolte, stockage et vente selon ses moyens, son besoin de trésorerie et son information. |
| Acheteur | 50 | Achats locaux et urbains pour satisfaire une demande hebdomadaire et maintenir un stock. |
| Trader | 10 | Achats dans la zone de production, transport et revente dans un marché urbain ou local. |
| Régulateur SONAGESS | 1 | Offre publique à prix social lorsqu’il est activé dans le scénario correspondant. |
| Marché | 3 | Appariement des offres et demandes, mise à jour du prix et des volumes. |
| Route | 2 | Lien entre l’origine de production et les deux marchés urbains. |

Les producteurs sont répartis en classes économiques et en niveaux d’accès à l’information. Les traders sont répartis entre traditionnels et IA selon `part_ia`; `mode_ia` règle le comportement des traders IA.

## Ordre des événements

Chaque cycle correspond à une semaine. La simulation dure 104 semaines et commence au début d’octobre.

1. Déterminer la saison et, à la récolte, ajouter la production des producteurs.
2. Faire décider les producteurs, traders et acheteurs locaux dans un ordre mélangé.
3. Compenser les offres et demandes dans le marché de production.
4. Faire voyager les traders, fixer leurs offres urbaines et mettre à jour les flux des routes.
5. Faire décider les acheteurs urbains et, si activée, la SONAGESS.
6. Compenser les échanges sur les marchés urbains.
7. Appliquer les pertes de stockage, mettre à jour les perceptions et les historiques de prix, puis enregistrer les indicateurs hebdomadaires.
8. À la dernière semaine, exporter les tableaux par producteur et par trader.

Les détails formels des règles, équations et variables sont dans le [rapport ODD+D](../rapport/latex/rapport_odd_d_marche_mais.tex) et dans `gama/models/MarcheMais.gaml`.

## Politiques de trading

Les traders traditionnels utilisent un prix retardé de quatre semaines. Les traders IA ont accès au prix actuel. Les comportements IA possibles sont :

- `regle` : heuristiques déterministes codées dans le modèle GAML ;
- `llm_1`, `llm_2`, `llm_3` : une politique pré-calculée pour un modèle donné ;
- `ensemble` : médiane des trois propositions pour chaque décision ;
- `heterogene` : population de traders IA répartie entre les trois profils LLM.

La politique LLM est obtenue hors simulation. L’état observé est le produit cartésien de quatre facteurs, chacun discretisé en trois catégories :

| Dimension | Catégories |
| --- | --- |
| Prix relatif | bas, normal, haut |
| Tendance récente | baisse, stable, hausse |
| Stock du trader | vide, moyen, plein |
| Saison | récolte, post-récolte, soudure |

Cela donne 81 états. Chaque profil LLM fournit une marge cible, une fraction de capital engagée et un taux de déstockage. La simulation GAMA lit ces valeurs dans `gama/includes/table_decisions_llm.csv`; aucun appel réseau n’a lieu pendant les cycles.

## Marché et indicateurs observés

Les marchés appariés trient les offres par prix croissant et les demandes par prix décroissant. Tant que le prix demandé couvre le prix offert, un échange est réalisé au prix moyen des deux propositions. Si aucun volume ne s’échange, le prix évolue par tâtonnement, avec une borne entre 100 et 550 FCFA/kg.

Les CSV hebdomadaires enregistrent notamment les prix, volumes, stocks agrégés, pertes, profits moyens de traders IA et traditionnels, scénario, part IA et graine. Les exports de fin enregistrent les revenus et ventes des producteurs ainsi que le profit, le stock et les volumes achetés/vendus des traders.

## Schéma de dépendances

```mermaid
flowchart TD
  subgraph S[Sources et préparation]
    B[Bulletins PAM–SONAGESS] --> X[Extraction Python]
    X --> C[CSV de prix]
    O[OpenRouter] --> P[Générateur Multi-LLM]
    P --> T[Table 81 états × profils]
  end
  C --> M[Modèle MarcheMais.gaml]
  T --> M
  M --> H[CSV hebdomadaires]
  M --> F[CSV producteurs et traders]
  H --> N[Notebook d'analyse]
  F --> N
  N --> G[Figures et statistiques]
```
