#!/bin/bash
# ============================================================
# 02 — Installation de MongoDB 7.0 (rapport p. 3–4, parties B.1 à B.5)
# Ajoute la clé GPG et le dépôt officiel pour Ubuntu 22.04 « jammy »,
# installe mongodb-org, active mongod et vérifie le service.
# ============================================================
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Ce script doit être lancé avec sudo." >&2
    exit 1
fi

CONFIG_DIR="$(cd "$(dirname "$0")/../configs" && pwd)"

echo "== Dépendances =="
apt-get install -y gnupg curl

echo "== Clé publique GPG MongoDB 7.0 =="
curl -fsSL https://www.mongodb.org/static/pgp/server-7.0.asc \
    | gpg --dearmor --yes -o /usr/share/keyrings/mongodb-server-7.0.gpg
chmod 644 /usr/share/keyrings/mongodb-server-7.0.gpg

echo "== Dépôt APT =="
install -m 644 "$CONFIG_DIR/mongodb-org-7.0.list" \
    /etc/apt/sources.list.d/mongodb-org-7.0.list

echo "== Installation de mongodb-org =="
apt-get update
apt-get install -y mongodb-org

echo "== Activation du service =="
systemctl start mongod
systemctl daemon-reload
systemctl enable mongod
systemctl --no-pager --full status mongod | head -20

echo "== Vérification du client =="
mongosh --version
