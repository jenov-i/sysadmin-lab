#!/bin/bash
# 02-activer-noeud.sh — installe la configuration WireGuard d'un nœud.
#
# A executer en root, depuis le dossier du projet :
#   sudo bash 02-activer-noeud.sh configs/wg0-lab-linux-01.conf.example
#
# Le fichier d'exemple contient le marqueur <CLE_PRIVEE_DU_NOEUD> ; ce script le
# remplace par la clé privée locale (/etc/wireguard/private.key) sans jamais
# faire sortir la clé de la machine.

set -euo pipefail

MODELE="${1:?usage : 02-activer-noeud.sh <configs/wg0-NOEUD.conf.example>}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ ! -s /etc/wireguard/private.key ]; then
    echo "Clé absente : lancez d'abord 01-installer-wireguard.sh" >&2
    exit 1
fi

echo "== Script de réseau local du site =="
install -m 0755 "$SCRIPT_DIR/site-lan-up.sh" /usr/local/sbin/site-lan-up.sh

echo "== Configuration WireGuard =="
sed "s|<CLE_PRIVEE_DU_NOEUD>|$(cat /etc/wireguard/private.key)|" \
    "$MODELE" > /etc/wireguard/wg0.conf
chmod 600 /etc/wireguard/wg0.conf

echo "== Activation =="
systemctl enable wg-quick@wg0
systemctl restart wg-quick@wg0
sleep 1
wg show wg0
