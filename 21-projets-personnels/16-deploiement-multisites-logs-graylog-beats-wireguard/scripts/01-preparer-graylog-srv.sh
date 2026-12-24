#!/usr/bin/env bash
# VM graylog-srv (Ubuntu Server 22.04) : mises à jour, dépendances, Java 17 et MongoDB 6.0.
# Source : mémoire ESGAE 2025-2026, pages 30-31 (figure 4).
set -euo pipefail

sudo apt-get update
sudo apt-get -y upgrade
sudo apt-get install -y curl lsb-release ca-certificates gnupg2 pwgen
sudo apt-get install -y openjdk-17-jre-headless

# Dépôt officiel MongoDB 6.0 pour Ubuntu 22.04 (jammy). apt-key est déprécié mais
# c'est la commande du mémoire ; l'avertissement correspondant est visible dans la source.
wget -qO - https://www.mongodb.org/static/pgp/server-6.0.asc | sudo apt-key add -
echo "deb [ arch=amd64,arm64 ] https://repo.mongodb.org/apt/ubuntu jammy/mongodb-org/6.0 multiverse" \
  | sudo tee /etc/apt/sources.list.d/mongodb-org-6.0.list

# Le mémoire télécharge aussi libssl1.1_1.1.1f-1ubuntu2.24_amd64.deb sans montrer de
# commande d'installation : cette étape n'est pas reprise (Ubuntu 22.04 fournit OpenSSL 3).
sudo apt-get update
sudo apt-get install -y mongodb-org

sudo systemctl enable --now mongod
sudo systemctl status --no-pager mongod
