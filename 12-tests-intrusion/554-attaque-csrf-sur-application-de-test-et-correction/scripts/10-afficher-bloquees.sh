#!/bin/bash
# 10 — vue courte : la même attaque, deux fois, refusée.
set -euo pipefail
CJ=/tmp/cookies-block.txt

rm -f "$CJ"
curl -sS -c "$CJ" -o /dev/null \
  'http://127.0.0.1:8080/connexion?utilisateur=alice&motdepasse=lab'

echo "=== 1. Requête depuis la page de l'attaquant (8081) ==="
code=$(curl -sS -b "$CJ" -o /tmp/r1.html -w '%{http_code}' \
  -H 'Origin: http://127.0.0.1:8081' \
  -d 'montant=500.00&vers=mallory' http://127.0.0.1:8080/virement)
echo "  réponse $code"
echo "  page    : $(grep -o '<h1>[^<]*</h1>' /tmp/r1.html | sed 's/<[^>]*>//g')"
grep -o 'Cette requête vient de <code>[^<]*</code>, le site attend <code>[^<]*</code>' \
  /tmp/r1.html | sed 's/<[^>]*>//g; s/^/  /'

echo
echo "=== 2. Origine imitée, mais pas de jeton ==="
code=$(curl -sS -b "$CJ" -o /tmp/r2.html -w '%{http_code}' \
  -H 'Origin: http://127.0.0.1:8080' \
  -d 'montant=500.00&vers=mallory' http://127.0.0.1:8080/virement)
echo "  réponse $code"
echo "  page    : $(grep -o '<h1>[^<]*</h1>' /tmp/r2.html | sed 's/<[^>]*>//g')"

echo
echo "=== Soldes : inchangés ==="
python3 - <<'PY'
import json
e = json.load(open("/var/lib/banque/etat.json"))
for nom in ("alice", "bob", "mallory"):
    print(f"  {nom:8s} {e['soldes'][nom]:8.2f} €")
PY

echo
echo "=== Journal ==="
python3 - <<'PY'
import re
lignes = [l for l in open("/var/log/banque/evenements.log", encoding="utf-8")
          if "POST /virement" in l]
for ligne in lignes[-3:]:
    m = re.match(r"(\S+)T(\S+) \S+ (POST /virement) (\d+) ?(.*)", ligne.strip())
    if not m:
        continue
    heure, code, reste = m.group(2), m.group(4), m.group(5)
    reste = re.sub(r"\s*origine=https?://\S+", "", reste)
    reste = re.sub(r"\s*\(reçu ''\)", "", reste)
    print(f"  {heure}  {code}  {reste}")
PY
