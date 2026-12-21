#!/bin/bash
# 03 — Inspecte les trois images et les trois conteneurs : identite, taille,
# couches, etat, ports, journaux, donnees et consommation.
set -uo pipefail

echo "=== Vue d'ensemble : conteneurs et images ==="
docker ps -a --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
echo
docker image ls --format 'table {{.Repository}}\t{{.Tag}}\t{{.ID}}\t{{.Size}}'
echo
echo "--- Espace disque Docker ---"
docker system df

echo
echo "=== Images : identite, taille, couches ==="
for image in nginx:alpine redis:7-alpine alpine:3.20; do
  echo "--- $image ---"
  docker image inspect "$image" --format \
    'id={{.Id}} taille={{.Size}} os={{.Os}} arch={{.Architecture}} couches={{len .RootFS.Layers}} creee={{.Created}}'
  docker image inspect "$image" --format 'digest={{index .RepoDigests 0}}'
done

echo
echo "=== Conteneur web-nginx ==="
docker container inspect web-nginx --format \
  'nom={{.Name}} image={{.Config.Image}} etat={{.State.Status}} pid={{.State.Pid}} redemarrage={{.HostConfig.RestartPolicy.Name}}'
docker container inspect web-nginx --format 'ports={{json .NetworkSettings.Ports}}'
docker container inspect web-nginx --format 'montage={{range .Mounts}}{{.Source}} -> {{.Destination}} ({{.RW}}){{end}}'
echo "--- version nginx dans le conteneur ---"
docker exec web-nginx nginx -v 2>&1
echo "--- reponse HTTP sur 127.0.0.1:8080 ---"
curl -sS -D - http://127.0.0.1:8080/ -o /tmp/index-lu.html | grep -Ei '^(HTTP/|Server:|Content-Type:|Content-Length:)'
grep -oE '<title>[^<]+</title>|<h1>[^<]+</h1>' /tmp/index-lu.html
echo "--- journaux web-nginx ---"
docker logs --tail 4 web-nginx 2>&1

echo
echo "=== Conteneur cache-redis ==="
docker container inspect cache-redis --format \
  'nom={{.Name}} image={{.Config.Image}} etat={{.State.Status}} pid={{.State.Pid}} redemarrage={{.HostConfig.RestartPolicy.Name}}'
docker container inspect cache-redis --format 'ports={{json .NetworkSettings.Ports}}'
docker container inspect cache-redis --format 'commande={{json .Config.Cmd}}'
echo "--- ecriture et lecture d'une cle ---"
docker exec cache-redis redis-cli SET lab:projet "14-651" 
docker exec cache-redis redis-cli SET lab:theme "conteneurs"
docker exec cache-redis redis-cli GET lab:projet
docker exec cache-redis redis-cli GET lab:theme
docker exec cache-redis redis-cli DBSIZE
echo "--- serveur redis ---"
docker exec cache-redis redis-cli INFO server | grep -E '^(redis_version|os|process_id|tcp_port|uptime_in_seconds):'
echo "--- journaux cache-redis ---"
docker logs --tail 5 cache-redis 2>&1

echo
echo "=== Conteneur outils-alpine ==="
docker container inspect outils-alpine --format \
  'nom={{.Name}} image={{.Config.Image}} etat={{.State.Status}} pid={{.State.Pid}} redemarrage={{.HostConfig.RestartPolicy.Name}}'
docker container inspect outils-alpine --format 'commande={{json .Config.Cmd}}'
echo "--- systeme dans le conteneur ---"
docker exec outils-alpine cat /etc/os-release | grep -E '^(PRETTY_NAME|VERSION_ID)='
docker exec outils-alpine uname -r
echo "--- processus du conteneur ---"
docker exec outils-alpine ps -o pid,ppid,comm,args

echo
echo "=== Consommation instantanee des trois conteneurs ==="
docker stats --no-stream --format 'table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.NetIO}}\t{{.PIDs}}'

echo
echo "=== Reseau et processus ==="
docker network ls
docker top web-nginx -eo pid,comm,args | head -4
echo "--- ports en ecoute sur l'hote ---"
ss -tlnp | grep -E ':(8080|6379|2375|2376)\b' || true
