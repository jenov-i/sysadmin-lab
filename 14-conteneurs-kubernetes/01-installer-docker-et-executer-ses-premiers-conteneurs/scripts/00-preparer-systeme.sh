#!/bin/bash
# 00 — Etat initial de la VM, nom d'hote et connectivite vers le depot Docker.
set -euo pipefail

echo "=== Etat initial ==="
. /etc/os-release
echo "hote    : $(hostname)"
echo "systeme : $PRETTY_NAME - noyau $(uname -r)"
echo "date    : $(date -Iseconds)"
echo "cpu     : $(nproc) vCPU"
free -m | awk '/^Mem:/ {print "memoire : " $2 " Mio"}'
df -h / | awk 'NR==2 {print "disque / : " $2 " - " $4 " libres"}'

echo
echo "=== Nom d'hote ==="
if [ "$(hostname)" != "srv-docker" ]; then
  hostnamectl set-hostname srv-docker
  sed -i 's/^127\.0\.1\.1.*/127.0.1.1 srv-docker/' /etc/hosts
fi
echo "hote    : $(hostname)"
grep -E '^(127\.0\.1\.1|10\.0\.2\.)' /etc/hosts

echo
echo "=== Reseau ==="
ip -brief address
ip route | head -3

echo
echo "=== Docker deja present ? ==="
command -v docker || echo "docker absent"
dpkg-query -W -f='${Package} ${Version}\n' docker-ce docker.io containerd.io 2>/dev/null || true

echo
echo "=== Acces au depot Docker ==="
curl -fsSI --max-time 15 https://download.docker.com/linux/debian/ | head -3
if command -v gpg >/dev/null 2>&1; then
  curl -fsS --max-time 15 https://download.docker.com/linux/debian/gpg | gpg --show-keys --with-colons 2>/dev/null | awk -F: '/^fpr:/ {print "empreinte cle Docker : " $10; exit}'
else
  echo "gpg absent de la Debian minimale : installe avec gnupg par le script 01"
fi

echo
echo "=== Mise a jour de l'index APT ==="
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
echo "index APT a jour : $(ls /var/lib/apt/lists | wc -l) entrees dans /var/lib/apt/lists"
