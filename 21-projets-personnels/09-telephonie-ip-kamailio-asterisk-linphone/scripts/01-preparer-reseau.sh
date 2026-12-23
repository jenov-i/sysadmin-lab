#!/bin/bash
# ============================================================
# 01 — Préparation du réseau d'un hôte du labo VoIP/SIP
# Usage (root) : sudo bash 01-preparer-reseau.sh kamailio|asterisk|client1|client2
# Applique le Netplan extrait du guide (p. 8–10) et vérifie l'adressage.
# ============================================================
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Ce script doit être lancé avec sudo." >&2
    exit 1
fi

ROLE="${1:-}"
CONFIG_DIR="$(cd "$(dirname "$0")/../configs" && pwd)"
TMP_NETPLAN=""

cleanup() {
    if [[ -n "$TMP_NETPLAN" && -f "$TMP_NETPLAN" ]]; then
        rm -f "$TMP_NETPLAN"
    fi
}
trap cleanup EXIT

case "$ROLE" in
    kamailio)
        SRC="$CONFIG_DIR/netplan-kamailio-server.yaml"
        DEST="/etc/netplan/00-installer-config.yaml"
        ;;
    asterisk)
        SRC="$CONFIG_DIR/netplan-asterisk-server.yaml"
        DEST="/etc/netplan/00-installer-config.yaml"
        ;;
    client1)
        SRC="$CONFIG_DIR/netplan-client1.yaml"
        DEST="/etc/netplan/01-network-manager-all.yaml"
        ;;
    client2)
        SRC="$CONFIG_DIR/netplan-client1.yaml"
        DEST="/etc/netplan/01-network-manager-all.yaml"
        TMP_NETPLAN="$(mktemp)"
        sed 's/192\.168\.50\.40/192.168.50.41/g' "$SRC" > "$TMP_NETPLAN"
        SRC="$TMP_NETPLAN"
        ;;
    *)
        echo "Usage : sudo bash $0 kamailio|asterisk|client1|client2" >&2
        exit 2
        ;;
esac

echo "== Application du Netplan ($ROLE) =="
install -m 600 -o root -g root "$SRC" "$DEST"
netplan apply
ip -br a
ip route

echo "== Contrôles de connectivité (depuis un client ou un serveur) =="
ip route get 192.168.50.20 >/dev/null 2>&1 && echo "Route vers kamailio-server OK"
ping -c 3 192.168.50.20 || true
ping -c 3 192.168.50.30 || true
echo "Rappel : si ICMP est bloqué, autoriser avec 'sudo ufw allow proto icmp'."
