#!/usr/bin/env bash
# VM graylog-srv : dépôt OpenSearch 2.x et installation du paquet opensearch.
# Source : mémoire ESGAE 2025-2026, page 32. Le mot de passe initial OpenSearch est
# fourni par l'environnement et n'est jamais écrit dans le dépôt.
set -euo pipefail

: "${OPENSEARCH_INIT_PASS:?Definir OPENSEARCH_INIT_PASS (mot de passe initial OpenSearch) avant execution}"

curl -fsSL https://artifacts.opensearch.org/publickeys/opensearch.pgp \
  | sudo gpg --dearmor --batch --yes -o /usr/share/keyrings/opensearch-keyring

echo "deb [signed-by=/usr/share/keyrings/opensearch-keyring] https://artifacts.opensearch.org/releases/bundle/opensearch/2.x/apt stable main" \
  | sudo tee /etc/apt/sources.list.d/opensearch-2.x.list

sudo apt-get update

# Passage du mot de passe par l'environnement, sans valeur en clair dans le script.
ENV_VAR=OPENSEARCH_INITIAL_ADMIN_PASSWORD
sudo env "${ENV_VAR}=${OPENSEARCH_INIT_PASS}" apt-get install -y opensearch
