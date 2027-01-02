#!/bin/bash
# 06 — Crée l'IP virtuelle et le service nginx dans un groupe ordonné WebCluster.
set -euo pipefail

echo "=== Configuration des ressources du cluster ==="
echo "date : $(date --iso-8601=seconds) — hôte : $(hostname)"
echo

echo "-- agents disponibles --"
for a in /usr/lib/resource-agents/heartbeat/IPaddr2 /usr/lib/resource-agents/systemd; do
  ls -l "$a" 2>/dev/null || true
done
echo

echo "-- création de la ressource VIP (IPaddr2) --"
pcs resource create VIP ocf:heartbeat:IPaddr2 \
  ip=192.168.99.100 cidr_netmask=24 \
  op monitor interval=10s timeout=20s
echo

echo "-- création de la ressource Web (ocf:heartbeat:nginx) --"
pcs resource create Web ocf:heartbeat:nginx \
  configfile=/etc/nginx/nginx.conf httpd=/usr/sbin/nginx \
  op monitor interval=15s timeout=20s
echo

echo "-- groupe ordonné WebCluster : VIP puis Web --"
pcs resource group add WebCluster VIP
pcs resource group add WebCluster Web
echo

sleep 8
echo "-- état des ressources --"
pcs status
echo
echo "-- contraintes et ordre --"
pcs constraint config 2>/dev/null || pcs constraint show --full 2>/dev/null || true
echo
echo "-- emplacement effectif --"
pcs resource status
echo
echo "-- IP virtuelle sur les nœuds --"
ip -br -4 addr show | sed 's/^/  /'
echo
echo "terminé : $(date --iso-8601=seconds)"
