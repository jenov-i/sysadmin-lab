#!/usr/bin/env bash
# 03-construire-lancer-conteneur.sh — image et conteneur LibreOffice/noVNC
# Rapport p. 10–15. Le répertoire de travail contient Dockerfile et start.sh.
set -euo pipefail

PROJET="${PROJET:-$HOME/LibreOffice}"
cd "$PROJET"

echo "[*] Répertoires de travail :"
pwd
ls -l Dockerfile start.sh docker-compose.yml 2>/dev/null || true

echo "[*] Construction de l'image appmetier-libreoffice:1.0 :"
docker build -t appmetier-libreoffice:1.0 .

echo "[*] Lancement du conteneur (variante docker run) :"
docker run -d \
  --name appmetier \
  -p 6080:6080 \
  -p 5900:5900 \
  --shm-size=512m \
  --restart unless-stopped \
  appmetier-libreoffice:1.0

docker ps
echo "[*] Conteneur lancé — URL locale : http://192.168.50.10:6080/vnc.html"

echo "[*] Variante déclarative Docker Compose :"
docker compose up -d --build
docker compose ps
docker compose logs --tail=20
