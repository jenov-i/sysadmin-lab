#!/bin/bash
# Vue 2 — avant authentification : le port est fermé.
set -uo pipefail
printf '\033[?25l'   # curseur masqué pour la capture
echo
echo

MAC=$(ip netns exec client cat /sys/class/net/veth-c/address)
printf 'MAC du client : %s\n' "$MAC"
echo
echo '--- ping vers 10.10.0.1 ---'
ip netns exec client ping -c 2 -W 1 10.10.0.1 2>&1 | tail -2 | sed 's/^/  /'
echo
echo '--- HTTP vers 10.10.0.1:8080 ---'
ip netns exec client curl -sS --max-time 2 http://10.10.0.1:8080/ 2>&1 \
    | sed 's/ after [0-9]* ms//' | cut -c1-86 | sed 's/^/  /'
echo
echo '--- supplicant 802.1X ---'
if ip netns pids client 2>/dev/null | grep -q .; then
    echo '  en cours'
else
    echo '  arrêté'
fi
echo
echo '--- ensemble des ports autorisés ---'
nft list set bridge filtre autorises | sed 's/^/  /'
