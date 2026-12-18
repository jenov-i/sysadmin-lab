#!/bin/bash
# 05-debloquer-et-verifier.sh — constate l'effet du blocage puis retire la règle iptables.
# À exécuter en root sur lab-linux-04 après les tentatives de sonde depuis l'attaquant.
set -uo pipefail
IP="${1:-192.168.99.11}"
AVANT=$(cat /tmp/503-lignes-avant 2>/dev/null || echo '?')
DEBUT=$(cat /tmp/503-blocage-debut 2>/dev/null || echo '?')
APRES=$(wc -l < /var/log/auth.log)

echo "== Vérification du blocage et levée · $(date -Is) =="
echo "  blocage en place depuis : $DEBUT"
echo "  règle active : $(iptables -S INPUT | grep -E -- "-s ${IP}(/32)? -j DROP" || echo ABSENTE)"
echo "  lignes auth.log : $AVANT avant blocage → $APRES maintenant"
if [ "$AVANT" = "$APRES" ]; then
  echo "  constat : aucune nouvelle ligne auth.log pendant le blocage"
else
  echo "  constat : $((APRES - AVANT)) nouvelle(s) ligne(s) auth.log pendant le blocage"
fi
echo "  dernières lignes auth.log :"
tail -3 /var/log/auth.log | sed 's/^/    /'
echo

if iptables -C INPUT -s "$IP" -j DROP 2>/dev/null; then
  iptables -D INPUT -s "$IP" -j DROP
  echo "  règle retirée pour $IP"
else
  echo "  règle absente, rien à retirer"
fi
echo "== Règles INPUT après levée =="
iptables -S INPUT | sed 's/^/  /'
echo "  ligne de contrôle : $(iptables -S INPUT | grep -E -- "-s ${IP}(/32)? -j DROP" || echo ABSENTE)"
rm -f /tmp/503-lignes-avant /tmp/503-blocage-debut
