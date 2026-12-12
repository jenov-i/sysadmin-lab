#!/bin/bash
# 01-etat-initial.sh — constat avant toute modification, sur chaque VM.
set -u

echo "==== $(hostname) ===="
echo "date      : $(date -Is)"
. /etc/os-release
echo "système   : $PRETTY_NAME"
echo "noyau     : $(uname -r)"
echo "adresse   : $(hostname -I | xargs)"
echo "rsyslog   : $(rsyslogd -v 2>/dev/null | head -1)"
echo "service   : $(systemctl is-active rsyslog 2>/dev/null)"
echo "gnutls    : $(dpkg-query -W -f='${Status}' rsyslog-gnutls 2>/dev/null || echo absent)"
echo "--- écouteurs 514 / 6514 ---"
ss -tulpn 2>/dev/null | grep -E ':(514|6514)\b' || echo "aucun"
echo "--- journaux distants ---"
ls -ld /var/log/remote 2>/dev/null || echo "/var/log/remote absent"
echo "--- pare-feu ---"
ufw status 2>/dev/null | head -2
echo "--- AppArmor ---"
aa-status 2>/dev/null | grep -c 'profiles are in enforce mode'
