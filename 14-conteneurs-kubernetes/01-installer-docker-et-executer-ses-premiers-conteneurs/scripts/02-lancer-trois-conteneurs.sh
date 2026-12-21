#!/bin/bash
# 02 — Telecharge trois images officielles et lance trois conteneurs :
#    web-nginx     nginx:alpine      page statique sur 127.0.0.1:8080
#    cache-redis   redis:7-alpine    cache cle/valeur sur 127.0.0.1:6379
#    outils-alpine alpine:3.20      conteneur outillage (sleep infinity)
set -euo pipefail

echo "=== Page servie par nginx ==="
install -d -m 755 /srv/docker-web
cat >/srv/docker-web/index.html <<'EOF'
<!DOCTYPE html>
<html lang="fr">
<head><meta charset="utf-8"><title>Lab Docker 14-651</title></head>
<body>
  <h1>nginx tourne dans un conteneur Docker</h1>
  <p>Page servie par <code>web-nginx</code>, publiee sur 127.0.0.1:8080 par le pont Docker.</p>
  <p>Projet 14-651 : installer Docker et executer ses premiers conteneurs.</p>
</body>
</html>
EOF
ls -l /srv/docker-web/index.html

echo
echo "=== Telechargement des images ==="
for image in nginx:alpine redis:7-alpine alpine:3.20; do
  docker pull "$image" 2>&1 | tail -3
done

echo
echo "=== Lancement des conteneurs ==="
docker run -d \
  --name web-nginx \
  --restart unless-stopped \
  -p 127.0.0.1:8080:80 \
  -v /srv/docker-web:/usr/share/nginx/html:ro \
  nginx:alpine

docker run -d \
  --name cache-redis \
  --restart unless-stopped \
  -p 127.0.0.1:6379:6379 \
  redis:7-alpine redis-server --appendonly yes

docker run -d \
  --name outils-alpine \
  --restart unless-stopped \
  alpine:3.20 sleep infinity

echo
echo "=== Attente de la disponibilite HTTP et Redis ==="
for i in $(seq 1 30); do
  if curl -fsS http://127.0.0.1:8080/ >/dev/null 2>&1; then
    echo "nginx repond apres ${i} tentative(s)"
    break
  fi
  sleep 1
done
for i in $(seq 1 30); do
  if docker exec cache-redis redis-cli ping 2>/dev/null | grep -q PONG; then
    echo "redis repond PONG apres ${i} tentative(s)"
    break
  fi
  sleep 1
done

echo
echo "=== Conteneurs en cours ==="
docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'

echo
echo "=== Images locales ==="
docker image ls --format 'table {{.Repository}}\t{{.Tag}}\t{{.ID}}\t{{.Size}}'
