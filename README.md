# Observatoire des prix de l'immobilier de la Loire (42)

Chaîne de traitement de données complète et reproductible permettant d'analyser les transactions immobilières réelles du département de la Loire (42) entre **2022 et 2025**, à partir des données ouvertes **DVF géolocalisées** (Demandes de Valeurs Foncières — DGFiP / data.gouv.fr).

Ce projet répond à trois questions métier clés pour une agence immobilière :

1. **Combien vaut le m² dans ma commune ?**
2. **Les prix montent-ils ou baissent-ils depuis 2022 ?**
3. **Où acheter avec mon budget ?**

---

## Équipe et responsabilités

* **Sébastien Marcoccia** : Responsable dépôt GitHub, pipeline Python (téléchargement, nettoyage R1 à R9 et chargement), base de données PostgreSQL (modèle en étoile, vues BI et contrôles) et tableau de bord Power BI (4 pages et mesures DAX).

---

## Structure du dépôt

```text
observatoire-immo-loire/
├── README.md                      # Documentation générale et guide d'exécution
├── requirements.txt               # Dépendances Python figées (pip freeze)
├── .gitignore                     # Exclusion des fichiers bruts, .venv et .env
├── .env.exemple                   # Modèle de configuration PostgreSQL sans mot de passe
├── data/
│   └── .gitkeep                   # Dossier de stockage local des fichiers DVF (.csv.gz ignorés par Git)
├── python/
│   ├── 01_telecharger.py          # Téléchargement sécurisé des 4 fichiers DVF et création du manifeste
│   └── 02_nettoyer_charger.py     # Nettoyage (règles R1 à R9) et chargement dans PostgreSQL
├── sql/
│   ├── 00_roles.sql               # Création des rôles PostgreSQL (dvf_charge et dvf_lecture)
│   ├── 01_schemas.sql             # Création des 4 schémas (brut, staging, dwh, bi) et droits
│   ├── 02_etoile.sql              # Construction du modèle en étoile dans dwh
│   ├── 03_vues_bi.sql             # Création des 4 vues analytiques dans bi
│   └── 04_controles.sql           # Requêtes de contrôle qualité et cohérence
├── powerbi/
│   └── observatoire_immo_loire.pbix # Rapport Power BI Desktop (4 pages)
└── docs/
    ├── choix_nettoyage.md         # Documentation des règles R1 à R9 et rapport de qualité chiffré
    ├── manifeste_donnees.csv      # Empreintes SHA256 et métadonnées des fichiers DVF téléchargés
    └── captures/                  # Captures d'écran PNG des 4 pages du rapport Power BI
        ├── 01_vue_ensemble.png
        ├── 02_carte_prix.png
        ├── 03_fiche_commune.png
        └── 04_mon_budget.png
```

---

## Prérequis et installation

### 1. Logiciels requis

* **Python 3.10+**
* **PostgreSQL 16+** (avec pgAdmin)
* **Power BI Desktop** (Windows)
* **Git**

### 2. Cloner le dépôt et installer l'environnement Python

```bash
git clone https://github.com
cd observatoire-immo-loire

# Créer et activer l'environnement virtuel (Windows)
python -m venv .venv
.venv\Scripts\activate

# Installer les dépendances exactes
pip install -r requirements.txt
```

### 3. Préparer la base de données et la configuration locale

1. Dans **pgAdmin**, créez une base de données dédiée nommée **`dvf_loire`**.
2. Dupliquez le fichier `.env.exemple` en `.env` à la racine du projet et renseignez le mot de passe choisi pour le rôle `dvf_charge` :

   ```env
   PG_USER=dvf_charge
   PG_PASSWORD=votre_mot_de_passe
   PG_HOST=localhost
   PG_PORT=5432
   PG_DB=dvf_loire
   ```

---

## Ordre d'exécution de la chaîne complète

Pour reconstruire intégralement la base de données et actualiser le tableau de bord depuis zéro, exécutez les étapes **strictement dans l'ordre suivant** :

1. **`sql/00_roles.sql`** *(à exécuter une seule fois dans pgAdmin connecté en tant que `postgres`)* : crée les rôles `dvf_charge` et `dvf_lecture` (définir leurs mots de passe dans pgAdmin, puis attribuer la propriété de `dvf_loire` à `dvf_charge`).
2. **`sql/01_schemas.sql`** *(connecté en tant que `dvf_charge`)* : crée les schémas `brut`, `staging`, `dwh`, `bi` et accorde les droits en lecture seule à `dvf_lecture` sur `dwh` et `bi`.
3. **`python/01_telecharger.py`** : télécharge les 4 archives DVF (2022 à 2025) pour le département 42 dans `data/` et vérifie leur intégrité via `docs/manifeste_donnees.csv`.

   ```bash
   python python/01_telecharger.py
   ```

4. **`python/02_nettoyer_charger.py`** : charge les données brutes dans `brut.dvf_brut`, applique les règles de nettoyage R1 à R9 et alimente `staging.ventes` ainsi que `staging.rapport_qualite`.

   ```bash
   python python/02_nettoyer_charger.py
   ```

5. **`sql/02_etoile.sql`** *(connecté en `dvf_charge`)* : construit la table de faits `dwh.fait_vente` et les dimensions `dwh.dim_commune`, `dwh.dim_type_bien` et `dwh.dim_date`.
6. **`sql/03_vues_bi.sql`** *(connecté en `dvf_charge`)* : crée les 4 vues analytiques obligatoires dans le schéma `bi`.
7. **`sql/04_controles.sql`** *(connecté en `dvf_charge`)* : exécute les requêtes de validation de volumétrie et de cohérence.
8. **Actualisation Power BI** : ouvrez `powerbi/observatoire_immo_loire.pbix`, connectez-vous à `localhost` / `dvf_loire` avec le compte `dvf_lecture`, puis cliquez sur **Actualiser**.

---

## Aperçu du tableau de bord Power BI

### 1. Vue d'ensemble

Indicateurs clés du département (nombre de ventes, prix médian au m² des maisons et des appartements, évolution 2022–2025) et tendances annuelles.
![Vue d'ensemble](docs/captures/01_vue_ensemble.png)

### 2. Carte des prix

Cartographie interactive des communes de la Loire (minimum 30 ventes cumulées) et classement des 10 communes les plus chères et les moins chères.
![Carte des prix](docs/captures/02_carte_prix.png)

### 3. Fiche commune

Analyse détaillée par commune : prix médian au m², volume de ventes, écart par rapport au département de la Loire, évolution annuelle comparée et répartition par nombre de pièces.
![Fiche commune](docs/captures/03_fiche_commune.png)

### 4. Mon budget

Simulateur interactif permettant d'identifier les communes accessibles et la surface estimée selon un budget et un type de bien donnés.
![Mon budget](docs/captures/04_mon_budget.png)

---

## Sources et méthodologie

* **Source des données** : Demandes de valeurs foncières géolocalisées (DGFiP, [data.gouv.fr](https://data.gouv.fr)), Licence Ouverte.
* **Périmètre** : Ventes de maisons et d'appartements dans le département de la Loire (42) entre le 01/01/2022 et le 31/12/2025, après application des règles de filtrage R1 à R9 détaillées dans [`docs/choix_nettoyage.md`](docs/choix_nettoyage.md).
