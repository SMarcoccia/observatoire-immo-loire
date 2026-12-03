-- =============================================================================
-- 02_etoile.sql : Construction de l'entrepôt en étoile (schéma dwh)
-- A exécuter connecté à la base 'dvf_loire' (après chargement de staging.ventes)
-- =============================================================================

-- Suppression préalable dans l'ordre inverse des clés étrangères (idempotence)
DROP TABLE IF EXISTS dwh.fait_vente CASCADE;
DROP TABLE IF EXISTS dwh.dim_commune CASCADE;
DROP TABLE IF EXISTS dwh.dim_type_bien CASCADE;
DROP TABLE IF EXISTS dwh.dim_date CASCADE;

-- -----------------------------------------------------------------------------
-- 1. Dimension Commune : dwh.dim_commune
-- Une ligne par commune présente dans staging.ventes
-- Coordonnées = moyenne des coordonnées non vides de ses ventes
-- -----------------------------------------------------------------------------
CREATE TABLE dwh.dim_commune (
    code_commune TEXT PRIMARY KEY,
    nom_commune  TEXT NOT NULL,
    latitude     NUMERIC(10, 6),
    longitude    NUMERIC(10, 6)
);

INSERT INTO dwh.dim_commune (code_commune, nom_commune, latitude, longitude)
SELECT
    CAST(code_commune AS TEXT) AS code_commune,
    MAX(CAST(nom_commune AS TEXT)) AS nom_commune,
    ROUND(AVG(CAST(latitude AS NUMERIC)), 6) AS latitude,
    ROUND(AVG(CAST(longitude AS NUMERIC)), 6) AS longitude
FROM staging.ventes
WHERE code_commune IS NOT NULL
GROUP BY CAST(code_commune AS TEXT);

-- -----------------------------------------------------------------------------
-- 2. Dimension Type de Bien : dwh.dim_type_bien
-- Deux lignes : 1 Maison, 2 Appartement
-- -----------------------------------------------------------------------------
CREATE TABLE dwh.dim_type_bien (
    id_type_bien INTEGER PRIMARY KEY,
    libelle      TEXT NOT NULL UNIQUE
);

INSERT INTO dwh.dim_type_bien (id_type_bien, libelle)
VALUES
    (1, 'Maison'),
    (2, 'Appartement');

-- -----------------------------------------------------------------------------
-- 3. Dimension Date : dwh.dim_date
-- Tous les jours du 01/01/2022 au 31/12/2025 via generate_series
-- -----------------------------------------------------------------------------
CREATE TABLE dwh.dim_date (
    date_jour  DATE PRIMARY KEY,
    annee      INTEGER NOT NULL,
    trimestre  INTEGER NOT NULL,
    mois       INTEGER NOT NULL,
    annee_mois CHAR(7) CHECK (annee_mois ~ '^\d{4}-(0[1-9]|1[0-2])$') NOT NULL
);

INSERT INTO dwh.dim_date (date_jour, annee, trimestre, mois, annee_mois)
SELECT
    CAST(jour AS DATE) AS date_jour,
    CAST(EXTRACT(YEAR FROM jour) AS INTEGER) AS annee,
    CAST(EXTRACT(QUARTER FROM jour) AS INTEGER) AS trimestre,
    CAST(EXTRACT(MONTH FROM jour) AS INTEGER) AS mois,
    TO_CHAR(jour, 'YYYY-MM') AS annee_mois
FROM generate_series(
    DATE '2022-01-01',
    DATE '2025-12-31',
    INTERVAL '1 day'
) AS jour;

-- -----------------------------------------------------------------------------
-- 4. Table de Faits : dwh.fait_vente
-- Une ligne par vente de staging.ventes avec clés étrangères et typage explicite
-- -----------------------------------------------------------------------------
CREATE TABLE dwh.fait_vente (
    id_vente                  INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_mutation               TEXT NOT NULL,
    date_jour                 DATE NOT NULL REFERENCES dwh.dim_date(date_jour),
    code_commune              TEXT NOT NULL REFERENCES dwh.dim_commune(code_commune),
    id_type_bien              INTEGER NOT NULL REFERENCES dwh.dim_type_bien(id_type_bien),
    valeur_fonciere           NUMERIC(12, 2) NOT NULL,
    surface_reelle_bati       INTEGER NOT NULL,
    nombre_pieces_principales INTEGER,
    prix_m2                   NUMERIC(12, 2) NOT NULL
);

INSERT INTO dwh.fait_vente (
    id_mutation,
    date_jour,
    code_commune,
    id_type_bien,
    valeur_fonciere,
    surface_reelle_bati,
    nombre_pieces_principales,
    prix_m2
)
SELECT
    CAST(v.id_mutation AS TEXT) AS id_mutation,
    CAST(v.date_mutation AS DATE) AS date_jour,
    CAST(v.code_commune AS TEXT) AS code_commune,
    tb.id_type_bien,
    CAST(v.valeur_fonciere AS NUMERIC(12, 2)) AS valeur_fonciere,
    CAST(ROUND(CAST(v.surface_reelle_bati AS NUMERIC)) AS INTEGER) AS surface_reelle_bati,
    CAST(ROUND(CAST(COALESCE(v.nombre_pieces_principales, 0) AS NUMERIC)) AS INTEGER) AS nombre_pieces_principales,
    CAST(v.prix_m2 AS NUMERIC(12, 2)) AS prix_m2
FROM staging.ventes v
INNER JOIN dwh.dim_type_bien tb
    ON CAST(v.type_local AS TEXT) = tb.libelle;
