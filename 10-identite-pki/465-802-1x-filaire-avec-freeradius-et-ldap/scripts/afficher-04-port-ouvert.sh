#!/bin/bash
# Vue 4 — après authentification : le port est ouvert et le service répond.
set -uo pipefail
printf '\033[?25l'   # curseur masqué pour la capture
echo
echo

MAC=$(ip netns exec client cat /sys/class/net/veth-c/address)
echo "--- port autorisé pour $MAC ---"
nft list set bridge filtre autorises | grep 'elements' | sed 's/^/  /'
echo
echo '--- journal des ouvertures ---'
tail -2 /var/log/dot1x/ports-ouverts.log 2>/dev/null | sed 's/^/  /'
echo
echo '--- ping vers le réseau protégé ---'
ip netns exec client ping -c 3 -W 1 10.10.0.1 2>&1 | tail -2 | sed 's/^/  /'
echo
echo '--- HTTP vers le serveur protégé ---'
ip netns exec client curl -sS --max-time 3 -w '  HTTP %{http_code}\n' \
    http://10.10.0.1:8080/
