#!/bin/bash
# Prépare le serveur Zabbix (srv-zabbix) : identité et interface LAN du lab.
# Réseau : ens3 = accès Internet QEMU (10.0.2.0/24), ens4 = LAN partagé 192.168.56.0/24.
set -euo pipefail
echo "== $(date -Is) — configuration réseau de $(hostname) =="

hostnamectl set-hostname srv-zabbix
sed -i 's/^127\.0\.1\.1.*/127.0.1.1 srv-zabbix.lab.local srv-zabbix/' /etc/hosts

cat > /etc/network/interfaces.d/lan <<'EOF'
auto ens4
iface ens4 inet static
    address 192.168.56.10/24
EOF

ifup ens4 2>/dev/null || true
ip -br address show
echo "Passerelle Internet : $(ip route | awk '/default/ {print $3; exit}')"
echo "Hôte : $(hostname -f)"
