#!/bin/bash
# Recrée le commutateur simulé : deux namespaces, un pont, les règles nft.
set -euo pipefail

# Idempotent : on repart d'une topologie propre.
ip link del br0 2>/dev/null || true
ip link del veth-p 2>/dev/null || true
ip link del veth-l 2>/dev/null || true
ip netns del client 2>/dev/null || true
ip netns del lan 2>/dev/null || true

ip netns add client
ip netns add lan

# Port du client et port du réseau protégé, tous deux dans le pont.
ip link add veth-p type veth peer name veth-c
ip link set veth-c netns client
ip link add veth-l type veth peer name veth-s
ip link set veth-s netns lan

ip link add br0 type bridge
ip link set veth-p master br0
ip link set veth-l master br0
ip link set br0 up
ip link set veth-p up
ip link set veth-l up

# Sans ce masque, le pont ne remonte pas les EAPOL (01:80:c2:00:00:03)
# vers la pile locale, donc hostapd ne verrait jamais le supplicant.
echo 8 > /sys/class/net/br0/bridge/group_fwd_mask

ip netns exec client ip link set lo up
ip netns exec client ip link set veth-c up
ip netns exec client ip addr add 10.10.0.2/24 dev veth-c

ip netns exec lan ip link set lo up
ip netns exec lan ip link set veth-s up
ip netns exec lan ip addr add 10.10.0.1/24 dev veth-s

mkdir -p /var/log/dot1x /srv/www
printf 'reseau protege du lab 802.1X\n' > /srv/www/index.html
nft -f /etc/dot1x/filtre.nft
