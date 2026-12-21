#!/bin/bash
# Capture 01 — AIDE installé et service de contrôle planifié.
printf '\033[?25l'
echo
echo "=== 11-516 · AIDE installe sur lab-linux-04 (2027-01-01) ==="
echo "  hote : $(hostname) · $(uname -sr) · $(lsb_release -ds 2>/dev/null)"
echo
echo "-- Paquets et binaires --"
dpkg-query -W -f='  paquet ${Package} ${Version} (${Status})\n' aide aide-common 2>/dev/null
aide --version 2>/dev/null | head -1 | sed 's/^/  /'
echo "  chemin : $(command -v aide) · $(command -v aideinit)"
echo
echo "-- Configuration dediee --"
ls -l /etc/aide/aide-soc.conf | awk '{print "  "$1" "$3":"$4" "$5" octets "$NF}'
echo "  groupes d attributs : SOCETC (etc) et SOCAPP (applicatif)"
echo
echo "-- Ordonnanceur systemd --"
systemctl list-timers aide-fim.timer --no-pager | sed -n '2p' | awk '{print "  prochain : "$2" "$3" "$4" (dans "$5") · unite "$13}'
echo "  timer : $(systemctl is-active aide-fim.timer) / $(systemctl is-enabled aide-fim.timer)"
echo
echo "-- Base d integrite --"
ls -l /var/lib/aide/aide-soc.db | awk '{print "  "$1" "$3":"$4" "$5" octets"}'
echo "  sha256 : $(sha256sum /var/lib/aide/aide-soc.db | cut -c1-48)..."
