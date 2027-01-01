#!/bin/bash
# Capture 05 — relecture console des journaux enregistres du blocage iptables.
set -uo pipefail
echo
echo "=== 11-503 · Blocage iptables de l'attaquant (journaux 06 a 09) ==="
echo
if [ -d /tmp/503-logs ]; then
  echo "-- 06-blocage-iptables · regle posee --"
  grep -E 'hôte|horodatage|ligne de contrôle|DROP' /tmp/503-logs/06-blocage-iptables.txt | sed 's/^/  /' | cut -c1-92
  echo
  echo "-- 07-sonde-pendant-blocage · depuis 192.168.99.11 --"
  grep -E 'sonde|hôte' /tmp/503-logs/07-sonde-pendant-blocage.txt | sed 's/^/  /' | cut -c1-92
  echo
  echo "-- 09-controle-source · fenetre 10:42:09 -> 10:42:26 --"
  grep -E '^(lignes|provenant)|^  +[0-9]+ ' /tmp/503-logs/09-controle-source-pendant-blocage.txt | sed 's/^/  /' | cut -c1-92
  echo
  echo "-- 08-verification-levement · regle retiree --"
  grep -E 'blocage en place|constat|règle retirée|ligne de contrôle' /tmp/503-logs/08-verification-levement.txt | sed 's/^/  /' | cut -c1-92
else
  echo "  journaux absents de /tmp/503-logs"
fi
