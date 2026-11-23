#!/bin/bash
# 08 — vue courte : le virement que personne n'a demandé.
set -uo pipefail
CJ=/tmp/cookies-flight.txt

echo "=== Journal de la banque ==="
python3 - <<'PY'
import re
for ligne in open("/var/log/banque/evenements.log", encoding="utf-8"):
    if "POST /virement 303" in ligne and "mallory" in ligne:
        m = re.match(r"(\S+)T(\S+) (\S+) (POST /virement \d+) (.*?) origine=(\S+) (.*)",
                     ligne.strip())
        if m:
            print(f"  {m.group(2)}  {m.group(4)}  {m.group(5)}")
            print(f"            origine={m.group(6)} · {m.group(7)}")
PY
echo
echo "=== Soldes après l'attaque ==="
python3 - <<'PY'
import json
e = json.load(open("/var/lib/banque/etat.json"))
for nom in ("alice", "bob", "mallory"):
    print(f"  {nom:8s} {e['soldes'][nom]:8.2f} €")
PY
echo
echo "=== Ce qu'alice voit sur son compte ==="
rm -f "$CJ"
curl -sS -c "$CJ" -o /dev/null \
  'http://127.0.0.1:8080/connexion?utilisateur=alice&motdepasse=lab'
curl -sS -b "$CJ" http://127.0.0.1:8080/compte \
  | grep -oE 'class="solde">[^<]*|<td>[0-9:]+</td><td>alice → [a-z]+</td><td>[0-9.]+ €</td>' \
  | sed -e 's/class="solde">/solde : /' -e 's/<td>//g' -e 's|</td>| \| |g' \
  | sed 's/ *| *$//' | sed 's/^/  /'
echo
echo "=== Requêtes acceptées sans jeton ni contrôle d'origine ==="
grep -c 'aucun contrôle CSRF' /var/log/banque/evenements.log \
  | sed 's/^/  virements : /'
