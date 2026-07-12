#!/bin/bash
# site-lan-up.sh — simule le réseau local d'un site derrière la VM.
#
# Appelé par wg-quick (PostUp) avec deux adresses :
#   $1 = adresse du routeur du site sur son LAN (ex. 10.10.1.1)
#   $2 = adresse d'un hôte du site, placé dans un namespace (ex. 10.10.1.10)
#
# Le namespace « hote » isole un hôte qui ne voit que son LAN ; il faut donc
# que la VM route et que WireGuard transporte les paquets entre sites.

set -euo pipefail

SITE_IP="${1:?adresse routeur du site requise}"
HOST_IP="${2:?adresse hote du site requise}"

# Namespace de l'hôte du site
ip netns add hote 2>/dev/null || true

# Lien veth : une extrémité dans la VM (routeur), l'autre dans le namespace
ip link add veth-hote type veth peer name veth-site 2>/dev/null || true
ip link set veth-hote netns hote
ip addr add "${SITE_IP}/24" dev veth-site 2>/dev/null || true
ip link set veth-site up

# Configuration de l'hôte dans son namespace
ip netns exec hote ip addr add "${HOST_IP}/24" dev veth-hote 2>/dev/null || true
ip netns exec hote ip link set veth-hote up
ip netns exec hote ip link set lo up
ip netns exec hote ip route replace default via "${SITE_IP}"

# Le routeur du site doit transmettre entre son LAN et le tunnel.
# Docker positionne la chaîne FORWARD en DROP : on autorise explicitement les
# flux site <-> tunnel (et tunnel <-> tunnel pour le transit entre sites).
sysctl -qw net.ipv4.ip_forward=1
if command -v iptables >/dev/null 2>&1; then
    iptables -C FORWARD -i veth-site -o wg0 -j ACCEPT 2>/dev/null || \
        iptables -I FORWARD 1 -i veth-site -o wg0 -j ACCEPT
    iptables -C FORWARD -i wg0 -o veth-site -j ACCEPT 2>/dev/null || \
        iptables -I FORWARD 1 -i wg0 -o veth-site -j ACCEPT
    iptables -C FORWARD -i wg0 -o wg0 -j ACCEPT 2>/dev/null || \
        iptables -I FORWARD 1 -i wg0 -o wg0 -j ACCEPT
fi
