#!/bin/bash
# 03-deployer-site-web.sh — publie le petit site de démonstration du site.
#
# A executer en root sur chaque nœud :
#   sudo bash 03-deployer-site-web.sh <adresse-hote-site> <nom-du-site>
# Exemple :
#   sudo bash 03-deployer-site-web.sh 10.10.1.10 lab-linux-01
#
# Le site écoute dans le namespace « hote » sur 10.10.X.10:8080 et n'est
# joignable que depuis les autres sites, à travers WireGuard.

set -euo pipefail

HOST_IP="${1:?adresse hote du site requise}"
SITE_NAME="${2:?nom du site requis}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

install -m 0755 "$SCRIPT_DIR/site-web.sh" /usr/local/sbin/site-web.sh
install -m 0644 "$SCRIPT_DIR/../configs/site-web.service" /etc/systemd/system/site-web.service

install -d /srv/site
printf '<h1>Site %s</h1><p>Hote %s du reseau local, joignable via WireGuard.</p>\n' \
    "$SITE_NAME" "$HOST_IP" > /srv/site/index.html

printf 'SITE_HOST_IP=%s\nSITE_NAME=%s\n' "$HOST_IP" "$SITE_NAME" > /etc/site-web.env
chmod 644 /etc/site-web.env

systemctl daemon-reload
systemctl enable --now site-web.service
systemctl --no-pager --lines=0 status site-web.service || true
