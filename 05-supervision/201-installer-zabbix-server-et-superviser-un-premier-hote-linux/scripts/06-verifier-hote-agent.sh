#!/bin/bash
# Vérifie l'agent Zabbix côté hôte supervisé (hote-zabbix).
set -euo pipefail
echo "== $(date -Is) — vérification de l'hôte supervisé =="
echo "Hôte : $(hostname -f)"
echo "Adresses : $(ip -br address show ens4 | sed 's/  */ /g')"
echo "Agent : $(systemctl is-active zabbix-agent) — $(zabbix_agentd -V | head -1)"
echo "Écoute :"
ss -ltn | grep ':10050' | sed 's/^/  /'
echo "Paramètres actifs :"
grep -E '^(Server|ServerActive|Hostname)=' /etc/zabbix/zabbix_agentd.conf | sed 's/^/  /'
echo "Système : $(. /etc/os-release; echo "$PRETTY_NAME") — noyau $(uname -r) — $(nproc) vCPU"
echo "Mémoire : $(free -h | awk '/^Mem:/ {print $2 " totale, " $7 " disponible"}')"
echo "Racine : $(df -h / | awk 'NR==2 {print $2 " dont " $4 " libres (" $5 " utilisé)"}')"
echo "Charge : $(cut -d' ' -f1-3 /proc/loadavg)"
echo "Uptime : $(uptime -p)"
