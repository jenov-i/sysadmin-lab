#!/bin/bash
# 01-installer-wireguard.sh — installe WireGuard et génère la clé du nœud.
#
# A executer en root sur chaque VM :
#   sudo bash 01-installer-wireguard.sh
#
# Affiche la clé publique à reporter dans les configurations des autres nœuds.

set -euo pipefail

echo "== Installation =="
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq wireguard-tools

echo "== Activation du routage IPv4 =="
printf 'net.ipv4.ip_forward=1\n' > /etc/sysctl.d/99-wireguard-forward.conf
sysctl -qw net.ipv4.ip_forward=1

echo "== Génération de la clé =="
install -d -m 700 /etc/wireguard
if [ ! -s /etc/wireguard/private.key ]; then
    umask 077
    wg genkey > /etc/wireguard/private.key
fi
chmod 600 /etc/wireguard/private.key
wg pubkey < /etc/wireguard/private.key > /etc/wireguard/public.key

echo
echo "Clé publique de ce nœud (à mettre dans les [Peer] des autres) :"
cat /etc/wireguard/public.key
