#!/usr/bin/env python3
"""09-captures-windows.py — captures réelles des consoles Windows (lab-win-01
et lab-win-02) via VMware : dépôt des scripts d'affichage par WinRM, exécution
interactive dans la session ouverte (runProgramInGuest -activeWindow
-interactive), puis captureScreen.

La session console est déverrouillée si nécessaire par un redémarrage
(l'auto-ouverture de session du labo est active) : les captures sont prises
dans les secondes qui suivent, avant le verrouillage automatique.

Usage : LAB_SECRETS=/tmp/opencode/lab-secrets.json python3 scripts/09-captures-windows.py [lab-win-01 lab-win-02]
"""
import base64
import json
import os
import struct
import subprocess
import sys
import time
from pathlib import Path

import winrm
import warnings

warnings.filterwarnings("ignore")

RACINE = Path(__file__).resolve().parent.parent
SECRETS = json.loads(Path(os.environ.get("LAB_SECRETS", "/tmp/opencode/lab-secrets.json")).read_text())
VMWARE = Path.home() / "vmware"

CIBLES = {
    "lab-win-01": {
        "ip": "192.168.99.21",
        "vmx": "lab-win-01/lab-win-01.vmx",
        "winrm": (r"ENTREPRISE\Administrateur", SECRETS["admin"]),
        "interactif": (r"ENTREPRISE\jenos", SECRETS["jenos"]),
        "dossier": r"C:\Windows\Temp",
        "methode": "vmrun",
        "vues": [
            ("shot-01-domaine", "screenshots/01-dc-domaine-dns.png"),
            ("shot-03-gpo-audit", "screenshots/03-gpo-audit-durcissement.png"),
        ],
    },
    "lab-win-02": {
        "ip": "192.168.99.22",
        "vmx": "lab-win-02/lab-win-02.vmx",
        "winrm": ("client1", SECRETS["client1"]),
        "interactif": ("client1", SECRETS["client1"]),
        # Le jeton interactif de client1 est filtre par l'UAC : les scripts
        # d'affichage sont deposes dans C:\Users\Public et lances par une
        # tache planifiee /it /rl HIGHEST (session 1, privilegiee).
        "dossier": r"C:\Users\Public\labshot",
        "methode": "tache",
        "vues": [
            ("shot-04-client", "screenshots/04-client-windows-joint.png"),
        ],
    },
}


def session_winrm(ip, ident):
    return winrm.Session(f"http://{ip}:5985/wsman", auth=ident, transport="ntlm",
                         read_timeout_sec=90, operation_timeout_sec=80)


def run_ps(s, script):
    r = s.run_ps("$ProgressPreference='SilentlyContinue'; " + script)
    return r.status_code, (r.std_out + r.std_err).decode("cp850", errors="replace")


def deposer_b64(s, distant, donnees):
    """Ecrit un fichier binaire (PS1 UTF-8 BOM ou CMD) par fragments base64."""
    b64 = base64.b64encode(donnees).decode("ascii")
    rc, out = run_ps(s, f"if (Test-Path '{distant}') {{ Remove-Item '{distant}' -Force }}")
    for i in range(0, len(b64), 1500):
        morceau = b64[i:i + 1500]
        rc, out = run_ps(
            s,
            f"$b=[Convert]::FromBase64String('{morceau}'); "
            f"$f=[IO.File]::Open('{distant}', 'Append', 'Write'); $f.Write($b, 0, $b.Length); $f.Close()",
        )
        if rc != 0:
            raise RuntimeError(f"écriture de {distant} échouée : {out[:200]}")


def etat_console(s):
    rc, out = run_ps(s, "Write-Output ('user=' + (Get-CimInstance Win32_ComputerSystem).UserName)")
    return out.strip()


def attendre_session(s, delai=150):
    """Attend la fin de l'auto-ouverture de session (UserName renseigne par Windows)."""
    debut = time.time()
    while time.time() - debut < delai:
        try:
            etat = etat_console(s)
            if "user=" in etat and not etat.rstrip().endswith("user="):
                return True, etat
        except Exception:
            pass
        time.sleep(3)
    return False, "délai dépassé"


