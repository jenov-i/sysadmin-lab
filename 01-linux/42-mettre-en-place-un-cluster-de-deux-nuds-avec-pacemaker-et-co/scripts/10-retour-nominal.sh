#!/bin/bash
# 10 — Retour au nominal après redémarrage de lab-linux-03 : les deux nœuds
# se retrouvent, la ressource reste sur lab-linux-04 puis revient sur lab-linux-03.
# Exécuté depuis lab-linux-03.
set -euo pipefail

echo "=== Retour au nominal après redémarrage de lab-linux-03 ==="
echo "date : $(date --iso-8601=seconds) — hôte : $(hostname)"
echo
echo "-- attente du retour du nœud dans le cluster --"
for i in $(seq 1 30); do
  if pcs status 2>/dev/null | grep -q 'Online: \[ lab-linux-03 lab-linux-04 \]'; then
    echo "  les deux nœuds sont en ligne après ~$((i*3)) s"
    break
  fi
  sleep 3
done
pcs status
echo
echo "-- la ressource est restée sur lab-linux-04 (pas de retour automatique) --"
curl -sS --max-time 5 http://192.168.99.100/ || true
echo
echo "-- bascule contrôlée vers lab-linux-03 (standby temporaire de lab-linux-04) --"
pcs node standby lab-linux-04
for i in $(seq 1 30); do
  if pcs status 2>/dev/null | grep -q 'Started lab-linux-03'; then
    echo "  ressource de retour sur lab-linux-03 après ~$((i*2)) s"
    break
  fi
  sleep 2
done
pcs node unstandby lab-linux-04
sleep 3
echo
echo "-- état final --"
pcs status
echo "réponse HTTP : $(curl -sS --max-time 5 http://192.168.99.100/ 2>&1 || echo échec)"
echo "VIP locale  : $(ip -br -4 addr show | awk '/192.168.99.100/ {print $1}' || true)"
echo
echo "-- configuration sauvegardée (CIB) --"
pcs config | sed -n '1,60p'
echo
echo "terminé : $(date --iso-8601=seconds)"
