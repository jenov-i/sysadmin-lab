#!/bin/bash
# 01-installer-tableau-bord.sh — deploie le tableau de bord sur srv-38.
#
# A executer en root sur la VM :
#   sudo bash 01-installer-tableau-bord.sh
#
# Resultat : service systemd `tableau-bord` ecoutant sur http://srv-38:8080

set -euo pipefail

CIBLE=/opt/tableau-bord
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "== Installation des fichiers =="
install -d -o www-data -g www-data "$CIBLE"
install -m 0755 "$SRC/tableau-bord.sh" "$CIBLE/tableau-bord.sh"
install -m 0755 "$SRC/serveur-web.py" "$CIBLE/serveur-web.py"

echo "== Installation du service systemd =="
install -m 0644 "$SRC/../configs/tableau-bord.service" /etc/systemd/system/tableau-bord.service
systemctl daemon-reload
systemctl enable --now tableau-bord.service

echo "== Verification =="
sleep 1
systemctl --no-pager --lines=0 status tableau-bord.service || true
echo
echo "Test local :"
curl -fsS http://127.0.0.1:8080/ | head -n 5
echo
echo "Tableau de bord disponible sur http://$(hostname):8080"
