#!/bin/bash
# Capture 05 — état final après redémarrage de lab-linux-03 et bascule contrôlée.
echo "01-42 - Retour nominal apres redemarrage et bascule controlee"
echo "date : $(date '+%Y-%m-%d %H:%M:%S') - hote : $(hostname)"
echo "-- etat final du cluster --"
pcs status | grep -vE 'Last updated|Last change|Version|by root' | sed 's/^/  /' | head -22
echo "-- service et VIP --"
echo "  curl / : $(curl -sS --max-time 5 http://192.168.99.100/)"
echo "  VIP    : $(ip -br -4 addr show | grep -w 192.168.99.100 | awk '{print $1" "$3}')"
echo "-- persistance --"
echo "  corosync en/actif : $(systemctl is-enabled corosync)/$(systemctl is-active corosync)"
echo "  pacemaker en/actif: $(systemctl is-enabled pacemaker)/$(systemctl is-active pacemaker)"
echo "  pcsd en/actif     : $(systemctl is-enabled pcsd)/$(systemctl is-active pcsd)"
echo "  corosync.conf : $(grep -cE 'ring0_addr' /etc/corosync/corosync.conf) adresses ring0 | authkey $(stat -c '%a %U:%G' /etc/corosync/authkey)"
