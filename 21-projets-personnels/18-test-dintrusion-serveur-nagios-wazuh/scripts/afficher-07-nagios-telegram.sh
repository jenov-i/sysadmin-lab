#!/usr/bin/env bash
# Capture 07 — configuration Nagios, Telegram et durcissement SSH/sudo (exécution réelle).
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
echo "$ stat -c '%A %U:%G %n' /usr/local/nagios/etc/telegram.conf /usr/local/nagios/etc/htpasswd.users"
stat -c '%A %U:%G %n' /usr/local/nagios/etc/telegram.conf /usr/local/nagios/etc/htpasswd.users
echo "$ sed -E 's/(BOT_TOKEN|CHAT_ID)=.*/\1=***/' /usr/local/nagios/etc/telegram.conf"
sed -E 's/(BOT_TOKEN|CHAT_ID)=.*/\1=***/' /usr/local/nagios/etc/telegram.conf
echo "$ cut -d: -f1 /usr/local/nagios/etc/htpasswd.users"
cut -d: -f1 /usr/local/nagios/etc/htpasswd.users
echo "$ grep -E '^use_authentication|^authorized_for_system_commands' /usr/local/nagios/etc/cgi.cfg"
grep -E '^use_authentication|^authorized_for_system_commands' /usr/local/nagios/etc/cgi.cfg
echo "$ grep -E '^%sudo' /etc/sudoers; getent group sudo"
grep -E '^%sudo' /etc/sudoers; getent group sudo
echo "$ sshd -T | grep -E '^(passwordauthentication|permitrootlogin)'"
sshd -T | grep -E '^(passwordauthentication|permitrootlogin)'
EOT
)"
ENCODED="$(printf '%s' "${REMOTE}" | base64 -w0)"
printf '\033[H\033[2J'
echo "=== 21-18 · 07 — Configuration Nagios, Telegram et droits ==="
printf '%s\n' "${SSH_PASS}" | setsid -w ssh -o StrictHostKeyChecking=no \
  -o UserKnownHostsFile=/dev/null -o PreferredAuthentications=password \
  -o PubkeyAuthentication=no -o ConnectTimeout=8 "test@${TARGET}" \
  "sudo -S -p '' bash -c \"\$(echo ${ENCODED} | base64 -d)\"" 2>/dev/null
