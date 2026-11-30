#!/bin/bash
# 01 — état de la VM d'audit avant toute installation.
set -euo pipefail

echo "=== Système ==="
. /etc/os-release
printf '  %s — noyau %s\n' "$PRETTY_NAME" "$(uname -r)"
printf '  nom d’hôte : %s\n' "$(hostnamectl --static)"
printf '  démarrée   : %s\n' "$(uptime -s)"

echo
echo "=== Ressources ==="
printf '  CPU    : %s vCPU\n' "$(nproc)"
free -h | awk '/^Mem:/ {print "  RAM    : " $2 " (disponible " $7 ")"}'
df -h / | awk 'NR==2 {print "  disque : " $2 " (libre " $4 ")"}'

echo
echo "=== Réseau ==="
ip -brief addr show ens3 | sed 's/^/  /'
ip route | grep default | sed 's/^/  /'

echo
echo "=== Dépôts et registre ==="
curl -s -o /dev/null -w '  deb.debian.org : HTTP %{http_code}\n' http://deb.debian.org/debian/
# 401 est la réponse normale du registre sans jeton : l’hôte est joignable.
curl -s -o /dev/null -w '  Docker Hub     : HTTP %{http_code}\n' https://registry-1.docker.io/v2/

echo
echo "=== Outils présents ==="
for t in docker curl jq nmap python3; do
    printf '  %-8s %s\n' "$t" "$(command -v "$t" || echo absent)"
done
