#!/bin/bash
# 12 — vue courte après redémarrage : services, état, attaque toujours refusée.
set -uo pipefail

echo "démarrage : $(uptime -s)   ·   maintenant : $(date +%H:%M:%S)"
echo
for u in banque attaquant; do
  printf '  %-9s %s / %s\n' "$u" "$(systemctl is-enabled "$u")" "$(systemctl is-active "$u")"
done
ss -tln | grep -E ':(8080|8081)\b' | awk '{print "  écoute " $4}'
echo
echo "--- soldes relus dans /var/lib/banque/etat.json ---"
python3 - <<'PY'
import json
e = json.load(open("/var/lib/banque/etat.json"))
print("  " + " · ".join(f"{n} {e['soldes'][n]:.2f} €" for n in ("alice", "bob", "mallory")))
print(f"  {len(e['virements'])} virements enregistrés, {len(e['sessions'])} sessions")
PY
echo
echo "--- la même attaque, après redémarrage ---"
CJ=/tmp/cookies-reboot-shot.txt
rm -f "$CJ"
curl -sS -c "$CJ" -o /dev/null \
  'http://127.0.0.1:8080/connexion?utilisateur=alice&motdepasse=lab'
code=$(curl -sS -b "$CJ" -o /tmp/r4.html -w '%{http_code}' \
  -H 'Origin: http://127.0.0.1:8081' \
  -d 'montant=500.00&vers=mallory' http://127.0.0.1:8080/virement)
echo "  réponse $code"
echo "  page    : $(grep -o '<h1>[^<]*</h1>' /tmp/r4.html | sed 's/<[^>]*>//g')"
python3 - <<'PY'
import re
lignes = [l for l in open("/var/log/banque/evenements.log", encoding="utf-8")
          if "POST /virement 403" in l]
m = re.match(r"(\S+)T(\S+) \S+ POST /virement 403 (.*)", lignes[-1].strip())
print(f"  {m.group(2)}  403  {m.group(3)}")
PY
