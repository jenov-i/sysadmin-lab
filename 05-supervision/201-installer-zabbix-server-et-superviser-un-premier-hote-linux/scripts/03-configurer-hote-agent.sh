#!/bin/bash
# Prépare l'hôte supervisé (hote-zabbix) : identité, LAN et agent Zabbix 7.0.
# L'agent écoute sur 10050 et répond au serveur Zabbix 192.168.56.10.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

echo "== $(date -Is) — configuration réseau de $(hostname) =="
hostnamectl set-hostname hote-zabbix
sed -i 's/^127\.0\.1\.1.*/127.0.1.1 hote-zabbix.lab.local hote-zabbix/' /etc/hosts
cat > /etc/network/interfaces.d/lan <<'EOF'
auto ens4
iface ens4 inet static
    address 192.168.56.20/24
EOF
ifup ens4 2>/dev/null || true
ip -br address show
echo "Test de jointure vers le serveur :"
ping -c 2 -W 2 192.168.56.10

echo "== Installation de l'agent Zabbix =="
apt-get update -qq
apt-get install -y -qq zabbix-agent >/dev/null
dpkg-query -W -f='  ${Package} ${Version}\n' zabbix-agent

echo "== Configuration de l'agent =="
cp -n /etc/zabbix/zabbix_agentd.conf /etc/zabbix/zabbix_agentd.conf.orig || true
CONF=/etc/zabbix/zabbix_agentd.conf
sed -i '/^Server=/d; /^ServerActive=/d; /^Hostname=/d' "$CONF"
cat >> "$CONF" <<'EOF'
Server=192.168.56.10
ServerActive=192.168.56.10
Hostname=hote-zabbix
EOF
grep -E '^(Server|ServerActive|Hostname)=' "$CONF"

systemctl enable zabbix-agent
systemctl restart zabbix-agent
sleep 1
echo "Service : $(systemctl is-active zabbix-agent)"
ss -ltn | grep ':10050' || true
zabbix_agentd -V | head -2
echo "OS : $(. /etc/os-release; echo "$PRETTY_NAME") — noyau $(uname -r) — $(nproc) vCPU"
