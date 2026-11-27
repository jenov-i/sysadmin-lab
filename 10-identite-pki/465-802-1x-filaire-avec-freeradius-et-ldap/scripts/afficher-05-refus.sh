#!/bin/bash
# Vue 5 — deux refus : mauvais mot de passe, puis compte inconnu.
set -uo pipefail
printf '\033[?25l'   # curseur masqué pour la capture

echo
echo

essai() {
    local titre=$1 config=$2
    ip netns pids client 2>/dev/null | xargs -r kill 2>/dev/null || true
    rm -f /run/wpa_supplicant/veth-c
    # Le pilote « wired » de hostapd garde l'état du port pour cette MAC :
    # on repart d'un authentificateur neuf entre deux tentatives.
    systemctl restart hostapd
    sleep 2
    nft flush set bridge filtre autorises
    rm -f /var/log/dot1x/wpa-refus.log
    ip netns exec client wpa_supplicant -B -D wired -i veth-c \
        -c "$config" -f /var/log/dot1x/wpa-refus.log 2>/dev/null || true
    for _ in $(seq 1 20); do
        grep -qE 'EAP-FAILURE|EAP-SUCCESS' /var/log/dot1x/wpa-refus.log 2>/dev/null && break
        sleep 1
    done

    echo "--- $titre ---"
    resultat=$(grep -o 'EAP-FAILURE\|EAP-SUCCESS' /var/log/dot1x/wpa-refus.log 2>/dev/null | tail -1)
    if nft list set bridge filtre autorises | grep -q 'elements'; then
        port='ouvert (inattendu)'
    else
        port='fermé'
    fi
    echo "  ${resultat:-pas de réponse} · port : $port"
    grep 'Login incorrect' /var/log/freeradius/radius.log 2>/dev/null \
        | grep -v 'eap:' | tail -1 | sed 's/.*Auth: //' | cut -c1-76 \
        | sed 's/^/  RADIUS /'
    echo
}

essai '1. mauvais mot de passe (alice)' /etc/wpa_supplicant/mauvais.conf
essai '2. compte inconnu (mallory)'      /etc/wpa_supplicant/inconnu.conf

echo '--- après les deux refus ---'
if nft list set bridge filtre autorises | grep -q 'elements'; then
    echo '  ensemble nftables : non vide (inattendu)'
else
    echo '  ensemble nftables : vide'
fi
perte=$(ip netns exec client ping -c 2 -W 1 10.10.0.1 2>&1 \
    | grep -o '[0-9]*% packet loss' || true)
echo "  ping : ${perte:-pas de réponse}"
