#!/bin/bash
# 05 — Apres redemarrage complet de la VM : le service Docker revient,
# les conteneurs a politique unless-stopped redemarrent et les donnees restent.
set -uo pipefail
. /etc/os-release

echo "=== Apres redemarrage de la VM ==="
echo "hote        : $(hostname) - $PRETTY_NAME"
echo "boot_id     : $(cat /proc/sys/kernel/random/boot_id)"
echo "demarre le  : $(uptime -s)"
echo "uptime      : $(uptime -p)"
echo "docker      : enabled=$(systemctl is-enabled docker) active=$(systemctl is-active docker) MainPID=$(systemctl show -p MainPID --value docker)"

echo
echo "=== Conteneurs revenus seuls ==="
docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'

echo
echo "=== Images toujours presentes ==="
docker image ls --format 'table {{.Repository}}\t{{.Tag}}\t{{.ID}}\t{{.Size}}'

echo
echo "=== Donnees Redis relues apres redemarrage ==="
for cle in lab:projet lab:theme; do
  printf '  GET %-12s -> %s\n' "$cle" "$(docker exec cache-redis redis-cli GET "$cle")"
done
printf '  DBSIZE            -> %s cle(s)\n' "$(docker exec cache-redis redis-cli DBSIZE)"
docker exec cache-redis redis-cli INFO persistence | tr -d '\r' | grep -E '^(aof_enabled|aof_last_bgrewrite_status|aof_current_size|loading):'

echo
echo "=== Page nginx relue apres redemarrage ==="
curl -sS -D /tmp/entetes-apres.txt http://127.0.0.1:8080/ -o /tmp/index-apres.html
grep -Ei '^(HTTP/|Server:|Content-Length:)' /tmp/entetes-apres.txt
grep -oE '<title>[^<]+</title>|<h1>[^<]+</h1>' /tmp/index-apres.html

echo
echo "=== Journaux du conteneur nginx (requete apres redemarrage) ==="
docker logs --tail 2 web-nginx 2>&1 | cut -c1-96

echo
echo "=== Verdict ==="
N="$(docker ps --format '{{.Names}}' | sort | tr '\n' ' ')"
echo "conteneurs actifs : $N"
