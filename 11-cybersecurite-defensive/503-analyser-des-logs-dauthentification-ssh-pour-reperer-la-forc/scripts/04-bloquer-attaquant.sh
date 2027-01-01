#!/bin/bash
# 04-bloquer-attaquant.sh — installe une règle iptables temporaire contre l'IP attaquante.
# À exécuter en root sur lab-linux-04.
set -uo pipefail
IP="${1:-192.168.99.11}"

echo "== Blocage iptables de l'attaquant · $(date -Is) =="
echo "  cible : $(hostname) · IP source à bloquer : $IP"
echo

echo "== Règles INPUT avant blocage =="
iptables -S INPUT | sed 's/^/  /'
echo

if iptables -C INPUT -s "$IP" -j DROP 2>/dev/null; then
  echo "  règle déjà présente pour $IP"
else
  iptables -I INPUT 1 -s "$IP" -j DROP
  echo "  règle ajoutée en tête de INPUT"
fi

echo "== Règles INPUT après blocage =="
iptables -S INPUT | sed 's/^/  /'
echo
echo "  ligne de contrôle : $(iptables -S INPUT | grep -E -- "-s ${IP}(/32)? -j DROP" || echo ABSENTE)"
echo "  lignes auth.log avant blocage : $(wc -l < /var/log/auth.log)"
printf '%s\n' "$(wc -l < /var/log/auth.log)" > /tmp/503-lignes-avant
date -Is > /tmp/503-blocage-debut
echo "  horodatage blocage : $(cat /tmp/503-blocage-debut)"
