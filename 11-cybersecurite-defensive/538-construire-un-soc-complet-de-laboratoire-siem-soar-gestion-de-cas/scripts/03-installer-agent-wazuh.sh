#!/bin/bash
# 03-installer-agent-wazuh.sh — agent Wazuh 4.14 sur lab-linux-03 (cible du SOC).
# Enrôlement auprès du manager 192.168.99.12, collecte auth.log et FIM /opt/soc-demo.
set -euo pipefail

MANAGER="192.168.99.12"
AGENT_NAME="$(hostname)"

echo "== Préparation de l'agent Wazuh sur ${AGENT_NAME} ($(date -Is)) =="
apt-get update -qq
apt-get install -y -qq curl gnupg ca-certificates lsb-release

echo
echo "== Dépôt officiel Wazuh 4.x =="
install -d -m 755 /usr/share/keyrings
curl -s https://packages.wazuh.com/key/GPG-KEY-WAZUH \
  | gpg --no-default-keyring --keyring gnupg-ring:/usr/share/keyrings/wazuh.gpg --import
chmod 644 /usr/share/keyrings/wazuh.gpg
echo "deb [signed-by=/usr/share/keyrings/wazuh.gpg] https://packages.wazuh.com/4.x/apt/ stable main" \
  > /etc/apt/sources.list.d/wazuh.list
apt-get update -qq

echo
echo "== Installation de wazuh-agent (rattachement au manager ${MANAGER}) =="
WAZUH_MANAGER="${MANAGER}" WAZUH_AGENT_NAME="${AGENT_NAME}" \
  apt-get install -y -qq wazuh-agent
dpkg-query -W -f='  paquet wazuh-agent : ${Version}\n' wazuh-agent

echo
echo "== Démarrage et activation au boot =="
systemctl daemon-reload
systemctl enable --now wazuh-agent
sleep 3
printf '  service : %s / %s\n' "$(systemctl is-active wazuh-agent)" "$(systemctl is-enabled wazuh-agent)"
grep -E '^<client>|^  <server>|^  </client>|^    <address>|^  <enrollment>' /var/ossec/etc/ossec.conf | head -8 | sed 's/^/  /'

echo
echo "== Dernières lignes du journal agent =="
tail -12 /var/ossec/logs/ossec.log 2>/dev/null | sed 's/^/  /' || true

echo
echo "== Connectivité manager (1514/tcp, 1515/tcp) =="
timeout 3 bash -c "</dev/tcp/${MANAGER}/1514" 2>/dev/null && echo "  1514/tcp joignable" || echo "  1514/tcp injoignable"
timeout 3 bash -c "</dev/tcp/${MANAGER}/1515" 2>/dev/null && echo "  1515/tcp joignable" || echo "  1515/tcp injoignable"
