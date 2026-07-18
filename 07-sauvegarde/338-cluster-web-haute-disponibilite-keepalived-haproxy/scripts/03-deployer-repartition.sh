#!/bin/bash
# 03-deployer-repartition.sh — installe HAProxy sur un nœud répartiteur.
#
#   sudo bash 03-deployer-repartition.sh
#
# Le même fichier est déployé sur les deux nœuds : les deux écoutent en
# permanence sur 8088, ce qui rend le basculement d'adresse virtuelle instantané.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "== Sauvegarde de la configuration d'origine =="
if [ -f /etc/haproxy/haproxy.cfg ] && [ ! -f /etc/haproxy/haproxy.cfg.orig ]; then
    cp -a /etc/haproxy/haproxy.cfg /etc/haproxy/haproxy.cfg.orig
fi

echo "== Configuration HAProxy =="
install -m 0644 "$SCRIPT_DIR/../configs/haproxy.cfg" /etc/haproxy/haproxy.cfg
haproxy -c -f /etc/haproxy/haproxy.cfg

echo "== Activation =="
systemctl enable haproxy >/dev/null 2>&1
systemctl restart haproxy
sleep 1
systemctl is-active haproxy
ss -lntp | grep ':8088'
