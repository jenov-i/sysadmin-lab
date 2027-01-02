#!/usr/bin/env bash
# Capture 06 — accès API Wazuh et Dashboard avec les secrets lus en root (exécution réelle).
# Prérequis : WAZUH_API_USER/WAZUH_API_PASS et WAZUH_ADMIN_USER/WAZUH_ADMIN_PASS.
set -euo pipefail
TARGET="${TARGET:-192.168.99.12}"
: "${WAZUH_API_USER:?}" "${WAZUH_API_PASS:?}" "${WAZUH_ADMIN_USER:?}" "${WAZUH_ADMIN_PASS:?}"
TMP="$(mktemp -d /tmp/wazuh-afficher-XXXXXX)"
trap 'rm -rf "${TMP}"' EXIT
printf '\033[H\033[2J'
echo "=== 21-18 · 06 — Contrôle de la pile Wazuh après lecture des secrets ==="
echo "\$ curl -u wazuh:'<secret>' -X POST https://${TARGET}:55000/security/user/authenticate"
CODE="$(curl -sSk -m 10 -u "${WAZUH_API_USER}:${WAZUH_API_PASS}" -o "${TMP}/auth.json" \
  -w '%{http_code}' -X POST "https://${TARGET}:55000/security/user/authenticate")"
TOKEN="$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1])).get("data",{}).get("token",""))' "${TMP}/auth.json")"
echo "HTTP ${CODE} — jeton JWT recu (${#TOKEN} caracteres, valeur non publiee)"
curl -sSk -m 10 -H "Authorization: Bearer ${TOKEN}" "https://${TARGET}:55000/manager/info" \
  | python3 -c 'import json,sys; a=json.load(sys.stdin)["data"]["affected_items"][0]; print("GET /manager/info ->", a["version"], a["type"], a["path"])'
echo
echo "\$ curl -X POST https://${TARGET}:8443/auth/login  (compte admin)"
CODE="$(curl -sSk -m 10 -o "${TMP}/login.json" -D "${TMP}/headers.txt" \
  -w '%{http_code}' -X POST "https://${TARGET}:8443/auth/login" \
  -H 'Content-Type: application/json' -H 'osd-xsrf: true' \
  --data-binary "{\"username\":\"${WAZUH_ADMIN_USER}\",\"password\":\"${WAZUH_ADMIN_PASS}\"}")"
echo "HTTP ${CODE} — cookie security_authentication emis (valeur masquee)"
python3 - "${TMP}/login.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
print("username:", d.get("username"))
print("roles:", ", ".join(d.get("roles", [])))
print("backendroles:", ", ".join(d.get("backendroles", [])))
print("tenants:", ", ".join(k for k, v in d.get("tenants", {}).items() if v))
PY
