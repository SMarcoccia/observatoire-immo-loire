# Choix de nettoyage et rapport de qualité des données DVF (Loire - 42)

## 1. Périmètre et volumétrie initiale

Les données sources proviennent des fichiers géolocalisés **Demandes de Valeurs Foncières (DVF)** publiés par la DGFiP (`files.data.gouv.fr`) pour le département de la **Loire (42)** sur la période **2022 à 2025** :

* **Volume brut initial (`brut.dvf_brut`) :** **197 438 lignes** correspondant à **66 811 mutations** (`id_mutation`).
* **Volume final retenu (`staging.ventes`) :** **37 754 ventes** résidentielles monolignes exploitables.
* **Taux global de conservation :** **56,5 %** des mutations initiales (et **19,1 %** des lignes brutes, du fait de la structure multi-lignes des parcelles et dépendances dans DVF).

---

## 2. Journal quantitatif des règles de nettoyage (R1 à R9)

Ce tableau restitue le bilan exact enregistré automatiquement dans la table PostgreSQL `staging.rapport_qualite` lors de l'exécution de `python/02_nettoyer_charger.py` :

| Règle | Description | Lignes avant | Lignes après | Lignes rejetées | Ventes avant | Ventes après | Ventes exclues |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **R1** | Garder les lignes dont `nature_mutation` vaut « Vente » | 197 438 | 189 213 | 8 225 | 66 811 | 63 521 | 3 290 |
| **R2** | Garder les dates comprises entre le 01/01/2022 et le 31/12/2025 | 189 213 | 189 213 | 0 | 63 521 | 63 521 | 0 |
| **R3** | Supprimer les lignes sans `valeur_fonciere` | 189 213 | 188 531 | 682 | 63 521 | 63 356 | 165 |
| **R4** | Retirer les ventes (`id_mutation`) contenant un local industriel, commercial ou assimilé | 188 531 | 169 857 | 18 674 | 63 356 | 58 378 | 4 978 |
| **R5** | Garder uniquement `Maison` ou `Appartement` et dédupliquer hors natures de culture et `surface_terrain` | 169 857 | 46 652 | 123 205 | 58 378 | 41 073 | 17 305 |
| **R6** | Garder uniquement les ventes (`id_mutation`) ne comptant plus qu'une seule ligne | 46 652 | 38 104 | 8 548 | 41 073 | 38 104 | 2 969 |
| **R7** | Garder les ventes dont `surface_reelle_bati` est supérieure ou égale à 9 m² | 38 104 | 38 102 | 2 | 38 104 | 38 102 | 2 |
| **R8** | Calculer `prix_m2 = valeur_fonciere / surface_reelle_bati` | 38 102 | 38 102 | 0 | 38 102 | 38 102 | 0 |
| **R9** | Garder `valeur_fonciere >= 10 000 €` et `prix_m2` entre 200 et 8 000 €/m² | 38 102 | 37 754 | 348 | 38 102 | 37 754 | 348 |

---

## 3. Justification métier et méthodologique des choix

### Filtrage des mutations et des biens mixtes (R1 à R4)

* **R1 (Ventes classiques uniquement) :** Les échanges, adjudications, expropriations et ventes en l'état futur d'achèvement (VEFA) obéissent à des logiques de prix différentes du marché de l'ancien et sont écartés (**3 290 mutations exclues**).
* **R2 (Borne temporelle 2022–2025) :** Vérification d'intégrité confirmant qu'aucune date hors période n'est présente dans les 4 fichiers annuels (**0 rejet**).
* **R3 (Prix renseigné) :** Une transaction sans `valeur_fonciere` ne permet aucun calcul d'indicateur économique (**165 mutations exclues**).
* **R4 (Exclusion des locaux commerciaux/industriels) :** Dans DVF, lorsqu'un immeuble mixte (par exemple un local commercial en rez-de-chaussée et un appartement à l'étage) est vendu en bloc, le prix global (`valeur_fonciere`) est répété sur chaque ligne. Conserver l'appartement seul fausserait artificiellement le prix au m² du logement : toute la mutation est donc retirée (**4 978 ventes exclues**).

### Déduplication des parcelles et gestion des ventes multi-lots (R5 et R6)

* **R5 (Déduplication cadastrale et filtrage logements) :** Dans DVF, un même logement posé sur plusieurs parcelles cadastrales (jardins, vergers, terres) est dupliqué autant de fois qu'il existe de natures de culture. Ignorer les colonnes de culture et `surface_terrain` lors de la déduplication permet de ramener le bien à une ligne unique, tout en écartant les ventes ne portant que sur des terrains nus ou des dépendances isolées (**123 205 lignes éliminées**).
* **R6 (Exclusion des ventes multi-logements restantes) :** Après déduplication, certaines mutations comptent encore plusieurs lignes (par exemple l'achat groupé d'un immeuble de rapport ou de deux appartements distincts sous un même acte). Comme `valeur_fonciere` représente le prix total de l'acte et non le prix de chaque lot, ces ventes multi-lignes sont exclues afin d'éviter de diviser le prix total par la surface d'un seul lot (**2 969 ventes exclues**).

### Cohérence physique et économique (R7 à R9)

* **R7 (Surface minimale de 9 m²) :** Conformément aux critères réglementaires de décence d'un logement en France, les surfaces inférieures à 9 m² (erreurs de saisie cadastrale ou placards/caves mal catégorisés) sont écartées (**2 ventes exclues**).
* **R8 et R9 (Encadrement des valeurs extrêmes) :** Les transactions inférieures à 10 000 € (ventes symboliques ou parts indivises) ainsi que les prix au m² inférieurs à 200 €/m² ou supérieurs à 8 000 €/m² (erreurs de saisie de surface ou biens atypiques non représentatifs du marché ligérien) sont filtrés (**348 ventes exclues**).

---

## 4. Limites et biais induits par ces règles

* **Sous-estimation des ventes avec dépendances ou grands terrains :** Les dépendances (garages, caves) étant écartées en R5, le prix au m² calculé inclut la valeur économique des annexes rattachées au logement principal sans intégrer leur surface.
* **Exclusion des immeubles entiers :** La règle R6 écarte les ventes en bloc de plusieurs logements (investisseurs locatifs), concentrant l'analyse sur les acquisitions unitaires de maisons et d'appartements.
* **Délai de publication DVF :** L'année 2025 peut présenter un volume légèrement inférieur aux années précédentes selon la date de remontée des actes notariés auprès de la DGFiP.
