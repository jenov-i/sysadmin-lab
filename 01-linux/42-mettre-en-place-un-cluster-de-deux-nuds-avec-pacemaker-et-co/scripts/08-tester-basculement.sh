#!/bin/bash
# 08 — Basculement réel : mise en standby du nœud actif, observation de la VIP
# et du service sur l'autre nœud, puis retour à la situation initiale.
# Exécuté depuis lab-linux-03.
set -euo pipefail

etat() {
  echo "  VIP locale : $(ip -br -4 addr show | awk '/192.168.99.100/ {print $1}' || true)"
  echo "  curl VIP   : $(curl -sS --max-time 5 http://192.168.99.100/ 2>&1 || echo 'échec')"
}

attendre() {
  local motif="$1" i
  for i in $(seq 1 40); do
    if pcs status 2>/dev/null | grep -q "$motif"; then
      echo "  -> atteint après ~$((i*2)) s : $motif"
      return 0
    fi
    sleep 2
  done
  echo "  -> DÉLAI DÉPASSÉ en attendant : $motif" >&2
  return 1
}

echo "=== Test de basculement du cluster cluster-lab42 ==="
echo "date : $(date --iso-8601=seconds) — hôte : $(hostname)"
echo
echo "### 1. Situation initiale"
pcs status
etat
echo

echo "### 2. Mise en standby de lab-linux-03 (émulation d'une indisponibilité planifiée)"
pcs node standby lab-linux-03
attendre "Started lab-linux-04"
echo "-- état après basculement --"
pcs status
echo "-- nœud lab-linux-03 (ancien actif) --"
etat
echo

echo "### 3. Sortie du standby : la ressource reste sur lab-linux-04 (pas de retour automatique)"
pcs node unstandby lab-linux-03
sleep 5
pcs status
etat
echo

echo "### 4. Standby de lab-linux-04 : la ressource revient sur lab-linux-03"
pcs node standby lab-linux-04
attendre "Started lab-linux-03"
pcs status
etat
pcs node unstandby lab-linux-04
sleep 4
echo
echo "### 5. Situation finale"
pcs status
etat
echo
echo "-- historique des transitions (CIB) --"
echo "  dernières actions Pacemaker :"
grep -E 'crmd|pengine' /var/log/syslog 2>/dev/null | tail -5 || true
echo
echo "terminé : $(date --iso-8601=seconds)"
