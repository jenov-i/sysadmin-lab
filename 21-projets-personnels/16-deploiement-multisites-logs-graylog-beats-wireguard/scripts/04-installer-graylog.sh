#!/usr/bin/env bash
# VM graylog-srv : dépôt Graylog 6.1, paquet graylog-server et génération des secrets.
# Source : mémoire ESGAE 2025-2026, pages 35-36 (figures 8 à 10).
set -euo pipefail

wget -q https://packages.graylog2.org/repo/packages/graylog-6.1-repository_latest.deb \
  -O /tmp/graylog-6.1-repository_latest.deb
sudo dpkg -i /tmp/graylog-6.1-repository_latest.deb
sudo apt-get update
sudo apt-get install -y graylog-server

echo "Valeur à reporter dans password_secret (server.conf) :"
pwgen -N 1 -s 96

: "${GRAYLOG_ADMIN_PASS:?Definir GRAYLOG_ADMIN_PASS (mot de passe du compte admin) avant execution}"
echo "Valeur à reporter dans root_password_sha2 (server.conf) :"
printf '%s' "$GRAYLOG_ADMIN_PASS" | sha256sum | awk '{print $1}'
