-- =============================================================================
-- 04_controles.sql : Contrôles qualité et d'intégrité de l'entrepôt (dwh & bi)
-- A exécuter connecté à la base 'dvf_loire'
-- =============================================================================

-- Contrôle 1 : Nombre de lignes de dwh.fait_vente et de staging.ventes
SELECT
    (SELECT COUNT(*) FROM staging.ventes) AS nb_staging_ventes,
    (SELECT COUNT(*) FROM dwh.fait_vente) AS nb_dwh_fait_vente,
    ((SELECT COUNT(*) FROM staging.ventes) = (SELECT COUNT(*) FROM dwh.fait_vente)) AS sont_identiques;
-- Résultat obtenu : nb_staging_ventes = 37754, nb_dwh_fait_vente = 37754, sont_identiques = true (OK)


-- Contrôle 2 : Ventes dont la commune, la date ou le type n'existent pas dans les dimensions
SELECT COUNT(*) AS nb_orphelins
FROM dwh.fait_vente f
LEFT JOIN dwh.dim_commune c ON f.code_commune = c.code_commune
LEFT JOIN dwh.dim_date d ON f.date_jour = d.date_jour
LEFT JOIN dwh.dim_type_bien tb ON f.id_type_bien = tb.id_type_bien
WHERE c.code_commune IS NULL
   OR d.date_jour IS NULL
   OR tb.id_type_bien IS NULL;
-- Résultat obtenu : nb_orphelins = 0 (OK)


-- Contrôle 3 : Ventes avec un prix_m2 hors de l'intervalle 200 à 8 000 €/m²
SELECT COUNT(*) AS nb_hors_intervalle
FROM dwh.fait_vente
WHERE prix_m2 < 200 OR prix_m2 > 8000;
-- Résultat obtenu : nb_hors_intervalle = 0 (OK)


-- Contrôle 4 : Nombre de ventes par année (4 lignes, de 2022 à 2025, sans trou)
SELECT
    d.annee,
    COUNT(*) AS nb_ventes
FROM dwh.fait_vente f
JOIN dwh.dim_date d ON f.date_jour = d.date_jour
GROUP BY d.annee
ORDER BY d.annee;
-- Résultat obtenu : 4 lignes sans trou -> 2022 : 11132 | 2023 : 9133 | 2024 : 8262 | 2025 : 9227 (Total = 37754, OK)


-- Contrôle 5 : Les 5 communes qui comptent le plus de ventes
SELECT
    c.code_commune,
    c.nom_commune,
    COUNT(*) AS nb_ventes
FROM dwh.fait_vente f
JOIN dwh.dim_commune c ON f.code_commune = c.code_commune
GROUP BY c.code_commune, c.nom_commune
ORDER BY nb_ventes DESC
LIMIT 5;
-- Résultat obtenu :
--   1. 42218 - SAINT-ÉTIENNE : 11402 ventes
--   2. 42187 - ROANNE        : 2731 ventes
--   3. 42207 - SAINT-CHAMOND : 1389 ventes
--   4. 42147 - MONTBRISON    : 834 ventes
--   5. 42184 - RIORGES       : 753 ventes


-- Contrôle 6 : Somme des nb_ventes de bi.v_departement_annee (égale au nombre de lignes de dwh.fait_vente)
SELECT
    (SELECT SUM(nb_ventes) FROM bi.v_departement_annee) AS somme_vue_bi,
    (SELECT COUNT(*) FROM dwh.fait_vente) AS total_fait_vente,
    ((SELECT SUM(nb_ventes) FROM bi.v_departement_annee) = (SELECT COUNT(*) FROM dwh.fait_vente)) AS est_coherente;
-- Résultat obtenu : somme_vue_bi = 37754, total_fait_vente = 37754, est_coherente = true (OK)
