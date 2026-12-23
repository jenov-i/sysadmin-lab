#!/usr/bin/env bash
# 02-installer-docker.sh — Docker Engine + plugin Compose (rapport p. 7–9)
# Dépôt officiel Docker (pas le paquet docker.io d'Ubuntu). Aucun secret.
set -euo pipefail

echo "[*] Retrait d'éventuelles versions antérieures :"
sudo apt remove -y docker docker-engine docker.io containerd runc || true

echo "[*] Prérequis et clé GPG du dépôt Docker :"
sudo apt update
sudo apt install -y ca-certificates curl gnupg lsb-release
sudo install -m 0755 -d /etc/apt/keyrings
if [ ! -s /etc/apt/keyrings/docker.gpg ]; then
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
    | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
fi
sudo chmod a+r /etc/apt/keyrings/docker.gpg

echo "[*] Dépôt Docker :"
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

echo "[*] Installation de Docker Engine et du plugin Compose :"
sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io \
  docker-buildx-plugin docker-compose-plugin

echo "[*] Accès utilisateur sans sudo (reconnexion nécessaire) :"
sudo usermod -aG docker "$USER"
echo "    groupe docker ajouté pour $USER ; relancer la session ou : newgrp docker"

echo "[*] Démarrage automatique et vérification :"
sudo systemctl enable docker
sudo systemctl enable containerd
sudo systemctl status docker --no-pager || true
docker --version
docker run hello-world
docker compose version
