#!/bin/bash
# ============================================================
# 01 — Préparation de la VM Ubuntu Server 22.04 (rapport p. 2–3)
# Met à jour le système, installe curl/gnupg/net-tools et vérifie
# Node.js/npm. Le rapport ne fournit pas de configuration Netplan :
# l'adresse statique 192.168.50.20 est saisie pendant l'installation.
# ============================================================
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Ce script doit être lancé avec sudo." >&2
    exit 1
fi

echo "== Système =="
. /etc/os-release
echo "${PRETTY_NAME:-système inconnu}"

echo "== Mise à jour et paquets de base =="
apt update
apt upgrade -y
apt install -y curl gnupg net-tools

echo "== Adressage de la VM =="
ip -br a
ip route
echo "Attendu par le rapport : 192.168.50.20 (interface NAT/Bridged pour joindre le port 3500 depuis l'hôte)."
echo "Connexion SSH annoncée par le rapport : ssh test@192.168.50.20"

echo "== Versions Node.js =="
if command -v node >/dev/null 2>&1; then
    node -v
    npm -v
else
    echo "Node.js est absent. Le rapport indique Node.js v20.20.2 déjà installé sur la VM mais ne documente pas sa procédure d'installation." >&2
    exit 1
fi
echo "Attendu par le rapport : node v20.20.2"
