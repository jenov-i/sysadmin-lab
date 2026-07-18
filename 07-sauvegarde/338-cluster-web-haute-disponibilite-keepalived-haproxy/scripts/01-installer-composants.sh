#!/bin/bash
# 01-installer-composants.sh — installe les paquets selon le rôle de la VM.
#
#   sudo bash 01-installer-composants.sh lb     # répartiteurs (.11 et .12)
#   sudo bash 01-installer-composants.sh web    # serveurs web (.13 et .14)
#
# Aucune donnée n'est écrite hors des paquets : la configuration est appliquée
# par les scripts 02 à 04.

set -euo pipefail

ROLE="${1:?usage : 01-installer-composants.sh <lb|web>}"

echo "== Mise à jour de l'inventaire des paquets =="
DEBIAN_FRONTEND=noninteractive apt-get update -qq

case "$ROLE" in
    lb)
        echo "== Installation de HAProxy et Keepalived =="
        DEBIAN_FRONTEND=noninteractive apt-get install -y -qq haproxy keepalived
        haproxy -v | head -1
        keepalived --version 2>&1 | head -1
        ;;
    web)
        echo "== Installation de Nginx =="
        DEBIAN_FRONTEND=noninteractive apt-get install -y -qq nginx
        nginx -v
        ;;
    *)
        echo "Rôle inconnu : $ROLE (attendu : lb ou web)" >&2
        exit 1
        ;;
esac

echo "Composants installés sur $(hostname -s)."
