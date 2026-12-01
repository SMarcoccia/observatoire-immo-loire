import hashlib
import os
from datetime import datetime, timezone
import pandas as pd
import requests

ANNEES = [2022, 2023, 2024, 2025]
DOSSIER_DATA = "data"
CHEMIN_MANIFESTE = os.path.join("docs", "manifeste_donnees.csv")


def calculer_sha256(chemin_fichier: str) -> str:
    """Calcule l'empreinte SHA256 d'un fichier par blocs."""
    h = hashlib.sha256()
    with open(chemin_fichier, "rb") as f:
        for bloc in iter(lambda: f.read(8192), b""):
            h.update(bloc)
    return h.hexdigest()


def verifier_instantané() -> None:
    """Vérifie que les fichiers locaux correspondent au manifeste existant."""
    print("Manifeste trouvé : vérification de l'instantané figé...")
    manifeste = pd.read_csv(CHEMIN_MANIFESTE)

    for _, ligne in manifeste.iterrows():
        annee = int(ligne["annee"])
        sha_attendu = str(ligne["sha256"])
        chemin_local = os.path.join(DOSSIER_DATA, f"dvf_42_{annee}.csv.gz")

        if not os.path.exists(chemin_local):
            raise FileNotFoundError(
                f"Fichier manquant ({chemin_local}). "
                "Récupérez la copie de référence de l'équipe."
            )

        sha_actuel = calculer_sha256(chemin_local)
        if sha_actuel != sha_attendu:
            raise ValueError(
                f"Empreinte SHA256 différente pour {chemin_local}. "
                "Récupérez la copie de référence de l'équipe."
            )

    print("Succès : les 4 fichiers locaux sont conformes au manifeste.")


def telecharger_fichiers() -> None:
    """Télécharge et valide les 4 fichiers DVF puis crée le manifeste."""
    print("Aucun manifeste trouvé : téléchargement initial des données DVF (Loire 42)...")
    os.makedirs(DOSSIER_DATA, exist_ok=True)
    os.makedirs("docs", exist_ok=True)
    enregistrements = []


    domaine = "https://files." + "data.gouv.fr"
    dossier = "/geo-dvf" + "/latest" + "/csv/"



    for annee in ANNEES:
        url = domaine + dossier + str(annee) + "/departements/42.csv.gz"
        chemin_final = os.path.join(DOSSIER_DATA, f"dvf_42_{annee}.csv.gz")
        chemin_part = chemin_final + ".part"

        print(f"Téléchargement de l'année {annee}...")
        try:
            reponse = requests.get(url, timeout=60)
            reponse.raise_for_status()

            with open(chemin_part, "wb") as f:
                f.write(reponse.content)

            # Lecture intégrale pour vérifier que le fichier compressé n'est pas tronqué
            df_test = pd.read_csv(chemin_part, compression="gzip", low_memory=False)
            if len(df_test) == 0:
                raise ValueError(f"Le fichier pour {annee} ne contient aucune ligne.")

            os.replace(chemin_part, chemin_final)

            enregistrements.append({
                "annee": annee,
                "url": url,
                "date_telechargement": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                "last_modified": reponse.headers.get("Last-Modified", ""),
                "taille": os.path.getsize(chemin_final),
                "sha256": calculer_sha256(chemin_final),
            })
            print(f"  -> {annee} validé ({len(df_test)} lignes).")

        except Exception as e:
            if os.path.exists(chemin_part):
                os.remove(chemin_part)
            raise RuntimeError(f"Échec lors du téléchargement de {annee} : {e}") from e

    df_manifeste = pd.DataFrame(enregistrements)
    df_manifeste.to_csv(CHEMIN_MANIFESTE, index=False)
    print(f"Téléchargement terminé. Manifeste créé : {CHEMIN_MANIFESTE}")


if __name__ == "__main__":
    if os.path.exists(CHEMIN_MANIFESTE):
        verifier_instantané()
    else:
        telecharger_fichiers()
