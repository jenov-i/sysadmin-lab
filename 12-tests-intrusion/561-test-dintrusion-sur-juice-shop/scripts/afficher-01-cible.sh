#!/bin/bash
# Vue 1 — la cible tourne dans un conteneur, isolée dans la VM.
set -uo pipefail
printf '\033[?25l'
echo
echo
B=http://127.0.0.1:3000

echo 'Cible : OWASP Juice Shop, application volontairement vulnérable'
printf 'VM    : %s · %s vCPU · %s de RAM\n' \
    "$(hostnamectl --static)" "$(nproc)" "$(free -h | awk '/^Mem:/ {print $2}')"
echo
docker ps --format '  conteneur : {{.Names}} · {{.Image}}' | cut -c1-86
printf '  version   : %s\n' \
    "$(docker inspect juice --format '{{index .Config.Labels "org.opencontainers.image.version"}}')"
printf '  digest    : %s…\n' \
    "$(docker image inspect bkimminich/juice-shop:latest --format '{{index .RepoDigests 0}}' | cut -d@ -f2 | cut -c1-24)"
echo
printf '  HTTP /       : %s\n' "$(curl -s -o /dev/null -w '%{http_code}' "$B/")"
printf '  HTTP /ftp/   : %s\n' "$(curl -s -o /dev/null -w '%{http_code}' "$B/ftp/")"
printf '  HTTP /robots : %s\n' "$(curl -s -o /dev/null -w '%{http_code}' "$B/robots.txt")"
echo
echo 'Réseau : NAT QEMU 10.0.2.15/24, port 3000 publié dans la VM'
echo 'La cible n’est joignable que depuis l’hôte d’audit, par redirection.'
