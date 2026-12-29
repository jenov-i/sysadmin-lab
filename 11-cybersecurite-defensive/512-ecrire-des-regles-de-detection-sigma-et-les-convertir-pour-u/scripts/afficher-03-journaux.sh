#!/bin/bash
# Capture 03 — journaux réels produits sur lab-linux-04 (scénario et contrôle).
printf '\033[?25l'
echo
echo "=== 11-512 · Journaux reels captures le 2027-01-01 (UTC) ==="
for f in auth-scenario.log syslog-scenario.log audit-scenario.log; do
  printf '  %-22s : %4s lignes · %7s octets\n' "$f" "$(wc -l < /var/tmp/512/preuves/$f)" "$(stat -c %s /var/tmp/512/preuves/$f)"
done
printf '  %-22s : %4s lignes · %7s octets\n' "auth-controle.log" "$(wc -l < /var/tmp/512/preuves/auth-controle.log)" "$(stat -c %s /var/tmp/512/preuves/auth-controle.log)"
printf '  %-22s : %4s lignes · %7s octets\n' "audit-controle.log" "$(wc -l < /var/tmp/512/preuves/audit-controle.log)" "$(stat -c %s /var/tmp/512/preuves/audit-controle.log)"
echo
echo "-- auth.log : evenements reels du scenario --"
python3 - <<'PY'
import re
from pathlib import Path
raw = Path("/var/tmp/512/preuves/auth-scenario.log").read_text(errors="replace").splitlines()
def show(pred, label):
    for l in raw:
        if pred(l):
            msg = re.sub(r"^.*?\d\d:\d\d:\d\d lab-linux-04 ", "", l)
            if "COMMAND=" in msg:
                msg = "sudo COMMAND=" + msg.split("COMMAND=", 1)[1]
            print("  %-8s %s" % (label, msg[:60]))
            break
show(lambda l: "Failed password for test" in l, "SSH test")
show(lambda l: "Failed password for root" in l, "SSH root")
show(lambda l: "invalid user inconnu512" in l, "SSH inconnu")
show(lambda l: "new user: name=" in l, "useradd")
show(lambda l: "add 'soc-analyste'" in l, "usermod")
show(lambda l: "cat /etc/shadow" in l, "sudo")
print("  Compteurs reels : Failed password=%d · root=%d · comptes=%d · shadow=%d" % (
    sum("Failed password for" in l for l in raw),
    sum(("Failed password for root" in l or "Invalid user root" in l) for l in raw),
    sum("new user: name=" in l for l in raw),
    sum("cat /etc/shadow" in l for l in raw)))
PY
echo
echo "-- audit.log : watches et execve (donnees reelles) --"
python3 - <<'PY'
import json
from pathlib import Path
for line in Path("/var/tmp/512/preuves/events/file-scenario.jsonl").read_text().splitlines():
    d = json.loads(line)
    print("  fichier  %-10s %-7s %s" % (d["audit"]["key"], d["event"]["action"], d["TargetFilename"]))
for line in Path("/var/tmp/512/preuves/events/process-scenario.jsonl").read_text().splitlines():
    d = json.loads(line)
    if "/dev/tcp/" in d["CommandLine"] or "usermod" in d["Image"]:
        print("  execve   %-10s %s" % (d["User"], d["CommandLine"][:56]))
PY
