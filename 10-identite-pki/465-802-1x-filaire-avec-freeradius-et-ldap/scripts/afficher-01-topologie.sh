#!/bin/bash
# Vue 1 — la topologie simulée et le filtre qui ferme le port.
set -uo pipefail
printf '\033[?25l'   # curseur masqué pour la capture
echo
echo

. /etc/os-release
printf 'hôte    %s · %s\n' "$(hostname)" "$PRETTY_NAME"
printf 'paquets freeradius %s · hostapd %s\n' \
    "$(dpkg-query -W -f='${Version}' freeradius)" \
    "$(dpkg-query -W -f='${Version}' hostapd)"
echo
echo '--- services ---'
for u in slapd freeradius hostapd dot1x-topologie dot1x-serveur; do
    printf '  %-15s %s\n' "$u" "$(systemctl is-active "$u")"
done
echo
echo '--- commutateur simulé : pont br0, deux namespaces ---'
ip -brief link show br0 | sed 's/^/  /'
ip netns exec client ip -brief addr show veth-c | sed 's/^/  client /'
ip netns exec lan    ip -brief addr show veth-s | sed 's/^/  lan    /'
echo
echo '--- port fermé par défaut (nftables, pont) ---'
nft list chain bridge filtre forward | grep -E 'hook|iifname' | sed 's/^/  /'
echo
echo '--- ensemble des ports autorisés ---'
nft list set bridge filtre autorises | sed 's/^/  /'
