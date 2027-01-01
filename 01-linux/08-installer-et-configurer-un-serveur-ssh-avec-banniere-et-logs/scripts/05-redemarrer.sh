#!/bin/bash
# 05 — Redémarre la VM pour vérifier la persistance de la configuration.
set -uo pipefail
echo "=== Avant redémarrage ==="
echo "date      : $(date --iso-8601=seconds)"
echo "démarrage : $(uptime -s)"
echo "uptime    : $(uptime -p)"
echo "services  : ssh $(systemctl is-active ssh) · rsyslog $(systemctl is-active rsyslog)"
echo "journal   : $(wc -l < /var/log/ssh/sshd.log) lignes — $(stat -c%s /var/log/ssh/sshd.log) octets"
echo
echo "redémarrage demandé à $(date --iso-8601=seconds)"
sync
systemctl reboot --no-block
sleep 1
