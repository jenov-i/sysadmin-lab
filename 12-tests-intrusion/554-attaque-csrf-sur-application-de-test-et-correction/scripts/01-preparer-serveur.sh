#!/bin/bash
# 01 — état initial et préparation : l'application de test est un script Python
# de la bibliothèque standard, aucun paquet supplémentaire n'est nécessaire.
set -uo pipefail
. /etc/os-release

echo "=== État initial ==="
echo "hôte    : $(hostname)"
echo "système : $PRETTY_NAME — noyau $(uname -r)"
python3 --version
dpkg-query -W -f='${Package} ${Version}\n' python3 2>/dev/null
echo
echo "--- réseau ---"
ip -brief address
echo
echo "--- ports 8080 et 8081 ---"
ss -tln | grep -E ':(8080|8081)\b' || echo "libres"
echo
echo "--- outils de test ---"
for c in curl openssl; do printf '%-8s %s\n' "$c" "$(command -v $c || echo absent)"; done

echo
echo "=== Répertoires ==="
install -d -m 755 /opt/banque /srv/attaquant
install -d -m 750 /var/lib/banque /var/log/banque
ls -ld /opt/banque /srv/attaquant /var/lib/banque /var/log/banque
