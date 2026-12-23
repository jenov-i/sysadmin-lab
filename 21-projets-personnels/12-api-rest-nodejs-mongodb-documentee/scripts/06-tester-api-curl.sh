#!/bin/bash
# ============================================================
# 06 — Vérification de l'API en ligne de commande (rapport p. 9, G.3)
# Rejoue les deux appels curl documentés. Le POST crée un client de test
# dans la base banque ; utiliser --lecture-seule pour n'exécuter que le GET.
# ============================================================
set -euo pipefail

BASE_URL="${BASE_URL:-http://localhost:3500}"
MODE="${1:-complet}"

echo "== GET /get_clients =="
curl -sS "$BASE_URL/get_clients"
echo

if [[ "$MODE" == "--lecture-seule" ]]; then
    echo "Mode lecture seule : POST ignoré."
    exit 0
fi

echo "== POST /client (client de test Dandou Jenovi, compte 1002) =="
curl -sS -X POST "$BASE_URL/client" \
    -H 'accept: application/json' \
    -H 'Content-Type: application/json' \
    -d '{
    "nom": "Dandou",
    "prenom": "Jenovi",
    "code": "12345",
    "numcompte": "1002",
    "solde": "105000"
}'
echo

echo "== Relecture après création =="
curl -sS "$BASE_URL/get_clients"
echo
