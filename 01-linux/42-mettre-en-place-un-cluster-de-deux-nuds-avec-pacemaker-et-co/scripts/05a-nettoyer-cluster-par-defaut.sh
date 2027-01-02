#!/bin/bash
# 05a — Les paquets Ubuntu créent un cluster local « debian » au démarrage.
# On le détruit sur chaque nœud avant de former le cluster à deux nœuds.
set -euo pipefail

echo "=== Nettoyage du cluster local par défaut ==="
echo "date : $(date --iso-8601=seconds) — hôte : $(hostname)"
echo "avant : corosync=$(systemctl is-active corosync 2>&1) pacemaker=$(systemctl is-active pacemaker 2>&1)"
ls -l /etc/corosync/corosync.conf 2>&1 || true

pcs cluster destroy --force 2>&1 || pcs cluster destroy 2>&1 || true
systemctl disable --now corosync pacemaker 2>/dev/null || true
rm -f /etc/corosync/corosync.conf
rm -rf /var/lib/pacemaker/cib/*

echo
echo "après : corosync=$(systemctl is-active corosync 2>&1) pacemaker=$(systemctl is-active pacemaker 2>&1)"
echo "corosync.conf : $(ls /etc/corosync/corosync.conf 2>&1 || true)"
echo "terminé : $(date --iso-8601=seconds)"
