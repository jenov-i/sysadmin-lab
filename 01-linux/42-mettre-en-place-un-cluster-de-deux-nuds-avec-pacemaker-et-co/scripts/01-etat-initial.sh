#!/bin/bash
# 01 — État initial des deux nœuds avant installation du cluster.
set -uo pipefail
. /etc/os-release

echo "=== État initial du nœud ==="
echo "date      : $(date --iso-8601=seconds)"
echo "système   : $PRETTY_NAME — noyau $(uname -r)"
echo "hôte      : $(hostname) — $(hostname -I | xargs)"
echo "adresses  :"
ip -br -4 addr show | sed 's/^/  /'
echo "passerelle: $(ip route | awk '/default/ {print $3; exit}')"
echo
echo "-- paquets cluster avant travaux --"
for p in pacemaker corosync pcs resource-agents nginx; do
  if dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q 'install ok installed'; then
    printf '%-16s installé  %s\n' "$p" "$(dpkg-query -W -f='${Version}' "$p")"
  else
    printf '%-16s absent\n' "$p"
  fi
done
echo
echo "-- services avant travaux --"
for s in corosync pacemaker pcsd nginx; do
  printf '%-10s enabled=%-10s active=%s\n' "$s" \
    "$(systemctl is-enabled "$s" 2>&1)" "$(systemctl is-active "$s" 2>&1)"
done
echo
echo "-- réseau et résolution --"
getent hosts "$(hostname)" || echo "  $(hostname) absent de /etc/hosts"
getent hosts lab-linux-03 lab-linux-04 2>&1 | sed 's/^/  /' || true
echo "ufw : $(ufw status 2>/dev/null | head -1 || echo absent)"
echo "ports 5404/5405/2224/443 :"
ss -lntu 2>/dev/null | grep -E ':(5404|5405|2224|443)\b' || echo "  aucun"
echo
echo "-- ressources --"
free -m | awk 'NR==1 || /Mem|Swap/ {print "  " $0}'
df -h / /var 2>/dev/null | sed 's/^/  /'
echo
echo "-- synchronisation horaire --"
timedatectl show -p NTP -p Synchronized -p Timezone 2>/dev/null | sed 's/^/  /'
echo
echo "-- comptes et sudo --"
id
echo "test dans sudo : $(id -nG test 2>/dev/null)"
echo
echo "terminé : $(date --iso-8601=seconds)"
