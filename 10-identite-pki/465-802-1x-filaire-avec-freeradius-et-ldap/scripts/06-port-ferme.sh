#!/bin/bash
# 06 — avant authentification : le port est fermé.
set -uo pipefail

# Aucun supplicant ne doit tourner : le port est fermé avant l'authentification.
ip netns pids client 2>/dev/null | xargs -r kill 2>/dev/null || true
rm -f /run/wpa_supplicant/veth-c

echo "=== Client : adresse et état du lien ==="
ip netns exec client ip -brief addr show veth-c | sed 's/^/  /'

echo
echo "=== Ping vers le réseau protégé (10.10.0.1) ==="
if ip netns exec client ping -c 2 -W 2 10.10.0.1 2>&1 | tail -3 | sed 's/^/  /'; then :; fi

echo
echo "=== HTTP vers le serveur protégé ==="
if ip netns exec client curl -sS --max-time 3 http://10.10.0.1:8080/ 2>&1 | sed 's/^/  /'; then :; fi

echo
echo "=== Ensemble nftables des ports autorisés ==="
nft list set bridge filtre autorises | sed 's/^/  /'

echo
echo "=== La règle qui ferme le port ==="
nft list chain bridge filtre forward | grep -E 'iifname|type filter' | sed 's/^/  /'

echo
echo "=== Authentificateur et supplicant ==="
printf '  hostapd        : %s\n' "$(systemctl is-active hostapd)"
if ip netns pids client 2>/dev/null | grep -q .; then
    printf '  wpa_supplicant : %s\n' 'en cours'
else
    printf '  wpa_supplicant : %s\n' 'arrêté'
fi

echo
echo "=== Le RADIUS écoute ==="
ss -lun 2>/dev/null | grep -E ':(1812|18120)\b' | awk '{print "  UDP", $4}'
