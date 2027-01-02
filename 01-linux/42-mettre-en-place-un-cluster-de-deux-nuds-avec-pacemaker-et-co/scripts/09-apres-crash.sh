#!/bin/bash
# 09 — Constat après arrêt brutal (crash) du nœud actif lab-linux-03.
# Exécuté depuis lab-linux-04, devenu nœud actif.
set -uo pipefail

echo "=== Constat après crash de lab-linux-03 ==="
echo "date : $(date --iso-8601=seconds) — hôte : $(hostname)"
echo
echo "-- état du cluster vu depuis lab-linux-04 --"
pcs status 2>&1
echo
echo "-- VIP et nginx sur ce nœud --"
ip -br -4 addr show | grep -E 'ens33' || true
pgrep -a nginx | head -3 || true
echo "réponse HTTP : $(curl -sS --max-time 5 http://192.168.99.100/ 2>&1 || echo échec)"
echo
echo "-- quorum : nœud seul avec no-quorum-policy=ignore --"
pcs quorum status 2>&1 | sed -n '1,20p'
echo
echo "-- journal Corosync (perte du membre 1) --"
journalctl -u corosync --since '5 min ago' --no-pager 2>/dev/null | grep -E 'KNET|TOTEM|QUORUM|Members' | tail -15 || true
echo
echo "-- journal Pacemaker (transitions) --"
journalctl -u pacemaker --since '5 min ago' --no-pager 2>/dev/null | grep -E 'notice|warning' | tail -10 || true
echo
echo "terminé : $(date --iso-8601=seconds)"
