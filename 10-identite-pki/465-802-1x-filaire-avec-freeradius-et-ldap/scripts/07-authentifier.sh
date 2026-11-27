#!/bin/bash
# 07 — authentification d'alice : EAP-TTLS, LDAP, puis ouverture du port.
set -uo pipefail
LOG=/var/log/dot1x/wpa-alice.log

ip netns pids client 2>/dev/null | xargs -r kill 2>/dev/null || true
rm -f /run/wpa_supplicant/veth-c
sleep 1
rm -f "$LOG"
nft flush set bridge filtre autorises

echo "=== Lancement du supplicant (identité alice) ==="
ip netns exec client wpa_supplicant -B -D wired -i veth-c \
    -c /etc/wpa_supplicant/alice.conf -f "$LOG" 2>/dev/null || true

for _ in $(seq 1 15); do
    grep -q 'EAP-SUCCESS' "$LOG" 2>/dev/null && break
    sleep 1
done
sleep 1

echo
echo "=== Échange EAP (extrait du journal du supplicant) ==="
grep -E 'EAP-TTLS|EAP-SUCCESS|EAP-FAILURE|authentication' "$LOG" 2>/dev/null \
    | tail -5 | cut -c1-88 | sed 's/^/  /'

echo
echo "=== Ce que hostapd a vu ==="
journalctl -u hostapd --since '-30 seconds' --no-pager -o cat 2>/dev/null \
    | grep -iE 'EAP|RADIUS|authenticated' | tail -4 | cut -c1-88 | sed 's/^/  /'

echo
echo "=== Ce que FreeRADIUS a répondu ==="
grep -iE 'Login OK|Login incorrect|User not found' /var/log/freeradius/radius.log 2>/dev/null \
    | tail -3 | cut -c1-88 | sed 's/^/  /'

MAC=$(ip netns exec client cat /sys/class/net/veth-c/address)
echo
echo "=== Port de la MAC $MAC ==="
if nft list set bridge filtre autorises | grep -qi "$MAC"; then
    echo "  autorisé (présent dans l'ensemble nftables)"
else
    echo "  toujours fermé"
fi
tail -1 /var/log/dot1x/ports-ouverts.log 2>/dev/null | sed 's/^/  /'

echo
echo "=== Ping vers le réseau protégé ==="
ip netns exec client ping -c 3 -W 2 10.10.0.1 2>&1 | tail -3 | sed 's/^/  /'

echo
echo "=== HTTP vers le serveur protégé ==="
ip netns exec client curl -sS --max-time 3 -w '  HTTP %{http_code}\n' \
    http://10.10.0.1:8080/
