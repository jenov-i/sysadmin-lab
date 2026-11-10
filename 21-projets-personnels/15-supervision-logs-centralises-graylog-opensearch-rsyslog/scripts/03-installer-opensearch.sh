#!/usr/bin/env bash
# VM graylog : dépôt OpenSearch 2.x et installation du paquet opensearch.
set -euo pipefail

: "${OPENSEARCH_INIT_PASS:?Definir OPENSEARCH_INIT_PASS (mot de passe initial OpenSearch) avant de lancer ce script}"

curl -fsSL https://artifacts.opensearch.org/publickeys/opensearch.pgp \
  | sudo gpg --dearmor --batch --yes -o /usr/share/keyrings/opensearch-keyring

echo "deb [signed-by=/usr/share/keyrings/opensearch-keyring] https://artifacts.opensearch.org/releases/bundle/opensearch/2.x/apt stable main" \
  | sudo tee /etc/apt/sources.list.d/opensearch-2.x.list

sudo apt-get update

# Passage du mot de passe par l'environnement sans l'écrire dans le dépôt.
ENV_VAR=OPENSEARCH_INITIAL_ADMIN_PASSWORD
sudo env "${ENV_VAR}=${OPENSEARCH_INIT_PASS}" apt-get install -y opensearch
