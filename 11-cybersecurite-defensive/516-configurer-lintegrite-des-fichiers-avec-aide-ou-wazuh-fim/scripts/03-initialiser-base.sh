#!/bin/bash
# 03-initialiser-base.sh — initialise la base d'intégrité AIDE et vérifie
# qu'un contrôle immédiat est propre (aucune modification).
set -uo pipefail
CFG=/etc/aide/aide-soc.conf
DB=/var/lib/aide/aide-soc.db

echo "== Initialisation de la base d'intégrité AIDE · $(date -Is) =="
echo "  hôte : $(hostname) · $(uname -sr)"
echo

echo "-- Base avant initialisation --"
ls -l /var/lib/aide/aide-soc.db* 2>&1 | sed 's/^/  /'
echo

echo "-- Initialisation (aide --init) --"
DEB=$(date +%s)
aide --config="$CFG" --init 2>&1 | tee /tmp/516-aide-init.txt | tail -18 | sed 's/^/  /'
RC=${PIPESTATUS[0]}
FIN=$(date +%s)
echo "  code retour : $RC · durée : $((FIN-DEB)) s"
if [ -f /var/lib/aide/aide-soc.db.new ]; then
  cp -f /var/lib/aide/aide-soc.db.new /var/lib/aide/aide-soc.db
  chmod 600 /var/lib/aide/aide-soc.db /var/lib/aide/aide-soc.db.new
  echo "  base active : $(ls -l /var/lib/aide/aide-soc.db | awk '{print $5" octets, "$1" "$3":"$4}')"
  echo "  sha256 base : $(sha256sum /var/lib/aide/aide-soc.db | cut -d' ' -f1)"
else
  echo "  ERREUR : /var/lib/aide/aide-soc.db.new absent"
  exit 1
fi
echo

echo "-- Contrôle immédiat (aide --check) --"
aide --config="$CFG" --check > /tmp/516-aide-check.txt 2>&1
RC2=$?
echo "  code retour : $RC2"
grep -E '^(Summary:|  (Total number of entries|Added entries|Removed entries|Changed entries)|End timestamp)' /tmp/516-aide-check.txt | sed 's/^/  /'
echo

echo "-- État du timer de surveillance --"
echo "  timer : $(systemctl is-active aide-fim.timer) / $(systemctl is-enabled aide-fim.timer)"
systemctl list-timers aide-fim.timer --no-pager 2>/dev/null | sed 's/^/  /'
echo "  dernier cycle journalisé :"
tail -2 /var/log/aide-fim.log 2>/dev/null | sed 's/^/    /'
echo
echo "-- Entrées suivies dans la base --"
grep -a -o '/[a-zA-Z0-9._/-]*' /var/lib/aide/aide-soc.db | sort -u | wc -l | sed 's/^/  chemins distincts : /'
