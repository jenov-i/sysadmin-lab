#!/bin/bash
# 01 — Installe Docker Engine (Docker CE) depuis le depot officiel Docker
# sur Debian 13 "trixie", puis verifie que le service demarre.
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

echo "=== Etat initial ==="
. /etc/os-release
echo "hote    : $(hostname)"
echo "systeme : $PRETTY_NAME ($VERSION_CODENAME), noyau $(uname -r)"
echo "docker  : $(command -v docker || echo absent)"

echo
echo "=== Prerequis ==="
apt-get update -qq
apt-get install -y -qq ca-certificates curl gnupg >/dev/null
echo "ca-certificates, curl, gnupg installes"

echo
echo "=== Cle GPG du depot Docker ==="
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
gpg --show-keys --with-colons /etc/apt/keyrings/docker.asc | awk -F: '/^fpr:/ {print "empreinte : " $10; exit}'

echo
echo "=== Depot APT Docker ==="
cat >/etc/apt/sources.list.d/docker.list <<'EOF'
deb [arch=amd64 signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian trixie stable
EOF
cat /etc/apt/sources.list.d/docker.list

echo
echo "=== Installation des paquets Docker ==="
apt-get update -qq
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin 2>&1 | tail -8

echo
echo "=== Service docker ==="
systemctl enable --now docker >/dev/null 2>&1 || true
systemctl is-enabled docker
systemctl is-active docker
systemctl show -p MainPID --value docker | awk '{print "MainPID   : " $1}'

echo
echo "=== Versions ==="
docker version
echo
docker compose version
docker buildx version

echo
echo "=== Informations du moteur ==="
docker info --format 'Server Version   : {{.ServerVersion}}'
docker info --format 'Storage Driver   : {{.Driver}}'
docker info --format 'Cgroup Version   : {{.CgroupVersion}}'
docker info --format 'Operating System : {{.OperatingSystem}}'
docker info --format 'Kernel Version   : {{.KernelVersion}}'
docker info --format 'CPUs / RAM       : {{.NCPU}} CPU, {{.MemTotal}} octets'
docker info --format 'Containers       : {{.Containers}} (running {{.ContainersRunning}}, stopped {{.ContainersStopped}})'
docker info --format 'Images           : {{.Images}}'
docker info --format 'Logging Driver   : {{.LoggingDriver}}'
