#!/bin/bash
# 11 — après redémarrage : les deux services reviennent, l'état est conservé et
# l'attaque reste refusée.
set -uo pipefail

echo "=== Après redémarrage ==="
echo "démarrage : $(uptime -s)   ·   maintenant : $(date -Is)"
echo
for u in banque attaquant; do
  printf '  %-9s %s / %s\n' "$u" "$(systemctl is-enabled "$u")" "$(systemctl is-active "$u")"
done
echo
ss -tln | grep -E ':(8080|8081)\b' | awk '{print "  écoute " $4}'
echo
echo "--- soldes conservés dans /var/lib/banque/etat.json ---"
python3 - <<'PY'
import json
e = json.load(open("/var/lib/banque/etat.json"))
for nom in ("alice", "bob", "mallory"):
    print(f"  {nom:8s} {e['soldes'][nom]:8.2f} €")
print(f"  sessions enregistrées : {len(e['sessions'])}")
PY
echo
echo "--- la même attaque, après redémarrage ---"
CJ=/tmp/cookies-reboot.txt
curl -sS -c "$CJ" -o /dev/null \
  'http://127.0.0.1:8080/connexion?utilisateur=alice&motdepasse=lab'
code=$(curl -sS -b "$CJ" -o /tmp/r3.html -w '%{http_code}' \
  -H 'Origin: http://127.0.0.1:8081' \
  -d 'montant=500.00&vers=mallory' http://127.0.0.1:8080/virement)
echo "  réponse : $code"
echo "  page    : $(grep -o '<h1>[^<]*</h1>' /tmp/r3.html | sed 's/<[^>]*>//g')"
echo
echo "--- journal du service banque ---"
journalctl -u banque -n 4 --no-pager -o cat | sed 's/^/  /'
