#!/usr/bin/env bash
# VM graylog : Java 17 puis MongoDB 6.0 (dépôt officiel jammy/mongodb-org/6.0).
set -euo pipefail

sudo apt-get install -y openjdk-17-jre-headless

wget -qO - https://www.mongodb.org/static/pgp/server-6.0.asc | sudo apt-key add -
echo "deb [ arch=amd64,arm64 ] https://repo.mongodb.org/apt/ubuntu jammy/mongodb-org/6.0 multiverse" \
  | sudo tee /etc/apt/sources.list.d/mongodb-org-6.0.list

# Le mémoire télécharge aussi libssl1.1_1.1.1f-1ubuntu2.24_amd64.deb sans montrer
# de commande d'installation : cette étape n'est pas reprise (Ubuntu 22.04 embarque OpenSSL 3).
sudo apt-get update
sudo apt-get install -y mongodb-org

sudo systemctl enable --now mongod
sudo systemctl status --no-pager mongod
