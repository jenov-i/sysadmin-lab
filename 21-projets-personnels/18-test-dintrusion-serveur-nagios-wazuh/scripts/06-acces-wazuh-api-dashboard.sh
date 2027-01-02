#!/usr/bin/env bash
# 06 — Vérification des accès Wazuh API et Dashboard avec les secrets lus en root.
# Prérequis : WAZUH_API_USER/WAZUH_API_PASS et WAZUH_ADMIN_USER/WAZUH_ADMIN_PASS.
# Usage : source secrets.env && ./06-acces-wazuh-api-dashboard.sh
set -euo pipefail

TARGET="${TARGET:-192.168.99.12}"
: "${WAZUH_API_USER:?définir WAZUH_API_USER}"
: "${WAZUH_API_PASS:?définir WAZUH_API_PASS}"
: "${WAZUH_ADMIN_USER:?définir WAZUH_ADMIN_USER}"
: "${WAZUH_ADMIN_PASS:?définir WAZUH_ADMIN_PASS}"

TMPDIR="$(mktemp -d /tmp/wazuh-verif-XXXXXX)"
trap 'rm -rf "${TMPDIR}"' EXIT

echo "# $(date -Is) — vérification des accès Wazuh après lecture des secrets root"
echo "## API Wazuh — POST /security/user/authenticate (compte ${WAZUH_API_USER})"
CODE="$(curl -sSk -m 10 -u "${WAZUH_API_USER}:${WAZUH_API_PASS}" \
  -o "${TMPDIR}/auth.json" -w '%{http_code}' -X POST \
  "https://${TARGET}:55000/security/user/authenticate")"
TOKEN="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("data",{}).get("token",""))' "${TMPDIR}/auth.json")"
echo "HTTP ${CODE} — jeton JWT reçu (${#TOKEN} caractères, non publié)"
echo
echo "## API Wazuh — GET /manager/info"
curl -sSk -m 10 -H "Authorization: Bearer ${TOKEN}" \
  "https://${TARGET}:55000/manager/info" | python3 -m json.tool | head -25

echo
echo "## Dashboard Wazuh — POST /auth/login (compte ${WAZUH_ADMIN_USER})"
CODE="$(curl -sSk -m 10 -o "${TMPDIR}/login.json" -D "${TMPDIR}/headers.txt" \
  -c "${TMPDIR}/cookies.txt" -w '%{http_code}' -X POST \
  "https://${TARGET}:8443/auth/login" -H 'Content-Type: application/json' \
  -H 'osd-xsrf: true' \
  --data-binary "{\"username\":\"${WAZUH_ADMIN_USER}\",\"password\":\"${WAZUH_ADMIN_PASS}\"}")"
echo "HTTP ${CODE}"
echo "Cookie de session émis : $(grep -ci '^set-cookie: security_authentication=' "${TMPDIR}/headers.txt") (valeur non publiée)"
cat "${TMPDIR}/login.json"; echo
