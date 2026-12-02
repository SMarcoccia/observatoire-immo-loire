# Chargement de la bibliothèque standard os (Operating System)
# Construire des chemins de fichiers compatibles partout
# Lire les variables d'environnement
import os
import pandas as pd
from dotenv import load_dotenv
from sqlalchemy import create_engine, text

ANNEES = [2022, 2023, 2024, 2025]
DOSSIER_DATA = "data"


def creer_moteur_pg():
    """Crée la connexion SQLAlchemy à partir du fichier .env."""
    load_dotenv()
    user = os.getenv("PG_USER")
    password = os.getenv("PG_PASSWORD")
    host = os.getenv("PG_HOST", "localhost")
    port = os.getenv("PG_PORT", "5432")
    db = os.getenv("PG_DB", "dvf_loire")

    if not user or not password:
        raise ValueError("Identifiants PostgreSQL manquants dans le fichier .env.")

    url = f"postgresql+psycopg2://{user}:{password}@{host}:{port}/{db}"
    return create_engine(url)


def charger_donnees_brutes(engine) -> pd.DataFrame:
    """Lit les 4 fichiers CSV compressés et charge brut.dvf_brut."""
    liste_df = []
    for annee in ANNEES:
        # join permet de créer un chemin valide sur n'importe quel sys d'exploitation
        chemin = os.path.join(DOSSIER_DATA, f"dvf_42_{annee}.csv.gz")
        if not os.path.exists(chemin):
            # Levez d'une exception, arrêt du programme avec message d'erreur dans le terminal
            raise FileNotFoundError(f"Fichier introuvable : {chemin}")

        print(f"Lecture du fichier brut {chemin}...")
        df_annee = pd.read_csv(chemin, compression="gzip", low_memory=False)
        df_annee["annee_source"] = annee
        liste_df.append(df_annee)

    df_brut = pd.concat(liste_df, ignore_index=True)
    print(f"Total brut chargé en mémoire : {len(df_brut)} lignes.")

    print("Écriture dans PostgreSQL (brut.dvf_brut)...")
    # with garantit que si la requête réussit, elle est validé (COMMIT), et qu'elle est annulée (ROLLBACK) puis refermée proprement en cas d'erreur
    with engine.begin() as conn:
        conn.execute(text("DROP TABLE IF EXISTS brut.dvf_brut;"))

    df_brut.to_sql(
        name="dvf_brut", # Nom de la table
        con=engine, # Connexion à utiliser
        schema="brut", # Précise le dossier ou doit-être ranger la table brut.dvf_brut
        if_exists="replace", # Remplace (suppression puis création, évite les doublons) la table si existe déjà.
        index=False, # Empêche Pandas d'enregistrer sa colonne technique de numérotation de lignes comme une vrai colonne dans PostgrSQL
        chunksize=5000, # Découpe l'envoi en petits paquets de 5000 lignes à la fois, permet de transférer les données rapidement sans saturer la mémoire de l'ordinateur
    )
    print("Table brut.dvf_brut mise à jour avec succès.")
    return df_brut


