#!/bin/bash
# 05 — Authentification réciproque pcs, création et démarrage du cluster lab42.
# Exécuté depuis lab-linux-03 (nœud d'administration du cluster).
# Les adresses sont explicites : sur Ubuntu, 127.0.1.1 pointe vers le nom
# d'hôte en premier dans /etc/hosts, ce qui égarerait Corosync sur la boucle.
set -euo pipefail

PASSFILE=/root/.42-hacluster-pass
PASS=$(tr -d '\r\n' < "$PASSFILE")

echo "=== Création du cluster cluster-lab42 ==="
echo "date : $(date --iso-8601=seconds) — hôte : $(hostname)"
echo "nœuds : lab-linux-03 (192.168.99.13), lab-linux-04 (192.168.99.14)"
echo

echo "-- authentification des nœuds auprès de pcsd --"
pcs host auth lab-linux-03 addr=192.168.99.13 lab-linux-04 addr=192.168.99.14 -u hacluster -p "$PASS"
echo

echo "-- création et démarrage du cluster --"
pcs cluster setup cluster-lab42 \
  lab-linux-03 addr=192.168.99.13 \
  lab-linux-04 addr=192.168.99.14 \
  --start --enable
echo "-- attente de l'élection du DC (jusqu'à 90 s) --"
for i in $(seq 1 30); do
  if pcs status 2>/dev/null | grep -q 'Online: \[ lab-linux-03 lab-linux-04 \]'; then
    echo "  les deux nœuds sont en ligne après ~$((i*3)) s"
    break
  fi
  sleep 3
done
echo

echo "-- propriétés du cluster (lab 2 nœuds sans fence matériel) --"
pcs property set stonith-enabled=false
pcs property set no-quorum-policy=ignore
pcs property set start-failure-is-fatal=false
echo

echo "-- état corosync --"
pcs cluster status
echo

echo "-- anneaux corosync configurés --"
grep -E 'ring0_addr|nodeid|two_node|wait_for_all' /etc/corosync/corosync.conf | sed 's/^/  /' || true
echo

echo "-- état du cluster --"
pcs status
echo
echo "-- configuration CIB (extrait) --"
pcs config show | sed -n '1,80p'
echo
echo "terminé : $(date --iso-8601=seconds)"
