#!/usr/bin/env bash
# VM graylog-srv : écriture de server.conf avec des valeurs issues de l'environnement,
# puis activation du service Graylog. Laboratoire : sauvegarde l'original dans
# server.conf.orig avant de réécrire le fichier minimal.
# Source : mémoire ESGAE 2025-2026, pages 36-38 (figures 8 et 9).
set -euo pipefail

: "${GRAYLOG_PASSWORD_SECRET:?Definir GRAYLOG_PASSWORD_SECRET (sortie de pwgen -N 1 -s 96)}"
: "${GRAYLOG_ROOT_PASSWORD_HASH:?Definir GRAYLOG_ROOT_PASSWORD_HASH (SHA-256 du mot de passe admin)}"

CONF=/etc/graylog/server/server.conf
sudo cp -n "$CONF" "$CONF.orig" 2>/dev/null || true

sudo tee "$CONF" >/dev/null <<CONF_EOF
password_secret = ${GRAYLOG_PASSWORD_SECRET}
root_password_sha2 = ${GRAYLOG_ROOT_PASSWORD_HASH}
root_username = admin
http_bind_address = 0.0.0.0:9000
http_publish_uri = http://192.168.20.10:9000/
CONF_EOF

sudo chown graylog:graylog "$CONF"
sudo chmod 640 "$CONF"

sudo systemctl daemon-reexec
sudo systemctl enable --now graylog-server
sudo systemctl status --no-pager graylog-server
