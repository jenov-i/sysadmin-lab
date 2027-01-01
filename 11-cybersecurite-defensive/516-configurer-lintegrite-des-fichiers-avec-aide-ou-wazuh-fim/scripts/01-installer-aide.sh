#!/bin/bash
# 01-installer-aide.sh — installe AIDE sur lab-linux-04 et relève l'état initial.
# À exécuter en root sur lab-linux-04.
set -uo pipefail

echo "== Installation d'AIDE · $(date -Is) =="
echo "  hôte : $(hostname) · $(uname -sr)"
echo "  OS   : $(lsb_release -ds 2>/dev/null || grep PRETTY_NAME /etc/os-release)"
echo

echo "-- Paquets avant installation --"
dpkg-query -W -f='  ${Package} ${Version} ${Status}\n' aide aide-common 2>&1 || true
echo

echo "-- Installation (apt-get update + install) --"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq 2>&1 | tail -3 | sed 's/^/  /'
apt-get install -y -qq aide aide-common 2>&1 | tail -8 | sed 's/^/  /'
echo "  code apt-get : $?"
echo

echo "-- Versions et chemins --"
for o in aide aideinit aide.wrapper; do
  printf '  %-14s %s\n' "$o" "$(command -v "$o" || echo absent)"
done
aide --version 2>&1 | head -4 | sed 's/^/  /'
echo

echo "-- Configuration et base de données --"
ls -l /etc/aide/aide.conf /etc/aide/aide.conf.d/ 2>&1 | sed 's/^/  /'
mkdir -p /var/lib/aide
ls -ld /var/lib/aide 2>&1 | sed 's/^/  /'
echo "  ligne include dans aide.conf :"
grep -n '@@if\|@@include\|database_in\|database_out' /etc/aide/aide.conf 2>/dev/null | head -8 | sed 's/^/    /'
echo

echo "-- Planificateur fourni par le paquet --"
systemctl list-timers --all 2>/dev/null | grep -i aide | sed 's/^/  /' || echo "  aucun timer aide"
ls -l /etc/cron.daily/aide 2>&1 | sed 's/^/  /'
