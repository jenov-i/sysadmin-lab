#!/bin/bash
# Capture 04 — extrait réel du journal de lab-linux-04 lors du crash de lab-linux-03.
echo "01-42 - Crash brutal de lab-linux-03 vu depuis lab-linux-04"
echo "date : $(date '+%Y-%m-%d %H:%M:%S') - hote : $(hostname)"
echo "-- Corosync : lien KNET coupe, membre 1 perdu, quorum 2 maintenu --"
journalctl -u corosync --since '2027-01-02 07:58:24' --until '2027-01-02 07:58:31' \
  --no-pager -o short-iso 2>/dev/null \
  | sed -E 's/^[^T]+T([0-9:]+).*corosync\[[0-9]+\]: +//' | cut -c1-78 | head -10
echo "-- Pacemaker : pair DC mort, VIP et Web demarres sur .14 --"
journalctl -u pacemaker --since '2027-01-02 07:58:29' --until '2027-01-02 07:58:31' \
  --no-pager -o short-iso 2>/dev/null \
  | grep -E 'peer on the DC|state is now lost|Actions: Start|Between|Result of start operation for (VIP|Web)|Result of start operation for Web' \
  | sed -E 's/^[^T]+T([0-9:]+).*pacemaker-[a-z]+\[[0-9]+\]: +[a-z]+: /\1  /' | cut -c1-80 | head -10
echo "-- pas de retour arriere : .14 reste actif apres reprise de .13 --"
echo "  logs/09 : Online: [ lab-linux-04 ] / OFFLINE: [ lab-linux-03 ]"
echo "  curl a 07:58:46 : noeud actif: lab-linux-04 - VIP 192.168.99.100"