def capturer(nom, cfg):
    ip = cfg["ip"]
    vmx = str(VMWARE / cfg["vmx"])
    s = session_winrm(ip, cfg["winrm"])

    # 1. Redémarrer la VM : l'auto-ouverture de session du labo ouvre une
    # session console neuve et déverrouillée (le verrouillage automatique
    # InactivityTimeoutSecs=900 intervient ensuite au bout de 15 min).
    sans_reboot = os.environ.get("CAPTURE_SANS_REBOOT") == "1"
    if not sans_reboot:
        print(f"  [{nom}] redémarrage pour disposer d'une session console neuve...", flush=True)
        try:
            s.run_ps("shutdown.exe /r /t 0 /f")
        except Exception:
            pass
        time.sleep(15)
        for essai in range(40):
            try:
                s = session_winrm(ip, cfg["winrm"])
                ok, etat = attendre_session(s, delai=15)
                if ok:
                    print(f"  [{nom}] session ouverte : {etat}", flush=True)
                    time.sleep(15)
                    break
            except Exception:
                pass
            time.sleep(4)
        else:
            print(f"  [{nom}] ÉCHEC : session non rouverte", flush=True)
            return False
    else:
        print(f"  [{nom}] session existante réutilisée : {etat_console(s)}", flush=True)
        time.sleep(2)

    # 2. Déposer les scripts d'affichage.
    dossier = RACINE / "configs" / "captures" / nom
    distant_dir = cfg.get("dossier", r"C:\Windows\Temp")
    if cfg.get("methode") == "tache":
        run_ps(s, f"New-Item -ItemType Directory -Force -Path '{distant_dir}' | Out-Null")
    for base, _ in cfg["vues"]:
        ps1 = (dossier / f"{base}.ps1").read_text(encoding="utf-8")
        cmd = (dossier / f"{base}.cmd").read_text(encoding="utf-8").replace("\r\n", "\n").replace("\n", "\r\n")
        if distant_dir != r"C:\Windows\Temp":
            cmd = cmd.replace("C:\\Windows\\Temp\\", distant_dir + "\\")
        deposer_b64(s, rf"{distant_dir}\{base}.ps1", b"\xef\xbb\xbf" + ps1.encode("utf-8"))
        deposer_b64(s, rf"{distant_dir}\{base}.cmd", cmd.encode("ascii"))
        print(f"  [{nom}] {base}.ps1/.cmd déposés dans {distant_dir}", flush=True)

    # 3. Afficher puis capturer chaque vue.
    gu, gp = cfg["interactif"]
    for base, sortie in cfg["vues"]:
        dest = RACINE / sortie
        dest.parent.mkdir(parents=True, exist_ok=True)
        if dest.exists():
            dest.unlink()
        p = None
        if cfg.get("methode") == "tache":
            tache = f"LabShot-{base}"
            script = rf"{distant_dir}\{base}.cmd"
            ps = (
                f"$a = @('/create','/tn','{tache}','/tr','cmd.exe /k {script}','/sc','once','/st','23:59',"
                f"'/ru','{gu}','/rp','{gp}','/it','/rl','HIGHEST','/f'); "
                f"& schtasks.exe @a 2>&1 | Out-Null; & schtasks.exe /run /tn '{tache}' 2>&1 | Out-Null"
            )
            run_ps(s, ps)
            time.sleep(9)
        else:
            p = subprocess.Popen(
                ["vmrun", "-T", "ws", "-gu", gu, "-gp", gp, "runProgramInGuest", vmx,
                 "-activeWindow", "-interactive", rf"{distant_dir}\{base}.cmd"],
                stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            )
            time.sleep(7)
        c = subprocess.run(
            ["vmrun", "-T", "ws", "-gu", cfg["winrm"][0], "-gp", cfg["winrm"][1], "captureScreen", vmx, str(dest)],
            capture_output=True, text=True,
        )
        taille = dest.stat().st_size if dest.exists() else 0
        dims = None
        if taille > 28:
            entete = dest.read_bytes()[:26]
            if entete[:8] == b"\x89PNG\r\n\x1a\n":
                dims = struct.unpack(">II", entete[16:24])
        print(f"  [{nom}] capture {sortie} : {taille} octets, {dims}, vmrun code {c.returncode}", flush=True)
        if p is not None:
            try:
                p.communicate(timeout=40)
            except Exception:
                p.kill()
        else:
            run_ps(s, f"& schtasks.exe /delete /tn 'LabShot-{base}' /f 2>&1 | Out-Null; "
                      f"Stop-Process -Name cmd,powershell -Force -ErrorAction SilentlyContinue")
        time.sleep(1)
    return True


def main():
    cibles = sys.argv[1:] or list(CIBLES)
    for nom in cibles:
        print(f"--- {nom} ---", flush=True)
        capturer(nom, CIBLES[nom])


if __name__ == "__main__":
    main()
