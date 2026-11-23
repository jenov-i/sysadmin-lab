#!/bin/bash
# 07 — vue courte : les deux formulaires sont identiques, aucun secret.
set -euo pipefail
CJ=/tmp/cookies-shot.txt

rm -f "$CJ"
curl -sS -c "$CJ" -o /dev/null \
  'http://127.0.0.1:8080/connexion?utilisateur=alice&motdepasse=lab'
page=$(curl -sS -b "$CJ" http://127.0.0.1:8080/compte)

echo "=== Page du compte d'alice (port 8080) ==="
echo "  solde  : $(echo "$page" | grep -o 'class="solde">[^<]*' | cut -d'>' -f2)"
echo "  action : $(echo "$page" | grep -o 'action="/virement"' | head -1)"
echo "  champs : $(echo "$page" | grep -o 'name="[a-z]*"' | cut -d'"' -f2 \
  | paste -sd ',' | sed 's/,/, /g')"
echo "  cachés : $(echo "$page" | grep -c 'type="hidden"')"

echo
echo "=== Page de l'attaquant (port 8081) ==="
att=$(curl -sS http://127.0.0.1:8081/)
echo "  action : $(echo "$att" | grep -o 'action="[^"]*"')"
echo "  champs : $(echo "$att" | grep -o 'name="[a-z]*" value="[^"]*"' \
  | sed 's/name="\([a-z]*\)" value="\([^"]*\)"/\1=\2/' | paste -sd ',' | sed 's/,/, /g')"
echo "  script : $(echo "$att" | grep -o 'document.getElementById("piege").submit();')"

echo
echo "  Côté banque : ni champ caché, ni jeton, ni contrôle d'origine."
echo "  La requête de l'attaquant est indiscernable d'un virement normal."
