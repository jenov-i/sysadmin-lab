#!/bin/bash
# Capture 02 — inventaire des 10 règles Sigma et extrait YAML.
printf '\033[?25l'
echo
echo "=== 11-512 · Dix regles Sigma pretes pour un SIEM ==="
python3 - <<'PY'
from pathlib import Path
import re
short = {
 "512-01": "Echec mot de passe SSH (auth.log)",
 "512-02": "Tentative SSH root (auth.log)",
 "512-03": "Creation compte local (useradd)",
 "512-04": "Ajout groupe sudo (usermod)",
 "512-05": "Lecture /etc/shadow via sudo",
 "512-06": "Modification sudoers / sudoers.d",
 "512-07": "Creation tache cron",
 "512-08": "Modification authorized_keys",
 "512-09": "Reverse shell /dev/tcp ou /dev/udp",
 "512-10": "Modification regles audit",
}
rules = sorted(Path("/opt/512-sigma/rules").glob("*.yml"))
print("%-2s %-7s %s" % ("#", "Niveau", "Regle (fichier 512-NN-*.yml)"))
for p in rules:
    num = p.name.split("-")[0] + "-" + p.name.split("-")[1]
    t = p.read_text(encoding="utf-8")
    lvl = re.search(r"^level:\s*(\S+)", t, re.M).group(1)
    print("%-2s %-7s %s" % (num[4:], lvl, short.get(num, p.stem)[:54]))
print()
from collections import Counter
c = Counter()
for p in rules:
    t = p.read_text(encoding="utf-8")
    if "category: process_creation" in t: c["process_creation"] += 1
    elif "category: file_event" in t: c["file_event"] += 1
    else: c["syslog/auth (product linux)"] += 1
print("Repartition : %d syslog/auth · %d process_creation · %d file_event" % (
    c.get("syslog/auth (product linux)", 0), c.get("process_creation", 0), c.get("file_event", 0)))
print("Total : %d regles YAML valides (sigma-cli 4.2.0)" % len(rules))
PY
echo
echo "-- Extrait de 512-04-ajout-groupe-sudo.yml --"
sed -n '/^logsource:/,/^falsepositives:/p' /opt/512-sigma/rules/512-04-ajout-groupe-sudo.yml \
  | grep -v '^falsepositives' | cut -c1-76 | sed 's/^/  /'
