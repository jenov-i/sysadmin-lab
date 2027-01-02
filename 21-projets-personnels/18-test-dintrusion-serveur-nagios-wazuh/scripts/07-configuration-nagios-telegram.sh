#!/usr/bin/env bash
# 07 — Lecture de la configuration Nagios (Telegram, Basic Auth, CGIs, hôtes).
# Prérequis : SSH_PASS défini dans l'environnement (compte test, sudo total).
# Usage : SSH_PASS=... ./07-configuration-nagios-telegram.sh
set -euo pipefail

TARGET="${TARGET:-192.168.99.12}"
: "${SSH_PASS:?définir SSH_PASS}"

ASKPASS="$(mktemp /tmp/askpass-nagios-XXXXXX.sh)"
trap 'rm -f "${ASKPASS}"' EXIT
printf '#!/bin/sh\nprintf "%%s\\n" "%s"\n' "${SSH_PASS}" > "${ASKPASS}"
chmod 700 "${ASKPASS}"
export SSH_ASKPASS="${ASKPASS}" SSH_ASKPASS_REQUIRE=force

REMOTE="$(cat <<'EOT'
echo "$ stat -c '%A %U:%G %n' /usr/local/nagios/etc/telegram.conf /usr/local/nagios/etc/htpasswd.users"
stat -c '%A %U:%G %n' /usr/local/nagios/etc/telegram.conf /usr/local/nagios/etc/htpasswd.users
echo "$ sed -E 's/(BOT_TOKEN|CHAT_ID)=.*/\1="***"/' /usr/local/nagios/etc/telegram.conf"
sed -E 's/(BOT_TOKEN|CHAT_ID)=.*/\1="***"/' /usr/local/nagios/etc/telegram.conf
echo "$ cut -d: -f1 /usr/local/nagios/etc/htpasswd.users"
cut -d: -f1 /usr/local/nagios/etc/htpasswd.users
echo "$ grep -nE 'AuthName|AuthType|AuthUserFile|Require valid-user' /etc/apache2/sites-enabled/nagios.conf | head -8"
grep -nE 'AuthName|AuthType|AuthUserFile|Require valid-user' /etc/apache2/sites-enabled/nagios.conf | head -8
echo "$ grep -E '^authorized_for_|^use_authentication' /usr/local/nagios/etc/cgi.cfg"
grep -E '^authorized_for_|^use_authentication' /usr/local/nagios/etc/cgi.cfg
echo "$ grep -nE 'notify_telegram|command_name' /usr/local/nagios/etc/servers/commands-m1.cfg | head -8"
grep -nE 'notify_telegram|command_name' /usr/local/nagios/etc/servers/commands-m1.cfg | head -8
echo "$ grep -A7 'parc lab' /etc/hosts"
grep -A7 'parc lab' /etc/hosts
echo "$ grep -E '^\s*%sudo' /etc/sudoers; getent group sudo"
grep -E '^\s*%sudo' /etc/sudoers; getent group sudo
echo "$ sshd -T | grep -E '^(permitrootlogin|passwordauthentication|pubkeyauthentication|kbdinteractiveauthentication)'"
sshd -T | grep -E '^(permitrootlogin|passwordauthentication|pubkeyauthentication|kbdinteractiveauthentication)'
EOT
)"
ENCODED="$(printf '%s' "${REMOTE}" | base64 -w0)"

echo "# $(date -Is) — configuration Nagios exposée"
echo "\$ ssh test@${TARGET}  # puis sudo -S bash -c '<script>'"
printf '%s\n' "${SSH_PASS}" | setsid -w ssh -o StrictHostKeyChecking=no \
  -o UserKnownHostsFile=/dev/null -o PreferredAuthentications=password \
  -o PubkeyAuthentication=no -o ConnectTimeout=8 "test@${TARGET}" \
  "sudo -S -p '' bash -c \"\$(echo ${ENCODED} | base64 -d)\"" 2>&1
