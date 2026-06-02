#!/bin/bash
# 05 — on rejoue la même attaque sur la version corrigée, puis un virement
# légitime avec le jeton. Trois requêtes, trois réponses à comparer.
set -euo pipefail

CJ=/tmp/cookies-retest.txt
rm -f "$CJ"
curl -sS -c "$CJ" -o /dev/null \
  'http://127.0.0.1:8080/connexion?utilisateur=alice&motdepasse=lab'

soldes() {
  python3 - <<'PY'
import json
e = json.load(open("/var/lib/banque/etat.json"))
print("  soldes :", ", ".join(f"{n} {s:.2f} €" for n, s in e["soldes"].items()))
PY
}

echo "=== Attaque identique : page de l'attaquant, port 8081 ==="
soldes
code=$(curl -sS -b "$CJ" -o /tmp/reponse-attaque.html -w '%{http_code}' \
  -H 'Origin: http://127.0.0.1:8081' \
  -H 'Referer: http://127.0.0.1:8081/' \
  -d 'montant=500.00&vers=mallory' \
  http://127.0.0.1:8080/virement)
echo "  réponse : $code"
grep -o '<h1>[^<]*</h1>' /tmp/reponse-attaque.html | sed 's/^/  /'
soldes

echo
echo "=== Attaquant qui imite l'origine de la banque, sans jeton ==="
code=$(curl -sS -b "$CJ" -o /tmp/reponse-sans-jeton.html -w '%{http_code}' \
  -H 'Origin: http://127.0.0.1:8080' \
  -d 'montant=500.00&vers=mallory' \
  http://127.0.0.1:8080/virement)
echo "  réponse : $code"
grep -o '<h1>[^<]*</h1>' /tmp/reponse-sans-jeton.html | sed 's/^/  /'
soldes

echo
echo "=== Virement légitime : formulaire du compte, jeton inclus ==="
jeton=$(curl -sS -b "$CJ" http://127.0.0.1:8080/compte \
  | sed -n 's/.*name="csrf" value="\([^"]*\)".*/\1/p')
echo "  jeton : ${jeton:0:12}… (${#jeton} caractères)"
code=$(curl -sS -b "$CJ" -o /dev/null -w '%{http_code}' \
  -H 'Origin: http://127.0.0.1:8080' \
  --data-urlencode "montant=10.00" --data-urlencode "vers=bob" \
  --data-urlencode "csrf=$jeton" \
  http://127.0.0.1:8080/virement)
echo "  réponse : $code (303 = accepté)"
soldes

echo
echo "=== Journal du serveur ==="
grep 'POST /virement' /var/log/banque/evenements.log | tail -4 | sed 's/^/  /'
