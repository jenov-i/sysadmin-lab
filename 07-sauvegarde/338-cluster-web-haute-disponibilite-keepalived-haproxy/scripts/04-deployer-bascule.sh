#!/bin/bash
# 04-deployer-bascule.sh — installe Keepalived (adresse virtuelle) sur un nœud.
#
#   sudo bash 04-deployer-bascule.sh master   # lab-linux-01
#   sudo bash 04-deployer-bascule.sh backup   # lab-linux-02
#
# Le script installe aussi vip-notify.sh, qui journalise chaque changement
# d'état dans /var/log/vip-events.log : c'est la trace du basculement.

set -euo pipefail

ROLE="${1:?usage : 04-deployer-bascule.sh <master|backup>}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOTE="$(hostname -s)"

case "$ROLE" in
    master) CONF="keepalived-lab-linux-01.conf" ;;
    backup) CONF="keepalived-lab-linux-02.conf" ;;
    *) echo "Rôle inconnu : $ROLE (attendu : master ou backup)" >&2; exit 1 ;;
esac

echo "== Script de notification =="
install -m 0755 "$SCRIPT_DIR/vip-notify.sh" /usr/local/sbin/vip-notify.sh

echo "== Configuration Keepalived (${CONF}) =="
if [ -f /etc/keepalived/keepalived.conf ] && [ ! -f /etc/keepalived/keepalived.conf.orig ]; then
    cp -a /etc/keepalived/keepalived.conf /etc/keepalived/keepalived.conf.orig
fi
install -m 0644 "$SCRIPT_DIR/../configs/${CONF}" /etc/keepalived/keepalived.conf

echo "== Activation =="
systemctl enable keepalived >/dev/null 2>&1
systemctl restart keepalived
sleep 2
systemctl is-active keepalived
ip -brief addr show ens33
