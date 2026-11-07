#!/usr/bin/env bash
# 01-preparer-systeme.sh — préparation d'Ubuntu Server 22.04 (rapport p. 5–6)
# Réseau de laboratoire : VMnet1 Host-Only 192.168.50.0/24, serveur .10.
# Aucun secret n'est stocké par ce script.
set -euo pipefail

IFACE="${IFACE:-ens33}"
IP_CIDR="${IP_CIDR:-192.168.50.10/24}"
PASSERELLE="${PASSERELLE:-192.168.50.1}"

echo "[*] Interfaces réseau visibles :"
ip -br a || true

echo "[*] Mise à jour du système :"
sudo apt update
sudo apt upgrade -y
sudo apt install -y curl wget git net-tools

echo "[*] Contrôle de la configuration Netplan (${IFACE}, ${IP_CIDR}) :"
if [ -f /etc/netplan/net-config.yaml ]; then
  sudo netplan apply
else
  echo "    /etc/netplan/net-config.yaml absent — copier d'abord configs/netplan-net-config.yaml"
fi

echo "[*] Vérification de la connectivité :"
ip -br a show "${IFACE}" || ip -br a
ping -c 3 "${PASSERELLE}"
