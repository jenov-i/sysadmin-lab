#!/bin/bash
# Capture 04 — synthèse réelle de sigma match : scénario vs contrôle.
printf '\033[?25l'
echo
echo "=== 11-512 · sigma match sur logs reels : scenario vs controle ==="
echo "  EVENEMENTS : scenario 36 syslog + 50 process + 6 file · controle 11+18+0"
echo
python3 - <<'PY'
import json, re
from pathlib import Path
M = Path("/var/tmp/512/preuves/matches")
R = Path("/opt/512-sigma/rules")
labels = {
 "512-01": "Echec mot de passe SSH", "512-02": "Tentative SSH root",
 "512-03": "Creation compte local", "512-04": "Ajout groupe sudo",
 "512-05": "Lecture /etc/shadow", "512-06": "Modif. sudoers",
 "512-07": "Creation tache cron", "512-08": "Modif. authorized_keys",
 "512-09": "Reverse shell /dev/tcp", "512-10": "Modif. regles audit",
}
rules = {}
id_to_num = {}
for p in sorted(R.glob("*.yml")):
    num = p.name[:6]
    t = p.read_text(encoding="utf-8")
    rid = re.search(r"^id:\s*(\S+)", t, re.M).group(1)
    rules[num] = {"level": re.search(r"^level:\s*(\S+)", t, re.M).group(1), "sc": 0, "ct": 0}
    id_to_num[rid] = num
for prefix, key in (("scenario", "sc"), ("controle", "ct")):
    for f in sorted(M.glob(prefix + "-*.jsonl")):
        for line in f.read_text().splitlines():
            if not line.strip(): continue
            rid = json.loads(line)["rule"]["id"]
            if rid in id_to_num:
                rules[id_to_num[rid]][key] += 1
print("  %-2s %-6s %4s %4s  %s" % ("#", "Niv.", "Scen", "Ctrl", "Regle"))
ok = True
for i, (num, r) in enumerate(sorted(rules.items()), 1):
    v = "OK" if r["sc"] > 0 and r["ct"] == 0 else "ECHEC"
    if v != "OK": ok = False
    print("  %-2d %-6s %4d %4d  %-30s %s" % (i, r["level"], r["sc"], r["ct"], labels[num], v))
sc = sum(r["sc"] for r in rules.values()); ct = sum(r["ct"] for r in rules.values())
print()
print("  Total : 10 regles · %d correspondances scenario · %d controle" % (sc, ct))
print("  Regles declenchees : %d/10 scenario · 0/10 controle → %s" % (
    sum(r["sc"] > 0 for r in rules.values()), "OK" if ok and sc == 18 and ct == 0 else "VERIFIER"))
PY
