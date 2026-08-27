#!/usr/bin/env python3
"""Exécute un script PowerShell sur une VM Windows du parc via WinRM et journalise tout.

  LAB_SECRETS=/tmp/opencode/lab-secrets.json \
    python3 scripts/exec-win.py lab-win-01 Administrateur scripts/01-promouvoir-dc.ps1 logs/01-promotion-dc.log

Le mot de passe du compte Windows n'est jamais dans le dépôt : il est lu dans
LAB_WIN_PASSWORD, ou à défaut dans lab/parc.json (non suivi par git). Les jetons
{{ALICE_PWD}}, {{CHLOE_PWD}}, {{BRUNO_PWD}}, {{SVC_PWD}}, {{ADMIN_PWD}} sont
remplacés en mémoire à partir du fichier JSON pointé par LAB_SECRETS ; rien de
tout cela n'est écrit dans le journal ni affiché.

Code de sortie : celui de la commande distante, ou 1 en cas d'échec WinRM.
"""
import base64
import json
import os
import sys
import uuid
from datetime import datetime
from pathlib import Path

import winrm

RACINE = Path(__file__).resolve().parents[3]
VMS = {
    "lab-win-01": "192.168.99.21",
    "lab-win-02": "192.168.99.22",
    "192.168.99.21": "192.168.99.21",
    "192.168.99.22": "192.168.99.22",
}

JETONS = {
    "{{ADMIN_PWD}}": "admin",
    "{{ALICE_PWD}}": "alice",
    "{{CHLOE_PWD}}": "chloe",
    "{{BRUNO_PWD}}": "bruno",
    "{{SVC_PWD}}": "svc",
}


def mot_de_passe_admin() -> str:
    if os.environ.get("LAB_WIN_PASSWORD"):
        return os.environ["LAB_WIN_PASSWORD"]
    parc = RACINE / "lab/parc.json"
    data = json.loads(parc.read_text(encoding="utf-8"))
    return data["hyperviseur"]["compte_invite"]["windows"]["mot_de_passe"]


def executer_script(session, script: str):
    """Dépose le script en UTF-8 (BOM) sur la VM puis l'exécute.

    Un script PowerShell dépasse vite la limite de ligne de commande Windows
    (~8191 caractères) quand pywinrm le passe en -EncodedCommand : on l'envoie
    donc par fragments base64 dans C:\\Windows\\Temp, puis on l'exécute par -File.
    """
    chemin = f"C:\\Windows\\Temp\\lab-{uuid.uuid4().hex[:10]}.ps1"
    donnees = base64.b64encode(("\ufeff" + script).encode("utf-8")).decode("ascii")
    for position in range(0, len(donnees), 1500):
        fragment = donnees[position:position + 1500]
        commande = (
            "$ErrorActionPreference='Stop'; "
            f"[IO.File]::AppendAllText('{chemin}', "
            f"[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('{fragment}')))"
        )
        reponse = session.run_ps(commande)
        if reponse.status_code != 0:
            return reponse
    return session.run_ps(
        "Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force; "
        "$ErrorActionPreference='Stop'; "
        "$ok=$true; try { & '" + chemin + "' } catch { "
        "Write-Output ('ERREUR: ' + $_.Exception.Message); $ok=$false } "
        "finally { Remove-Item -LiteralPath '" + chemin + "' -ErrorAction SilentlyContinue }; "
        "if (-not $ok) { exit 1 } else { exit 0 }"
    )


def remplacer_jetons(script: str) -> str:
    chemin = os.environ.get("LAB_SECRETS")
    if not chemin:
        return script
    secrets = json.loads(Path(chemin).read_text(encoding="utf-8"))
    for jeton, cle in JETONS.items():
        if jeton in script:
            if cle not in secrets:
                raise SystemExit(f"secret manquant pour {jeton} dans {chemin}")
            script = script.replace(jeton, secrets[cle])
    return script


def main() -> int:
    if len(sys.argv) < 5:
        print(__doc__)
        return 2
    vm, utilisateur, chemin_script, chemin_journal = sys.argv[1:5]
    ip = VMS.get(vm, vm)
    script = Path(chemin_script).read_text(encoding="utf-8")
    script = remplacer_jetons(script)
    journal = Path(chemin_journal)
    journal.parent.mkdir(parents=True, exist_ok=True)

    entete = (
        f"==== {vm} ({ip}) · {Path(chemin_script).name} · "
        f"{datetime.now().astimezone().isoformat(timespec='seconds')} · "
        f"compte {utilisateur} ====\n"
    )
    session = winrm.Session(
        f"http://{ip}:5985/wsman",
        auth=(utilisateur, mot_de_passe_admin()),
        transport="ntlm",
        read_timeout_sec=900,
        operation_timeout_sec=850,
    )
    try:
        reponse = executer_script(session, script)
    except Exception as erreur:  # coupure lors d'un redémarrage, timeout réseau…
        with journal.open("a", encoding="utf-8") as flux:
            flux.write(entete)
            flux.write(f"[échec WinRM] {type(erreur).__name__} : {erreur}\n")
        print(f"échec WinRM : {type(erreur).__name__} : {erreur}", file=sys.stderr)
        return 1

    sortie = reponse.std_out.decode("cp850", errors="replace")
    erreurs = reponse.std_err.decode("cp850", errors="replace")
    # pywinrm renvoie les avertissements de progression en CLIXML sur stderr :
    # on ne garde que les lignes utiles, le bruit XML est ignoré.
    lignes_err = [
        l for l in erreurs.splitlines()
        if l.strip() and not l.startswith("#< CLIXML") and "<Objs " not in l
    ]
    with journal.open("a", encoding="utf-8") as flux:
        flux.write(entete)
        flux.write(sortie)
        if sortie and not sortie.endswith("\n"):
            flux.write("\n")
        if lignes_err:
            flux.write("-- stderr --\n" + "\n".join(lignes_err) + "\n")
        flux.write(f"-- fin · code {reponse.status_code} --\n\n")
    print(f"{vm} · {Path(chemin_script).name} · code {reponse.status_code} · "
          f"{len(sortie.splitlines())} ligne(s) → {chemin_journal}")
    return reponse.status_code


if __name__ == "__main__":
    sys.exit(main())
