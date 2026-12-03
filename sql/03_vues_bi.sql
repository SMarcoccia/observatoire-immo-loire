-- =============================================================================
-- 03_vues_bi.sql : Création des vues analytiques dans le schéma 'bi'
-- A exécuter connecté à la base 'dvf_loire' (rôle dvf_charge)
-- =============================================================================

-- 1. Vue départementale par année et type de bien
CREATE OR REPLACE VIEW bi.v_departement_annee AS
SELECT
    d.annee,
    tb.libelle AS type_bien,
    COUNT(*)::INT AS nb_ventes,
    ROUND(
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY f.prix_m2)::NUMERIC,
        2
    ) AS prix_m2_median
FROM dwh.fait_vente f
JOIN dwh.dim_date d ON f.date_jour = d.date_jour
JOIN dwh.dim_type_bien tb ON f.id_type_bien = tb.id_type_bien
GROUP BY d.annee, tb.libelle
ORDER BY d.annee, tb.libelle;


-- 2. Vue par commune, année et type de bien (avec seuil de représentativité >= 10)
CREATE OR REPLACE VIEW bi.v_prix_commune_annee AS
SELECT
    c.code_commune,
    c.nom_commune,
    d.annee,
    tb.libelle AS type_bien,
    COUNT(*)::INT AS nb_ventes,
    ROUND(
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY f.prix_m2)::NUMERIC,
        2
    ) AS prix_m2_median,
    (COUNT(*) >= 10) AS effectif_suffisant
FROM dwh.fait_vente f
JOIN dwh.dim_date d ON f.date_jour = d.date_jour
JOIN dwh.dim_commune c ON f.code_commune = c.code_commune
JOIN dwh.dim_type_bien tb ON f.id_type_bien = tb.id_type_bien
GROUP BY c.code_commune, c.nom_commune, d.annee, tb.libelle
ORDER BY c.nom_commune, d.annee, tb.libelle;


-- 3. Vue d'évolution entre 2022 et 2025 (communes à effectif suffisant sur les deux années)
CREATE OR REPLACE VIEW bi.v_evolution_commune AS
SELECT
    p22.code_commune,
    p22.nom_commune,
    p22.type_bien,
    p22.prix_m2_median AS prix_m2_median_2022,
    p25.prix_m2_median AS prix_m2_median_2025,
    ROUND(
        ((p25.prix_m2_median - p22.prix_m2_median) / p22.prix_m2_median) * 100,
        2
    ) AS evolution_pct
FROM bi.v_prix_commune_annee p22
JOIN bi.v_prix_commune_annee p25
    ON p22.code_commune = p25.code_commune
   AND p22.type_bien = p25.type_bien
WHERE p22.annee = 2022
  AND p22.effectif_suffisant = TRUE
  AND p25.annee = 2025
  AND p25.effectif_suffisant = TRUE
ORDER BY evolution_pct DESC;


-- 4. Vue de classement des communes sur les 4 années cumulées (>= 30 ventes)
CREATE OR REPLACE VIEW bi.v_classement_communes AS
WITH med_departement AS (
    SELECT
        tb.libelle AS type_bien,
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY f.prix_m2)::NUMERIC AS med_dept
    FROM dwh.fait_vente f
    JOIN dwh.dim_type_bien tb ON f.id_type_bien = tb.id_type_bien
    GROUP BY tb.libelle
),
stats_communes AS (
    SELECT
        c.code_commune,
        c.nom_commune,
        tb.libelle AS type_bien,
        COUNT(*)::INT AS nb_ventes,
        ROUND(
            PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY f.prix_m2)::NUMERIC,
            2
        ) AS prix_m2_median,
        c.latitude,
        c.longitude
    FROM dwh.fait_vente f
    JOIN dwh.dim_commune c ON f.code_commune = c.code_commune
    JOIN dwh.dim_type_bien tb ON f.id_type_bien = tb.id_type_bien
    GROUP BY c.code_commune, c.nom_commune, tb.libelle, c.latitude, c.longitude
    HAVING COUNT(*) >= 30
)
SELECT
    sc.code_commune,
    sc.nom_commune,
    sc.type_bien,
    sc.nb_ventes,
    sc.prix_m2_median,
    ROUND(
        ((sc.prix_m2_median - md.med_dept) / md.med_dept) * 100,
        2
    ) AS ecart_departement_pct,
    RANK() OVER (
        PARTITION BY sc.type_bien
        ORDER BY sc.prix_m2_median DESC
    )::INT AS rang,
    sc.latitude,
    sc.longitude
FROM stats_communes sc
JOIN med_departement md ON sc.type_bien = md.type_bien
ORDER BY sc.type_bien, rang;