def nettoyer_donnees(df_brut: pd.DataFrame):
    """Applique strictement les règles R1 à R9 du cahier des charges."""
    journal = []
    df = df_brut.copy()

    def enregistrer_etape(regle: str, description: str, df_avant: pd.DataFrame, df_apres: pd.DataFrame):
        # nunique compte le nombre une seul fois (ex. : [101, 101, 102, 103] -> renverra 3)
        ventes_avant = df_avant["id_mutation"].nunique() if "id_mutation" in df_avant.columns else 0
        ventes_apres = df_apres["id_mutation"].nunique() if "id_mutation" in df_apres.columns else 0
        journal.append({
            "regle": regle,
            "description": description,
            "lignes_avant": len(df_avant), # Compte le nombre de lignes total de la table avant nettoyage
            "lignes_apres": len(df_apres), # Compte le nombre de lignes total de la table après nettoyage
            "lignes_rejetees": len(df_avant) - len(df_apres),
            "ventes_avant": ventes_avant,
            "ventes_apres": ventes_apres,
            "ventes_exclues": ventes_avant - ventes_apres,
        })

    # R1 : Garder les lignes dont nature_mutation vaut « Vente »
    df_avant = df
    df = df[df["nature_mutation"] == "Vente"].copy()
    enregistrer_etape("R1", "Garder les lignes dont nature_mutation vaut Vente", df_avant, df)

    # R2 : Garder les lignes dont date_mutation est comprise entre le 01/01/2022 et le 31/12/2025
    df_avant = df
    df["date_mutation"] = pd.to_datetime(df["date_mutation"], errors="coerce")
    df = df[(df["date_mutation"] >= "2022-01-01") & (df["date_mutation"] <= "2025-12-31")].copy()
    enregistrer_etape("R2", "Garder les dates entre le 01/01/2022 et le 31/12/2025", df_avant, df)

    # R3 : Supprimer les lignes sans valeur_fonciere
    df_avant = df
    df["valeur_fonciere"] = pd.to_numeric(df["valeur_fonciere"], errors="coerce")
    df = df[df["valeur_fonciere"].notna()].copy()
    enregistrer_etape("R3", "Supprimer les lignes sans valeur_fonciere", df_avant, df)

    # R4 : Retirer les ventes (id_mutation) qui contiennent au moins un « Local industriel. commercial ou assimilé »
    df_avant = df
    mutations_indus = df.loc[
        df["type_local"] == "Local industriel. commercial ou assimilé",
        "id_mutation",
    ].unique()
    df = df[~df["id_mutation"].isin(mutations_indus)].copy()
    enregistrer_etape("R4", "Retirer les ventes contenant un local industriel, commercial ou assimile", df_avant, df)

    # R5 : Ne garder que Maison ou Appartement, puis dédupliquer hors colonnes de culture et surface_terrain
    df_avant = df
    df = df[df["type_local"].isin(["Maison", "Appartement"])].copy()
    colonnes_exclues_dedup = {
        "code_nature_culture",
        "nature_culture",
        "code_nature_culture_speciale",
        "nature_culture_speciale",
        "surface_terrain",
    }
    colonnes_dedup = [col for col in df.columns if col not in colonnes_exclues_dedup]
    df = df.drop_duplicates(subset=colonnes_dedup).copy()
    enregistrer_etape("R5", "Garder Maison/Appartement et deduplication hors natures de culture", df_avant, df)

    # R6 : Garder les ventes (id_mutation) qui ne comptent plus qu'une seule ligne
    df_avant = df
    comptage_mutations = df["id_mutation"].value_counts()
    mutations_uniques = comptage_mutations[comptage_mutations == 1].index
    df = df[df["id_mutation"].isin(mutations_uniques)].copy()
    enregistrer_etape("R6", "Garder uniquement les ventes (id_mutation) a une seule ligne", df_avant, df)

    # R7 : Garder les ventes dont surface_reelle_bati est d'au moins 9 m²
    df_avant = df
    df["surface_reelle_bati"] = pd.to_numeric(df["surface_reelle_bati"], errors="coerce")
    df = df[df["surface_reelle_bati"] >= 9].copy()
    enregistrer_etape("R7", "Garder les ventes avec surface_reelle_bati >= 9 m2", df_avant, df)

    # R8 : Calculer prix_m2 = valeur_fonciere / surface_reelle_bati
    df_avant = df
    df["prix_m2"] = df["valeur_fonciere"] / df["surface_reelle_bati"]
    enregistrer_etape("R8", "Calculer prix_m2 = valeur_fonciere / surface_reelle_bati", df_avant, df)

    # R9 : Garder les ventes dont valeur_fonciere >= 10 000 € et prix_m2 entre 200 et 8 000 €/m²
    df_avant = df
    df = df[
        (df["valeur_fonciere"] >= 10000)
        & (df["prix_m2"] >= 200)
        & (df["prix_m2"] <= 8000)
    ].copy()
    enregistrer_etape("R9", "Garder valeur_fonciere >= 10 000 EUR et prix_m2 entre 200 et 8 000 EUR/m2", df_avant, df)

    # Normalisation complémentaire des communes pour la jointure DWH
    if "code_commune" in df.columns:
        df["code_commune"] = df["code_commune"].astype(str).str.strip().str.zfill(5)
    if "nom_commune" in df.columns:
        df["nom_commune"] = df["nom_commune"].astype(str).str.strip().str.upper()

    df_qualite = pd.DataFrame(journal)
    return df, df_qualite


def charger_staging(engine, df_ventes: pd.DataFrame, df_qualite: pd.DataFrame) -> None:
    """Enregistre les tables staging.ventes et staging.rapport_qualite dans PostgreSQL."""
    print("Écriture dans PostgreSQL (staging.ventes et staging.rapport_qualite)...")
    df_ventes.to_sql(
        name="ventes",
        con=engine,
        schema="staging",
        if_exists="replace",
        index=False,
        chunksize=5000,
    )
    df_qualite.to_sql(
        name="rapport_qualite",
        con=engine,
        schema="staging",
        if_exists="replace",
        index=False,
    )
    print(f"Succès : {len(df_ventes)} ventes propres enregistrées dans staging.ventes.")


if __name__ == "__main__":
    moteur = creer_moteur_pg()
    donnees_brutes = charger_donnees_brutes(moteur)
    donnees_propres, rapport_qualite = nettoyer_donnees(donnees_brutes)
    charger_staging(moteur, donnees_propres, rapport_qualite)
