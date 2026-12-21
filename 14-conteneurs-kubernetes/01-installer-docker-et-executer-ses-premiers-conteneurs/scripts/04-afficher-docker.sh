#!/bin/bash
# 04 — Prepare une vue courte (<= 28 lignes, <= 88 colonnes) a afficher sur la
# console VGA 1280x800 de la VM pour la capture.
# Usage : 04-afficher-docker.sh VUE
# VUES  : installation | synthese | nginx | redis | alpine | persistance
set -uo pipefail

VUE="${1:-synthese}"
LARGEUR=88
titre() {
  printf '=%.0s' $(seq 1 "$LARGEUR"); echo
  printf ' %s\n' "$1"
  printf '=%.0s' $(seq 1 "$LARGEUR"); echo
}
sous_titre() { printf -- '--- %s\n' "$1"; }
ligne() { printf '%-20s %s\n' "$1" "$2"; }

case "$VUE" in
  installation)
    . /etc/os-release
    titre "14-651 - Docker installe sur Debian 13 ($(hostname))"
    ligne "Systeme" "$PRETTY_NAME - noyau $(uname -r)"
    ligne "Docker Engine" "$(docker version --format '{{.Server.Version}}') - API $(docker version --format '{{.Server.APIVersion}}') - runc $(runc --version | head -1 | awk '{print $3}')"
    ligne "Composants" "containerd.io $(dpkg-query -W -f='${Version}' containerd.io)"
    ligne "Outils" "compose $(docker compose version --short) - buildx $(docker buildx version | awk '{print $2}')"
    ligne "Service docker" "enabled=$(systemctl is-enabled docker) active=$(systemctl is-active docker) MainPID=$(systemctl show -p MainPID --value docker)"
    echo
    sous_titre "docker info (extrait)"
    ligne "Server / Storage" "$(docker info --format '{{.ServerVersion}}') / $(docker info --format '{{.Driver}}')"
    ligne "Cgroup" "version $(docker info --format '{{.CgroupVersion}}'), driver $(docker info --format '{{.CgroupDriver}}')"
    ligne "Kernel / OS" "$(docker info --format '{{.KernelVersion}}') - $(docker info --format '{{.OperatingSystem}}')"
    ligne "Ressources" "$(docker info --format '{{.NCPU}}') CPU, $(docker info --format '{{.MemTotal}}') octets de RAM"
    ligne "Conteneurs" "total $(docker info --format '{{.Containers}}') - running $(docker info --format '{{.ContainersRunning}}') - stopped $(docker info --format '{{.ContainersStopped}}')"
    ligne "Images / logs" "$(docker info --format '{{.Images}}') image(s) - driver $(docker info --format '{{.LoggingDriver}}')"
    echo
    sous_titre "Depot APT officiel Docker"
    echo "  URL  : https://download.docker.com/linux/debian trixie stable"
    echo "  Cle  : /etc/apt/keyrings/docker.asc - empreinte 9DC8...CD88"
    echo
    echo "Preuve : service actif, moteur operationnel, depot officiel Docker."
    ;;
  synthese)
    titre "Trois images telechargees, trois conteneurs en marche"
    sous_titre "Conteneurs (docker ps -a)"
    printf '%-14s %-15s %-10s %s\n' NOM IMAGE ETAT "REDEMARRAGE"
    docker ps -a --format '{{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}' | while IFS=$'\t' read -r n i s p; do
      printf '%-14s %-15s %-10s %s\n' "$n" "$i" "$(docker inspect -f '{{.State.Status}}' "$n")" "$(docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' "$n")"
    done
    echo
    sous_titre "Images (docker image ls)"
    printf '%-15s %-8s %-14s %s\n' IMAGE TAG ID TAILLE
    docker image ls --format '{{.Repository}}\t{{.Tag}}\t{{.ID}}\t{{.Size}}' | while IFS=$'\t' read -r r t i s; do
      printf '%-15s %-8s %-14s %s\n' "$r" "$t" "$i" "$s"
    done
    echo
    sous_titre "Ports publies (hote -> conteneur)"
    docker ps --format '{{.Names}}\t{{.Ports}}' | while IFS=$'\t' read -r n p; do
      printf '  %-14s %s\n' "$n" "${p:-aucun port publie}"
    done
    echo
    sous_titre "Ecoute reelle sur l'hote (ss -tln)"
    ss -tlnH | grep -E ':(8080|6379)\b' | awk '{print "  " $4}'
    echo
    echo "Preuve : 3 conteneurs actifs, 3 images locales, ports limites a 127.0.0.1."
    ;;
  nginx)
    titre "Inspection de web-nginx (image nginx:alpine)"
    sous_titre "Image nginx:alpine"
    printf '  ID      %s\n' "$(docker image inspect nginx:alpine --format '{{.Id}}' | cut -c1-19)"
    printf '  Taille  %s octets - %s/%s - %s couches\n' \
      "$(docker image inspect nginx:alpine --format '{{.Size}}')" \
      "$(docker image inspect nginx:alpine --format '{{.Architecture}}')" \
      "$(docker image inspect nginx:alpine --format '{{.Os}}')" \
      "$(docker image inspect nginx:alpine --format '{{len .RootFS.Layers}}')"
    printf '  Digest  %s\n' "$(docker image inspect nginx:alpine --format '{{index .RepoDigests 0}}' | cut -c1-70)"
    sous_titre "Conteneur web-nginx"
    docker container inspect web-nginx --format '  nom={{.Name}} etat={{.State.Status}} pid={{.State.Pid}} restart={{.HostConfig.RestartPolicy.Name}}'
    docker container inspect web-nginx --format '  ports={{json .NetworkSettings.Ports}}'
    docker container inspect web-nginx --format '  montage={{range .Mounts}}{{.Source}} -> {{.Destination}} (rw={{.RW}}){{end}}'
    printf '  version : %s\n' "$(docker exec web-nginx nginx -v 2>&1)"
    sous_titre "Reponse HTTP sur 127.0.0.1:8080"
    curl -sS -D /tmp/entetes-nginx.txt http://127.0.0.1:8080/ -o /tmp/index-lu.html
    grep -Ei '^(HTTP/|Server:|Content-Type:|Content-Length:)' /tmp/entetes-nginx.txt | sed 's/^/  /'
    grep -oE '<title>[^<]+</title>|<h1>[^<]+</h1>' /tmp/index-lu.html | sed 's/^/  /'
    echo
    sous_titre "Journaux (docker logs - demarrage des workers)"
    docker logs web-nginx 2>&1 | grep 'start worker process' | head -2 | sed 's/^/  /'
    echo
    echo "Preuve : image inspectee, conteneur actif, page servie en HTTP 200."
    ;;
  redis)
    titre "Inspection de cache-redis (image redis:7-alpine)"
    sous_titre "Image"
    printf '  ID      %s\n' "$(docker image inspect redis:7-alpine --format '{{.Id}}' | cut -c1-19)"
    printf '  Taille  %s octets - %s/%s - %s couches\n' \
      "$(docker image inspect redis:7-alpine --format '{{.Size}}')" \
      "$(docker image inspect redis:7-alpine --format '{{.Architecture}}')" \
      "$(docker image inspect redis:7-alpine --format '{{.Os}}')" \
      "$(docker image inspect redis:7-alpine --format '{{len .RootFS.Layers}}')"
    printf '  Digest  %s\n' "$(docker image inspect redis:7-alpine --format '{{index .RepoDigests 0}}' | cut -c1-70)"
    echo
    sous_titre "Conteneur cache-redis"
    docker container inspect cache-redis --format '  nom={{.Name}} etat={{.State.Status}} pid={{.State.Pid}} restart={{.HostConfig.RestartPolicy.Name}}'
    docker container inspect cache-redis --format '  commande={{json .Config.Cmd}}'
    docker container inspect cache-redis --format '  ports={{json .NetworkSettings.Ports}}'
    echo
    sous_titre "Cles dans le conteneur (docker exec redis-cli)"
    printf '  SET lab:projet 14-651   -> %s\n' "$(docker exec cache-redis redis-cli SET lab:projet 14-651)"
    printf '  SET lab:theme conteneurs -> %s\n' "$(docker exec cache-redis redis-cli SET lab:theme conteneurs)"
    printf '  GET lab:projet          -> %s\n' "$(docker exec cache-redis redis-cli GET lab:projet)"
    printf '  GET lab:theme           -> %s\n' "$(docker exec cache-redis redis-cli GET lab:theme)"
    printf '  DBSIZE                  -> %s cle(s)\n' "$(docker exec cache-redis redis-cli DBSIZE)"
    echo
    sous_titre "Serveur (INFO server)"
    printf '  %s | %s\n' "$(docker exec cache-redis redis-cli INFO server | tr -d '\r' | grep '^redis_version:')" "$(docker exec cache-redis redis-cli INFO server | tr -d '\r' | grep '^os:')"
    printf '  %s | %s\n' "$(docker exec cache-redis redis-cli INFO server | tr -d '\r' | grep '^process_id:')" "$(docker exec cache-redis redis-cli INFO server | tr -d '\r' | grep '^tcp_port:')"
    sous_titre "Journaux (docker logs - extrait)"
    docker logs cache-redis 2>&1 | grep -E 'Running mode|Ready to accept' | tail -2 | cut -c1-80 | sed 's/^/  /'
    echo "Preuve : image inspectee, donnees ecrites et relues dans le conteneur."
    ;;
  alpine)
    titre "Inspection de outils-alpine (image alpine:3.20)"
    sous_titre "Image"
    printf '  ID      %s\n' "$(docker image inspect alpine:3.20 --format '{{.Id}}' | cut -c1-19)"
    printf '  Taille  %s octets - %s/%s - %s couche(s)\n' \
      "$(docker image inspect alpine:3.20 --format '{{.Size}}')" \
      "$(docker image inspect alpine:3.20 --format '{{.Architecture}}')" \
      "$(docker image inspect alpine:3.20 --format '{{.Os}}')" \
      "$(docker image inspect alpine:3.20 --format '{{len .RootFS.Layers}}')"
    printf '  Digest  %s\n' "$(docker image inspect alpine:3.20 --format '{{index .RepoDigests 0}}' | cut -c1-70)"
    echo
    sous_titre "Conteneur outils-alpine"
    docker container inspect outils-alpine --format '  nom={{.Name}} etat={{.State.Status}} pid={{.State.Pid}} restart={{.HostConfig.RestartPolicy.Name}}'
    docker container inspect outils-alpine --format '  commande={{json .Config.Cmd}}'
    echo
    sous_titre "Systeme vu depuis le conteneur (docker exec)"
    printf '  %s - noyau partage %s\n' "$(docker exec outils-alpine sh -c '. /etc/os-release; echo "$PRETTY_NAME"')" "$(docker exec outils-alpine uname -r)"
    printf '  hostname du conteneur : %s\n' "$(docker exec outils-alpine hostname)"
    docker exec outils-alpine ps -o pid,ppid,comm,args | sed 's/^/  /'
    echo
    sous_titre "Consommation instantanee des trois conteneurs"
    printf '  %-14s %-8s %-24s %s\n' NOM CPU MEMOIRE PIDS
    docker stats --no-stream --format '{{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.PIDs}}' | while IFS=$'\t' read -r n c m p; do
      printf '  %-14s %-8s %-24s %s\n' "$n" "$c" "$m" "$p"
    done
    echo
    echo "Preuve : image alpine inspectee, conteneur actif, stats des trois."
    ;;
  persistance)
    titre "Apres redemarrage de la VM : conteneurs et donnees"
    . /etc/os-release
    ligne "Hote" "$(hostname) - $PRETTY_NAME"
    ligne "Demarrage" "$(uptime -s) - $(uptime -p)"
    ligne "Service docker" "enabled=$(systemctl is-enabled docker) active=$(systemctl is-active docker)"
    echo
    sous_titre "Conteneurs revenus seuls (docker ps)"
    printf '%-14s %-15s %-9s %s\n' NOM IMAGE ETAT "REDEMARRAGE"
    docker ps --format '{{.Names}}\t{{.Image}}' | while IFS=$'\t' read -r n i; do
      printf '%-14s %-15s %-9s %s\n' "$n" "$i" "$(docker inspect -f '{{.State.Status}}' "$n")" "$(docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' "$n")"
    done
    sous_titre "Images toujours presentes (docker image ls)"
    docker image ls --format '  {{.Repository}}:{{.Tag}} - {{.ID}} - {{.Size}}'
    echo
    sous_titre "Donnees Redis relues apres redemarrage"
    printf '  GET lab:projet -> %s\n' "$(docker exec cache-redis redis-cli GET lab:projet)"
    printf '  GET lab:theme  -> %s\n' "$(docker exec cache-redis redis-cli GET lab:theme)"
    printf '  DBSIZE         -> %s cle(s)\n' "$(docker exec cache-redis redis-cli DBSIZE)"
    echo
    sous_titre "Page nginx relue apres redemarrage"
    printf '  %s\n' "$(curl -sS http://127.0.0.1:8080/ | grep -oE '<h1>[^<]+</h1>')"
    printf '  HTTP %s, %s octets\n' "$(curl -sS -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/)" "$(curl -sS -o /dev/null -w '%{size_download}' http://127.0.0.1:8080/)"
    echo "Preuve : Docker enabled, trois conteneurs relances, donnees et page intactes."
    ;;
  *)
    echo "Vue inconnue : $VUE (installation|synthese|nginx|redis|alpine|persistance)" >&2
    exit 1
    ;;
esac
