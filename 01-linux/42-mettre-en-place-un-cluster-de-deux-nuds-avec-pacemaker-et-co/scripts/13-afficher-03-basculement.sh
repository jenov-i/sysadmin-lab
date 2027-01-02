#!/bin/bash
# Capture 03 — extrait réel du journal Pacemaker lors du test de basculement.
echo "01-42 - Basculement controle par standby (journal Pacemaker)"
echo "date : $(date '+%Y-%m-%d %H:%M:%S') - hote : $(hostname)"
echo "-- actions VIP / Web entre 07:57:54 et 07:58:12 --"
journalctl --since '2027-01-02 07:57:54' --until '2027-01-02 07:58:12' \
  -t pacemaker-controld --no-pager -o short-iso 2>/dev/null \
  | grep -E 'Initiating (start|stop) operation (VIP|Web)|Result of (start|stop) operation for (VIP|Web)' \
  | sed -E 's/^[^T]+T([0-9:]+).*notice: /\1  /' | cut -c1-82 | head -12
echo "-- basculement en 2 temps (logs/08-basculement.txt) --"
echo "  07:57:54  standby lab-linux-03 -> VIP+Web sur lab-linux-04 en ~4 s"
echo "            curl : noeud actif: lab-linux-04 (VIP absente de .13)"
echo "  07:58:03  unstandby .13 -> la ressource reste sur .14"
echo "  07:58:04  standby lab-linux-04 -> retour sur lab-linux-03 en ~4 s"
echo "-- situation finale maintenant --"
pcs status | grep -E 'Current DC|partition with|Online:|WebCluster|VIP|Web\s+\(' | sed 's/^/  /'
echo "  curl VIP : $(curl -sS --max-time 5 http://192.168.99.100/)"
