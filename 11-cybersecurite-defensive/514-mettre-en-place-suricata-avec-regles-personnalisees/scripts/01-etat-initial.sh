#!/bin/bash
# 01-etat-initial.sh — constat avant installation de Suricata.
set -u

echo "==== $(hostname) ===="
echo "date        : $(date -Is)"
. /etc/os-release
echo "système     : $PRETTY_NAME"
echo "noyau       : $(uname -r)"
echo "interface   : $(ip -br a | awk '/ens33/{print $1, $3}')"
echo
echo "-- service suricata --"
systemctl is-active suricata 2>/dev/null || echo "absent"
systemctl is-enabled suricata 2>/dev/null || echo "absent"
echo
echo "-- paquets --"
dpkg-query -W -f='${Package} ${Version}\n' suricata suricata-update nginx 2>/dev/null || echo "aucun"
echo
echo "-- écouteurs 80 / 22 --"
ss -tln | grep -E ':(80|22)\b' || echo "aucun"
echo
echo "-- répertoires Suricata --"
ls -d /etc/suricata /var/log/suricata 2>/dev/null || echo "absents"
echo
echo "-- interfaces du réseau 192.168.99.0/24 --"
ip -4 a show ens33 | grep inet
