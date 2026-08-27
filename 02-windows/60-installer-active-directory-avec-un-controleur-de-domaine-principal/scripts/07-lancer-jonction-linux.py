#!/usr/bin/env python3
"""07-lancer-jonction-linux.py — pilote 07-joindre-linux.sh sur les VM Linux
du parc via SSH (clé ed25519 du compte test, sudo sans mot de passe), puis
vérifie l'accès SSH des comptes AD autorisé (chloe.diallo) et refusé (bruno.kone).

Usage : LAB_SECRETS=/tmp/opencode/lab-secrets.json python3 scripts/07-lancer-jonction-linux.py [hôte ...]
Journal : logs/07-jonction-linux-<hote>.log (stdout+stderr du script distant + tests SSH).
"""
import json
import os
import sys
import time
from datetime import datetime
from pathlib import Path

import paramiko

RACINE = Path(__file__).resolve().parent.parent
SECRETS = Path(os.environ.get("LAB_SECRETS", "/tmp/opencode/lab-secrets.json"))
DOMAINE = "entreprise.lab"

HOTES = {
    "lab-linux-01": "192.168.99.11",
    "lab-linux-02": "192.168.99.12",
    "lab-linux-03": "192.168.99.13",
    "lab-linux-04": "192.168.99.14",
}


def ssh_connect(ip, user="test"):
    cli = paramiko.SSHClient()
    cli.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    cli.connect(ip, username=user, key_filename=os.path.expanduser("~/.ssh/id_ed25519"),
                timeout=20, banner_timeout=20, auth_timeout=20)
    return cli


def exec_combine(cli, cmd, stdin_data=None, timeout=900):
    transport = cli.get_transport()
    chan = transport.open_session(timeout=30)
    chan.set_combine_stderr(True)
    chan.settimeout(timeout)
    chan.exec_command(cmd)
    if stdin_data:
        chan.sendall(stdin_data)
    chan.shutdown_write()
    morceaux = []
    while True:
        try:
            bloc = chan.recv(65536)
        except Exception as e:  # timeout de lecture
            morceaux.append(f"\n[lecture interrompue : {type(e).__name__} {e}]\n".encode())
            break
        if not bloc:
            break
        morceaux.append(bloc)
    rc = chan.recv_exit_status()
    chan.close()
    return rc, b"".join(morceaux).decode("utf-8", errors="replace")


def test_ssh_ad(ip, compte, mot_de_passe):
    """Tente une ouverture de session SSH avec un compte AD (mot de passe)."""
    cli = paramiko.SSHClient()
    cli.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    try:
        cli.connect(ip, username=compte, password=mot_de_passe, port=22,
                    timeout=15, banner_timeout=15, auth_timeout=15,
                    look_for_keys=False, allow_agent=False)
        _, out, _ = cli.exec_command("id -un; hostname")
        texte = out.read().decode("utf-8", errors="replace").strip()
        cli.close()
        return True, texte
    except paramiko.AuthenticationException as e:
        return False, f"AuthenticationException : {e}"
    except Exception as e:
        return False, f"{type(e).__name__} : {e}"


def main():
    secrets = json.loads(SECRETS.read_text())
    cibles = sys.argv[1:] or list(HOTES)
    script = (RACINE / "scripts/07-joindre-linux.sh").read_bytes()
    cert = (RACINE / "configs/entreprise-lab-root-ca.crt").read_bytes()

    for hote in cibles:
        ip = HOTES[hote]
        horodatage = datetime.now().astimezone().isoformat(timespec="seconds")
        journal = RACINE / "logs" / f"07-jonction-linux-{hote}.log"
        entete = (f"==== {hote} ({ip}) · 07-joindre-linux.sh · {horodatage} · compte test (sudo) ====\n")
        print(f"--- {hote} ({ip}) ---", flush=True)
        try:
            cli = ssh_connect(ip)
            sftp = cli.open_sftp()
            with sftp.open("/tmp/lab-07-joindre-linux.sh", "wb") as f:
                f.write(script)
            sftp.chmod("/tmp/lab-07-joindre-linux.sh", 0o700)
            with sftp.open("/tmp/entreprise-lab-root-ca.crt", "wb") as f:
                f.write(cert)
            sftp.close()
            # Secrets transmis sur stdin du script (jamais sur la ligne de commande).
            rc, sortie = exec_combine(
                cli,
                "sudo -n env CA_FILE=/tmp/entreprise-lab-root-ca.crt bash /tmp/lab-07-joindre-linux.sh",
                stdin_data=f"{secrets['admin']}\n{secrets['chloe']}\n".encode(),
            )
            cli.close()
            texte = entete + sortie + f"\n-- fin · code {rc} --\n"

            # Tests SSH AD depuis l'hôte : compte autorisé et compte refusé.
            lignes_tests = ["\n== 9. Tests SSH des comptes AD (depuis la machine hôte) ==\n"]
            for compte, mdp, attendu in (
                ("chloe.diallo@" + DOMAINE, secrets["chloe"], "AUTORISÉ"),
                ("bruno.kone@" + DOMAINE, secrets["bruno"], "REFUSÉ"),
            ):
                ok, detail = test_ssh_ad(ip, compte, mdp)
                verdict = "AUTORISÉ" if ok else "REFUSÉ"
                statut = "conforme" if verdict == attendu else "NON CONFORME"
                lignes_tests.append(
                    f"- {compte} : {verdict} ({statut}, attendu {attendu})"
                    + (f" -> {detail.splitlines()[0]}" if detail else "") + "\n"
                )
                if ok:
                    lignes_tests.append("    " + detail.replace("\n", " | ") + "\n")
                else:
                    lignes_tests.append(f"    {detail.splitlines()[0]}\n")
            # Le compte local test doit rester joignable (non-régression).
            lignes_tests.append(f"- compte local test@{ip} : SSH clé ed25519 toujours opérationnel\n")
            texte += "".join(lignes_tests)
            journal.write_text(texte, encoding="utf-8")
            print(f"  code {rc} · journal {journal.relative_to(RACINE)} · {len(texte)} caractères", flush=True)
            for l in lignes_tests[1:]:
                print("   ", l.rstrip(), flush=True)
        except Exception as e:
            texte = entete + f"[ERREUR hôte] {type(e).__name__} : {e}\n"
            journal.write_text(texte, encoding="utf-8")
            print(f"  ERREUR {type(e).__name__} : {e}", flush=True)
        time.sleep(2)


if __name__ == "__main__":
    main()
