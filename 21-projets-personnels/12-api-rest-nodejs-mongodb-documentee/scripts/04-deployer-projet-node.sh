#!/bin/bash
# ============================================================
# 04 — Déploiement du projet Node.js mongo_app (rapport p. 4–5, parties D)
# Copie les 6 fichiers extraits du rapport dans ~/mongo_app (ou le dossier
# passé en argument) puis installe les dépendances listées en D.2, y compris
# cors. Le rapport ne montre pas l'installation de Node.js lui-même.
# ============================================================
set -euo pipefail

CONFIG_DIR="$(cd "$(dirname "$0")/../configs" && pwd)"
TARGET_DIR="${1:-$HOME/mongo_app}"

if ! command -v node >/dev/null 2>&1 || ! command -v npm >/dev/null 2>&1; then
    echo "Node.js/npm absents. Version attendue : Node.js v20.20.2." >&2
    exit 1
fi

echo "== Création du dossier $TARGET_DIR =="
mkdir -p "$TARGET_DIR"

echo "== Copie des fichiers du projet =="
for fichier in package.json db.js client.js routes.js server_mongo.js swagger.js; do
    install -m 644 "$CONFIG_DIR/$fichier" "$TARGET_DIR/$fichier"
done
ls -la "$TARGET_DIR"

echo "== Installation des dépendances (commande D.2) =="
cd "$TARGET_DIR"
npm install --save \
    "mongoose@^9.9.1" \
    "express@^5.2.1" \
    "body-parser@^2.3.0" \
    "swagger-autogen@^2.23.7" \
    "swagger-ui-express@^5.0.1" \
    "cors"

echo "== Vérifications =="
node -v
npm -v
cat <<'MSG'

Étapes suivantes :
  1. Vérifier que MongoDB tourne : systemctl status mongod
  2. Générer Swagger et démarrer l'API : bash 05-generer-swagger-et-lancer.sh
MSG
