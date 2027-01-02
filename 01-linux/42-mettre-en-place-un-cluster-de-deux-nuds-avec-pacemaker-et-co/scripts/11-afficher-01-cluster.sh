#!/bin/bash
# Capture 01 — paquets, services et nœuds du cluster.
. /etc/os-release
echo "01-42 - Cluster Pacemaker + Corosync a deux noeuds"
echo "date : $(date '+%Y-%m-%d %H:%M:%S') - hote : $(hostname) - $PRETTY_NAME"
echo "-- versions installees --"
printf "pacemaker %s | corosync %s\n" "$(dpkg-query -W -f='${Version}' pacemaker)" "$(dpkg-query -W -f='${Version}' corosync)"
printf "pcs %s | resource-agents %s\n" "$(dpkg-query -W -f='${Version}' pcs)" "$(dpkg-query -W -f='${Version}' resource-agents)"
echo "-- services sur ce noeud --"
printf "corosync %s/%s | pacemaker %s/%s | pcsd %s/%s:2224\n" \
  "$(systemctl is-enabled corosync)" "$(systemctl is-active corosync)" \
  "$(systemctl is-enabled pacemaker)" "$(systemctl is-active pacemaker)" \
  "$(systemctl is-enabled pcsd)" "$(systemctl is-active pcsd)"
echo "pair : lab-linux-04 = $(getent hosts lab-linux-04 | awk '{print $1}')"
echo "-- anneaux Corosync (/etc/corosync/corosync.conf) --"
grep -E 'ring0_addr|nodeid|two_node|crypto_cipher|transport:' /etc/corosync/corosync.conf | sed 's/^ */  /'
echo "-- etat du cluster --"
pcs status | grep -E 'Cluster name|Stack:|Current DC|partition with|nodes configured|instances configured|Online:|OFFLINE:' | sed 's/^/  /'
echo "-- proprietes --"
pcs config show | grep -E 'stonith-enabled|no-quorum-policy|start-failure-is-fatal' | tr -d ' ' | paste -sd' ' - | sed 's/^/  /'
