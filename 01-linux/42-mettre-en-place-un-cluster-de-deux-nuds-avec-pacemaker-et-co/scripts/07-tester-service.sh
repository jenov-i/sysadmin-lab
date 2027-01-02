#!/bin/bash
# 07 — Vérifie le service derrière l'IP virtuelle : réponse HTTP et hôte actif.
set -uo pipefail

echo "=== Test du service web derrière la VIP ==="
echo "date : $(date --iso-8601=seconds) — hôte : $(hostname)"
echo
echo "-- réponse HTTP de la VIP 192.168.99.100 --"
for i in 1 2 3; do
  printf 'essai %d : ' "$i"
  curl -sS --max-time 5 http://192.168.99.100/ || echo "échec"
done
echo
echo "-- page /health --"
curl -sS --max-time 5 http://192.168.99.100/health || echo "échec"
echo
echo "-- où est la VIP ? --"
echo "sur $(hostname) :"
ip -br -4 addr show | grep -w 192.168.99.100 || echo "  absente"
echo
echo "-- processus nginx et emplacement du groupe --"
pcs status resources
pgrep -a nginx | head -3 || true
echo
echo "-- sockets en écoute sur le port 80 --"
ss -tlnp 2>/dev/null | grep -E ':80\b' || true
echo
echo "terminé : $(date --iso-8601=seconds)"
