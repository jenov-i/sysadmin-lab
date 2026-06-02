#!/bin/bash
# 02 — déploiement de la version vulnérable et vérification du fonctionnement
# normal avant l'attaque.
set -euo pipefail

SRC=/root/projet
CJ=/tmp/cookies-alice.txt
rm -f "$CJ"

echo "=== Déploiement ==="
install -m 755 "$SRC/configs/banque/application.py" /opt/banque/application.py
install -m 644 "$SRC/configs/attaquant/index.html" /srv/attaquant/index.html
install -m 644 "$SRC/configs/banque.service" /etc/systemd/system/banque.service
install -m 644 "$SRC/configs/attaquant.service" /etc/systemd/system/attaquant.service
systemctl daemon-reload
systemctl enable banque attaquant >/dev/null
systemctl restart banque attaquant
sleep 1
systemctl --no-pager --lines=0 status banque attaquant | grep -E "●|Active:"
echo
ss -tlnp | grep -E ':(8080|8081)\b'

echo
echo "=== État de départ des comptes ==="
# Le premier appel HTTP crée /var/lib/banque/etat.json (état initial : alice 1000 €).
curl -sS -o /dev/null http://127.0.0.1:8080/connexion
python3 - <<'PY'
import json
e = json.load(open("/var/lib/banque/etat.json"))
for nom, solde in e["soldes"].items():
    print(f"  {nom:8s} {solde:8.2f} €")
print(f"  virements enregistrés : {len(e['virements'])}")
PY

echo
echo "=== Pages servies ==="
echo "-- / sans session --"
curl -sS -o /dev/null -w 'code %{http_code} → %{redirect_url}\n' http://127.0.0.1:8080/
echo "-- /connexion --"
curl -sS http://127.0.0.1:8080/connexion | grep -o '<h1>[^<]*</h1>\|name="[a-z]*"' | sort -u
echo "-- page de l'attaquant --"
curl -sS -o /dev/null -w 'code %{http_code} · %{size_download} octets\n' http://127.0.0.1:8081/
curl -sS http://127.0.0.1:8081/ | grep -o 'action="[^"]*"\|name="[a-z]*" value="[^"]*"'

echo
echo "=== Connexion d'alice, comme le ferait un navigateur ==="
curl -sS -c "$CJ" -o /dev/null -w 'connexion : code %{http_code} → %{redirect_url}\n' \
  'http://127.0.0.1:8080/connexion?utilisateur=alice&motdepasse=lab'
echo "-- cookie reçu --"
awk '$6 == "sid" {
       h = ($0 ~ /^#HttpOnly_/) ? "oui" : "non"
       d = $1; sub(/^#HttpOnly_/, "", d)
       printf "  sid=%s… (hôte %s, httponly=%s, SameSite=absent)\n",
              substr($7, 1, 8), d, h
     }' "$CJ"
echo "-- page du compte --"
curl -sS -b "$CJ" http://127.0.0.1:8080/compte \
  | grep -o 'Compte de [a-z]*\|class="solde">[^<]*\|name="csrf"' | sed 's/^/  /'
echo
echo "-- virement légitime de 10 € vers bob (formulaire normal) --"
curl -sS -b "$CJ" -o /dev/null -w 'code %{http_code} → %{redirect_url}\n' \
  -d 'montant=10.00&vers=bob' http://127.0.0.1:8080/virement
python3 - <<'PY'
import json
e = json.load(open("/var/lib/banque/etat.json"))
print("  soldes :", ", ".join(f"{n} {s:.2f} €" for n, s in e["soldes"].items()))
PY
