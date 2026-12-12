#!/bin/bash
# 06-verifier-centralisation.sh — constate les journaux reçus sur le serveur.
set -u

echo "== fichiers reçus =="
find /var/log/remote -type f -printf '%TY-%Tm-%Td %TH:%TM %8s o  %p\n' | sort

for h in lab-linux-01 lab-linux-03; do
  echo
  echo "== $h =="
  if compgen -G "/var/log/remote/$h/*.log" >/dev/null; then
    tail -n 4 /var/log/remote/"$h"/*.log | cut -c1-135
  else
    echo "aucun journal reçu"
  fi
done

echo
echo "== messages de test reçus =="
for h in lab-linux-01 lab-linux-03; do
  echo "-- $h --"
  grep -h "test-0[123]" /var/log/remote/$h/*.log 2>/dev/null | tail -3 | cut -c1-135 || echo "aucun"
done

echo
echo "== message UDP 514 =="
grep -h "udp-test" /var/log/remote/*/*.log 2>/dev/null | tail -3 | cut -c1-135 || echo "absent"

echo
echo "== connexions établies vers 6514 =="
ss -tnp | grep 6514 | cut -c1-110 || echo "aucune"
