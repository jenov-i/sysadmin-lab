#!/bin/bash
# ============================================================
# 05 — Génération Swagger et lancement de l'API (rapport p. 8, partie F.2)
# Rejoue « node swagger.js » puis « node server_mongo.js ».
# Le rapport lance le serveur avec sudo ; le port 3500 n'étant pas
# privilégié, ce script utilise l'utilisateur courant.
# ============================================================
set -euo pipefail

TARGET_DIR="${1:-$HOME/mongo_app}"
cd "$TARGET_DIR"

if [[ ! -f swagger.js || ! -f server_mongo.js ]]; then
    echo "Fichiers swagger.js/server_mongo.js absents de $TARGET_DIR." >&2
    exit 1
fi

echo "== Génération de swagger_output.json =="
node swagger.js
test -s swagger_output.json || {
    echo "swagger_output.json n'a pas été généré." >&2
    exit 1
}

echo "== Démarrage de l'API sur le port 3500 =="
echo "Documentation attendue : http://192.168.50.20:3500/doc"
echo "Arrêt : Ctrl+C"
exec node server_mongo.js
