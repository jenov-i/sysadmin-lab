#!/bin/bash
# 09 — vue courte : les deux contrôles ajoutés et le champ dans le formulaire.
set -euo pipefail
CJ=/tmp/cookies-fix.txt

echo "=== Contrôles dans /opt/banque/application.py ==="
grep -nE 'if origine and origine != attendu|hmac.compare_digest\(jeton|name="csrf"' \
  /opt/banque/application.py | sed 's/^/  /' | cut -c1-91
echo
echo "=== Formulaire affiché à alice, après correction ==="
curl -sS -c "$CJ" -o /dev/null \
  'http://127.0.0.1:8080/connexion?utilisateur=alice&motdepasse=lab'
curl -sS -b "$CJ" http://127.0.0.1:8080/compte \
  | grep -oE '<input type="hidden" name="csrf" value="[^"]*"' \
  | sed 's/^/  /' | cut -c1-91
echo
echo "=== Le jeton change à chaque session ==="
for i in 1 2; do
  rm -f /tmp/cj-$i.txt
  curl -sS -c /tmp/cj-$i.txt -o /dev/null \
    'http://127.0.0.1:8080/connexion?utilisateur=alice&motdepasse=lab'
  j=$(curl -sS -b /tmp/cj-$i.txt http://127.0.0.1:8080/compte \
      | sed -n 's/.*name="csrf" value="\([^"]*\)".*/\1/p')
  echo "  session $i : ${j:0:12}…"
done
