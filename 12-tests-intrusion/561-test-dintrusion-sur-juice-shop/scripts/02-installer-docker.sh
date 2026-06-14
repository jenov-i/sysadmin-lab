#!/bin/bash
# 02 — Docker et les outils d’audit HTTP.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

echo "=== Mise à jour des index ==="
apt-get update -qq
echo "  index à jour"

echo
echo "=== Installation ==="
apt-get install -y -qq docker.io jq nmap >/tmp/apt-audit.log 2>&1
echo "  paquets installés (détail : /tmp/apt-audit.log)"

echo
echo "=== Versions ==="
printf '  docker   %s\n' "$(docker --version | awk '{print $3}' | tr -d ,)"
printf '  jq       %s\n' "$(jq --version)"
printf '  nmap     %s\n' "$(nmap --version | awk 'NR==1 {print $3}')"

echo
echo "=== Service Docker ==="
systemctl enable --now docker >/dev/null 2>&1
printf '  docker : %s / %s\n' "$(systemctl is-enabled docker)" "$(systemctl is-active docker)"
docker info --format '  stockage : {{.Driver}} · {{.OperatingSystem}} · {{.NCPU}} CPU' 2>/dev/null
