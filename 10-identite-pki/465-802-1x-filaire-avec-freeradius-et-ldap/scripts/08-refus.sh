#!/bin/bash
# 08 — mot de passe faux et compte inconnu : refus, port toujours fermé.
set -uo pipefail

essai() {
    local titre=$1 config=$2 attendu=$3
    local log=/var/log/dot1x/wpa-refus.log
    echo "=== $titre ==="
    ip netns pids client 2>/dev/null | xargs -r kill 2>/dev/null || true
rm -f /run/wpa_supplicant/veth-c
    # Le pilote « wired » de hostapd garde l'état du port pour cette MAC :
    # on repart d'un authentificateur neuf entre deux tentatives, comme si
    # on rebranchait le câble.
    systemctl restart hostapd
    sleep 2
    rm -f "$log"
    ip netns exec client wpa_supplicant -B -D wired -i veth-c \
        -c "$config" -f "$log" 2>/dev/null || true
    for _ in $(seq 1 20); do
        grep -qE 'EAP-FAILURE|EAP-SUCCESS' "$log" 2>/dev/null && break
        sleep 1
    done
    grep -E 'EAP-FAILURE|EAP-SUCCESS|authentication failed|pre-shared' "$log" 2>/dev/null \
        | tail -2 | cut -c1-88 | sed 's/^/  /'
    echo "  attendu : $attendu"
    MAC=$(ip netns exec client cat /sys/class/net/veth-c/address)
    if nft list set bridge filtre autorises | grep -qi "$MAC"; then
        echo "  port : ouvert (inattendu)"
    else
        echo "  port : fermé"
    fi
    echo
}

ip netns pids client 2>/dev/null | xargs -r kill 2>/dev/null || true
nft flush set bridge filtre autorises
sleep 1

essai "1. Mauvais mot de passe (identité alice)" \
      /etc/wpa_supplicant/mauvais.conf "EAP-FAILURE"

essai "2. Compte absent de l'annuaire (identité mallory)" \
      /etc/wpa_supplicant/inconnu.conf "EAP-FAILURE"

echo "=== Ping depuis le client, après les deux refus ==="
ip netns exec client ping -c 2 -W 2 10.10.0.1 2>&1 | tail -2 | sed 's/^/  /'

echo
echo "=== Dernières réponses de FreeRADIUS ==="
grep -iE 'Login OK|Login incorrect|User not found' /var/log/freeradius/radius.log 2>/dev/null \
    | tail -4 | cut -c1-88 | sed 's/^/  /'
