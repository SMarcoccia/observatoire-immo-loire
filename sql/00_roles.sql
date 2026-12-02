-- =============================================================================
-- 00_roles.sql : Création de la base de données et des rôles utilisateurs
-- A exécuter en tant que superutilisateur (postgres)
-- =============================================================================

-- Création des rôles (mots de passe à définir hors dépôt via ALTER ROLE)
DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'dvf_charge') THEN
        CREATE ROLE dvf_charge WITH LOGIN;
    END IF;

    IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'dvf_lecture') THEN
        CREATE ROLE dvf_lecture WITH LOGIN;
    END IF;
END
$$;

-- Création de la base de données dédiée (à exécuter hors transaction)
-- Note : si la base existe déjà, ignorer cette ligne
CREATE DATABASE dvf_loire OWNER dvf_charge;



-- 1. Explication de sql/00_roles.sql (Les utilisateurs et la base)

-- Ce script doit être lancé en tant qu'administrateur (postgres) car lui seul a le droit de créer de nouveaux comptes et de nouvelles bases de données.
-- • DO $$ BEGIN ... END $$; (Bloc sécurisé) : En PostgreSQL, la commande CREATE ROLE n'accepte pas l'option IF NOT EXISTS. Ce petit bloc programme vérifie donc dans le catalogue interne (pg_roles) si les comptes dvf_charge et dvf_lecture existent déjà avant de les créer. Cela évite une erreur si vous relancez le script deux fois.
-- • CREATE ROLE dvf_charge WITH LOGIN; : Crée le compte technique utilisé par votre script Python. L'option LOGIN lui permet de se connecter à PostgreSQL. Aucun mot de passe n'est écrit ici pour des raisons de sécurité (il sera ajouté manuellement en local).
-- • CREATE ROLE dvf_lecture WITH LOGIN; : Crée le compte restreint utilisé uniquement par Power BI pour lire les résultats finaux.
-- • CREATE DATABASE dvf_loire OWNER dvf_charge; : Crée votre base de données dédiée au projet et désigne immédiatement le compte dvf_charge comme son propriétaire légitime.