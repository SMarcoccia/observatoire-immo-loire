-- =============================================================================
-- 01_schemas.sql : Création des schémas et configuration des droits
-- A exécuter connecté à la base 'dvf_loire'
-- =============================================================================

-- Création des 4 schémas de l'architecture
CREATE SCHEMA IF NOT EXISTS brut AUTHORIZATION dvf_charge;
CREATE SCHEMA IF NOT EXISTS staging AUTHORIZATION dvf_charge;
CREATE SCHEMA IF NOT EXISTS dwh AUTHORIZATION dvf_charge;
CREATE SCHEMA IF NOT EXISTS bi AUTHORIZATION dvf_charge;

-- Droits de connexion sur la base pour le lecteur Power BI
GRANT CONNECT ON DATABASE dvf_loire TO dvf_lecture;

-- Droits d'accès aux schémas analytiques uniquement (dwh et bi)
GRANT USAGE ON SCHEMA dwh, bi TO dvf_lecture;

-- Droits de lecture sur les tables et vues existantes dans dwh et bi
GRANT SELECT ON ALL TABLES IN SCHEMA dwh, bi TO dvf_lecture;

-- Droits de lecture automatiques sur les futures tables/vues créées par dvf_charge
ALTER DEFAULT PRIVILEGES FOR ROLE dvf_charge IN SCHEMA dwh, bi
    GRANT SELECT ON TABLES TO dvf_lecture;



-- 2. Explication de sql/01_schemas.sql (Les tiroirs et les permissions)

-- Ce script s'exécute à l'intérieur de la nouvelle base dvf_loire pour organiser le rangement des données et cloisonner les accès (principe du moindre privilège).
-- • CREATE SCHEMA IF NOT EXISTS ... AUTHORIZATION dvf_charge; : Crée les 4 « tiroirs » (espaces logiques) exigés par l'architecture :
	-- • brut pour la copie exacte des fichiers CSV.
	-- • staging pour les données nettoyées par Python.
	-- • dwh (Data Warehouse) pour le modèle en étoile.
	-- • bi (Business Intelligence) pour les vues prêtes à l'emploi.
	-- • L'option AUTHORIZATION dvf_charge donne tous les droits à votre script Python sur ces 4 schémas.
-- • GRANT CONNECT ON DATABASE dvf_loire TO dvf_lecture; : Autorise l'utilisateur Power BI (dvf_lecture) à entrer dans la base de données.
-- • GRANT USAGE ON SCHEMA dwh, bi TO dvf_lecture; : Autorise Power BI à ouvrir uniquement les tiroirs dwh et bi. Les schémas brut et staging lui restent totalement invisibles et interdits.
-- • GRANT SELECT ON ALL TABLES IN SCHEMA dwh, bi TO dvf_lecture; : Donne le droit de lecture seule (SELECT) sur toutes les tables et vues qui existent déjà dans dwh et bi.
-- • ALTER DEFAULT PRIVILEGES FOR ROLE dvf_charge IN SCHEMA dwh, bi GRANT SELECT ON TABLES TO dvf_lecture; : C'est une règle automatique très importante pour la suite. Elle indique à PostgreSQL : « À chaque fois que dvf_charge créera une nouvelle table ou vue dans dwh ou bi plus tard, donne automatiquement le droit de lecture à dvf_lecture. » Sans cette ligne, Power BI serait bloqué lorsque vous exécuterez les scripts suivants.
