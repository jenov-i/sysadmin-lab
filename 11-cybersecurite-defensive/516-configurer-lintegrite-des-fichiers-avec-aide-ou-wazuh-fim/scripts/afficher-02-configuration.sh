#!/bin/bash
# Capture 02 — portée surveillée par AIDE et journal du timer.
printf '\033[?25l'
echo
echo "=== 11-516 · Perimetre surveille par AIDE (aide-soc.conf) ==="
echo
echo "-- Fichiers et repertoires surveilles --"
grep -E '^/(etc|usr|srv)' /etc/aide/aide-soc.conf | sed 's/^/  /'
echo
echo "-- Attributs controles --"
grep -E '^SOC' /etc/aide/aide-soc.conf | sed 's/^/  /'
echo "  p=perms i=inode n=liens u/g=proprietaire s=taille b=blocs"
echo "  m=mtime c=ctime sha256"
echo
echo "-- Bruit ignore et base --"
grep -E '^!|^database_in' /etc/aide/aide-soc.conf | sed 's/^/  /'
echo
echo "-- Timer et dernier cycle --"
echo "  aide-fim.timer : $(systemctl is-active aide-fim.timer) / $(systemctl is-enabled aide-fim.timer)"
systemctl list-timers aide-fim.timer --no-pager | sed -n '2p' | awk '{print "  prochain : "$2" "$3" "$4" (dans "$5") · unite "$13}'
echo "  journal /var/log/aide-fim.log :"
tail -3 /var/log/aide-fim.log | cut -c1-92 | sed 's/^/    /'
echo
echo "-- Base AIDE active --"
echo "  $(stat -c '%n : %s octets, %A %U:%G' /var/lib/aide/aide-soc.db)"
