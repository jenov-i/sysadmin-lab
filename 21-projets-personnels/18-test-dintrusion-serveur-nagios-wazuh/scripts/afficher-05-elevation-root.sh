#!/usr/bin/env bash
# Capture 05 — élévation root et secrets Wazuh (exécution réelle, valeurs masquées).
# Prérequis : SSH_PASS dans l'environnement.
set -euo pipefail
TARGET="${TARGET:-192.168.99.12}"
SSH_PASS="${SSH_PASS:-${TEST_PASS:-}}"
: "${SSH_PASS:?définir SSH_PASS ou TEST_PASS}"
ASKPASS="$(mktemp /tmp/askpass-afficher-XXXXXX.sh)"
trap 'rm -f "${ASKPASS}"' EXIT
printf '#!/bin/sh\nprintf "%%s\\n" "%s"\n' "${SSH_PASS}" > "${ASKPASS}"
chmod 700 "${ASKPASS}"
export SSH_ASKPASS="${ASKPASS}" SSH_ASKPASS_REQUIRE=force
REMOTE="$(cat <<'EOT'
echo "$ sudo -S sh -c 'id; hostname'"
id
hostname
echo "$ ls -la /root | grep -E 'wazuh'"
ls -la /root | grep -E 'wazuh' | sed -E 's/  +/ /g'
echo "$ grep -E '^\s*(indexer_username|api_username):' /root/wazuh-passwords.txt"
grep -E '^\s*(indexer_username|api_username):' /root/wazuh-passwords.txt
EOT
)"
ENCODED="$(printf '%s' "${REMOTE}" | base64 -w0)"
printf '\033[H\033[2J'
echo "=== 21-18 · 05 — Élévation root (sudo) et secrets Wazuh ==="
printf '%s\n' "${SSH_PASS}" | setsid -w ssh -o StrictHostKeyChecking=no \
  -o UserKnownHostsFile=/dev/null -o PreferredAuthentications=password \
  -o PubkeyAuthentication=no -o ConnectTimeout=8 "test@${TARGET}" \
  "sudo -S -p '' bash -c \"\$(echo ${ENCODED} | base64 -d)\"" 2>/dev/null
