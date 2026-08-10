#!/bin/bash
# 02-installer-node-exporter.sh — installe et démarre l'exporteur de métriques.
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive
echo "== Installation de prometheus-node-exporter =="
apt-get update -qq
apt-get install -y -qq prometheus-node-exporter

echo "== Démarrage =="
systemctl enable --now prometheus-node-exporter
systemctl restart prometheus-node-exporter
sleep 2
systemctl is-active prometheus-node-exporter
ss -tlnp | grep 9100

echo "== Métriques exposées =="
curl -s http://127.0.0.1:9100/metrics \
  | grep -E '^node_uname_info|^node_load1|^node_memory_MemTotal_bytes' | head -3

echo "== Version =="
dpkg-query -W -f='${Package} ${Version}\n' prometheus-node-exporter
