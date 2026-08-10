#!/bin/bash
# 01-etat-initial.sh — constat avant installation, sur chaque VM.
set -u

echo "==== $(hostname) ===="
echo "date       : $(date -Is)"
. /etc/os-release
echo "système    : $PRETTY_NAME"
echo "cœurs      : $(nproc) vCPU"
free -m | awk 'NR==2 {printf "mémoire    : %s Mo, %s Mo disponibles\n", $2, $7}'
df -h / | tail -1 | awk '{printf "disque /   : %s utilisés sur %s (%s)\n", $3, $2, $5}'
echo "--- services prometheus ---"
for s in prometheus prometheus-alertmanager prometheus-node-exporter; do
  printf '%-28s %s\n' "$s" "$(systemctl is-active "$s" 2>/dev/null || true)"
done
echo "--- écouteurs 9090 / 9093 / 9100 / 5001 ---"
ss -tln 2>/dev/null | grep -E ':(9090|9093|9100|5001)\b' || echo "aucun"
echo "--- paquets déjà présents ---"
dpkg-query -W -f='${Package} ${Version}\n' prometheus prometheus-node-exporter prometheus-alertmanager 2>/dev/null || echo "aucun"
