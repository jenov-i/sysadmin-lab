#!/bin/bash
# Vue 6 — après redémarrage : services actifs, port fermé, puis alice.
set -uo pipefail
printf '\033[?25l'   # curseur masqué pour la capture
echo
echo

echo '--- après redémarrage ---'
printf '  démarré %s\n' "$(uptime -s)"
printf "  à l'instant %s\n" "$(date '+%Y-%m-%d %H:%M:%S')"
echo
echo '--- services ---'
for u in slapd freeradius hostapd dot1x-topologie dot1x-serveur; do
    printf '  %-15s %-8s %s\n' "$u" "$(systemctl is-enabled "$u" 2>/dev/null)" \
        "$(systemctl is-active "$u" 2>/dev/null)"
done
echo
echo '--- avant toute authentification ---'
if nft list set bridge filtre autorises | grep -q 'elements'; then
    echo '  ensemble nftables : non vide (inattendu)'
else
    echo '  ensemble nftables : vide'
fi
ip netns exec client ping -c 1 -W 1 10.10.0.1 >/dev/null 2>&1 \
    && echo '  ping : joignable (inattendu)' || echo '  ping : injoignable'
echo
echo "--- authentification d'alice ---"
ip netns pids client 2>/dev/null | xargs -r kill 2>/dev/null || true
rm -f /run/wpa_supplicant/veth-c
rm -f /var/log/dot1x/wpa-alice.log
ip netns exec client wpa_supplicant -B -D wired -i veth-c \
    -c /etc/wpa_supplicant/alice.conf -f /var/log/dot1x/wpa-alice.log 2>/dev/null || true
for _ in $(seq 1 20); do
    grep -q 'EAP-SUCCESS' /var/log/dot1x/wpa-alice.log 2>/dev/null && break
    sleep 1
done
sleep 1
grep -o 'EAP-SUCCESS.*' /var/log/dot1x/wpa-alice.log 2>/dev/null | tail -1 | sed 's/^/  /'
MAC=$(ip netns exec client cat /sys/class/net/veth-c/address)
if nft list set bridge filtre autorises | grep -qi "$MAC"; then
    echo "  port de $MAC : ouvert"
else
    echo "  port de $MAC : fermé (inattendu)"
fi
ip netns exec client curl -sS --max-time 3 -w '  HTTP %{http_code}\n' \
    http://10.10.0.1:8080/
