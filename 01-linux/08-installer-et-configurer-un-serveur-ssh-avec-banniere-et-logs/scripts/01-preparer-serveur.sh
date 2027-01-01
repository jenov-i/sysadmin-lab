#!/bin/bash
# 01 — État initial de la VM, paquets SSH et installation de rsyslog.
set -uo pipefail
. /etc/os-release

echo "=== État initial ==="
echo "date    : $(date --iso-8601=seconds)"
echo "système : $PRETTY_NAME — noyau $(uname -r)"
echo "hôte    : $(hostname) — IP $(hostname -I | awk '{print $1}')"
echo
echo "-- paquets avant travaux --"
for p in openssh-server openssh-client rsyslog; do
  if dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q 'install ok installed'; then
    printf '%-16s installé  %s\n' "$p" "$(dpkg-query -W -f='${Version}' "$p")"
  else
    printf '%-16s absent\n' "$p"
  fi
done
echo
echo "-- service ssh avant configuration --"
echo "enabled=$(systemctl is-enabled ssh 2>&1) active=$(systemctl is-active ssh 2>&1)"
ss -tlnp 2>/dev/null | grep -E ':22[[:space:]]' || true
echo
echo "-- réglages sshd effectifs avant --"
sshd -T 2>/dev/null | grep -E '^(loglevel|syslogfacility|banner|printmotd|permitrootlogin|passwordauthentication|kbdinteractiveauthentication|pubkeyauthentication|maxauthtries|allowusers) ' | sed 's/^/  /'
echo
echo "-- journal dédié avant --"
ls -l /var/log/ssh/sshd.log 2>&1 || true
echo
echo "-- installation de rsyslog si nécessaire --"
if ! dpkg-query -W -f='${Status}' rsyslog 2>/dev/null | grep -q 'install ok installed'; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq
  apt-get install -y -qq rsyslog
fi
echo "rsyslog version : $(dpkg-query -W -f='${Version}' rsyslog)"
systemctl enable --now rsyslog >/dev/null 2>&1 || true
systemctl restart rsyslog
echo "rsyslog         : enabled=$(systemctl is-enabled rsyslog) active=$(systemctl is-active rsyslog)"
echo
echo "terminé : $(date --iso-8601=seconds)"
