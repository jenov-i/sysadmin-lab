#!/bin/bash
# 10 — après redémarrage : services, port fermé, puis authentification.
set -euo pipefail

echo "=== Après redémarrage ==="
printf '  démarré : %s\n' "$(uptime -s)"
printf '  maintenant : %s\n' "$(date -Is)"

echo
echo "=== Services ==="
for u in slapd freeradius hostapd dot1x-topologie dot1x-serveur; do
    printf '  %-15s %-8s %s\n' "$u" "$(systemctl is-enabled "$u" 2>/dev/null)" \
        "$(systemctl is-active "$u" 2>/dev/null)"
done

echo
echo "=== Topologie recréée au démarrage ==="
ip -brief link show br0 | sed 's/^/  /'
ip netns exec lan ip -brief addr show veth-s | sed 's/^/  lan : /'

echo
echo "=== Port fermé avant toute authentification ==="
nft list set bridge filtre autorises | grep -q 'elements' \
    && echo "  le jeu contient des entrées" || echo "  jeu vide"
ip netns exec client ping -c 2 -W 2 10.10.0.1 >/dev/null 2>&1 \
    && echo "  ping : joignable (inattendu)" || echo "  ping : injoignable"

echo
echo "=== Nouvelle authentification d'alice ==="
ip netns pids client 2>/dev/null | xargs -r kill 2>/dev/null || true
rm -f /run/wpa_supplicant/veth-c
rm -f /var/log/dot1x/wpa-alice.log
ip netns exec client wpa_supplicant -B -D wired -i veth-c \
    -c /etc/wpa_supplicant/alice.conf -f /var/log/dot1x/wpa-alice.log 2>/dev/null || true
for _ in $(seq 1 15); do
    grep -q 'EAP-SUCCESS' /var/log/dot1x/wpa-alice.log 2>/dev/null && break
    sleep 1
done
sleep 1
MAC=$(ip netns exec client cat /sys/class/net/veth-c/address)
if nft list set bridge filtre autorises | grep -qi "$MAC"; then
    echo "  port de $MAC : ouvert"
else
    echo "  port de $MAC : fermé"
fi
ip netns exec client curl -sS --max-time 3 -w '  HTTP %{http_code}\n' \
    http://10.10.0.1:8080/
