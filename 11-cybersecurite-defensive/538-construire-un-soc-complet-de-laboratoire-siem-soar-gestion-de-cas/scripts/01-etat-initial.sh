#!/bin/bash
# 01-etat-initial.sh — relevé avant déploiement du SOC (lab-linux-02 et lab-linux-03).
set -u

echo "==== état initial SOC $(date -Is) ===="
echo "hôte     : $(hostname)"
. /etc/os-release
echo "système  : $PRETTY_NAME — noyau $(uname -r)"
echo "cpu/ram  : $(nproc) vCPU · $(free -m | awk 'NR==2{print $2}') Mo RAM"
echo "disque   : $(df -h / | awk 'NR==2{print $4" libres / "$2}')"
echo "adresses : $(ip -br a show ens33 2>/dev/null | awk '{print $1, $3}')"

echo
echo "== paquets et outils =="
for p in wazuh-manager wazuh-indexer wazuh-dashboard wazuh-agent docker.io docker-compose-v2 curl jq python3 openssh-server nginx iptables; do
  v=$(dpkg-query -W -f='${Version}' "$p" 2>/dev/null)
  printf '  %-18s %s\n' "$p" "${v:-absent}"
done

echo
echo "== services =="
for s in wazuh-manager wazuh-indexer wazuh-dashboard wazuh-agent docker ssh nginx; do
  printf '  %-18s %s\n' "$s" "$(systemctl is-active "$s" 2>/dev/null || true)"
done

echo
echo "== ports en écoute (TCP) =="
ss -ltn 2>/dev/null | awk 'NR>1 {print "  "$4}' | sort | head -20

echo
echo "== DNS et connectivité =="
resolvectl status 2>/dev/null | awk '/Current DNS Server|DNS Servers/ {print "  " $0}' | head -3
curl -sI --max-time 8 https://packages.wazuh.com/ | head -1 | sed 's/^/  packages.wazuh.com : /'

echo
echo "== répertoire de test FIM =="
ls -ld /opt/soc-demo 2>/dev/null || echo "  /opt/soc-demo absent"
