#!/bin/bash
# ============================================================
# 01 — Préparation de nagios-srv (Ubuntu Server 22.04 LTS)
# Nom d'hôte, fuseau, adresse statique 192.168.99.10/24 et
# vérification de l'accès à l'API Telegram.
# ============================================================
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Ce script doit être lancé avec sudo." >&2
    exit 1
fi

INTERFACE="${1:-ens33}"
CONFIG_DIR="$(cd "$(dirname "$0")/../configs" && pwd)"

echo "== Nom d'hôte et fuseau horaire =="
hostnamectl set-hostname nagios-srv
timedatectl set-timezone Africa/Brazzaville
lsb_release -d
timedatectl --no-pager

echo "== Désactivation de la configuration réseau cloud-init =="
mkdir -p /etc/cloud/cloud.cfg.d
printf 'network: {config: disabled}\n' > /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg

echo "== Application de l'adresse statique (${INTERFACE}) =="
if ! grep -q "^\s*${INTERFACE}:" "$CONFIG_DIR/netplan-nagios-srv.yaml"; then
    echo "Interface ${INTERFACE} absente du modèle Netplan : adapter le nom avec 'ip -br a'." >&2
    exit 1
fi
install -m 600 -o root -g root "$CONFIG_DIR/netplan-nagios-srv.yaml" /etc/netplan/net-conf.yaml
netplan apply
ip -br a
ip route

echo "== Contrôles de connectivité =="
ping -c 3 192.168.99.2
ping -c 3 1.1.1.1
getent hosts api.telegram.org
curl -s -o /dev/null -w 'api.telegram.org -> HTTP %{http_code}\n' https://api.telegram.org
