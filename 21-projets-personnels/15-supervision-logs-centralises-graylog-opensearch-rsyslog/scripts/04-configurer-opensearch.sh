#!/usr/bin/env bash
# VM graylog : opensearch.yml, heap JVM 4 Go, puis démarrage du service.
set -euo pipefail

sudo cp -n /etc/opensearch/opensearch.yml /etc/opensearch/opensearch.yml.orig 2>/dev/null || true
sudo tee /etc/opensearch/opensearch.yml >/dev/null <<'YAML'
cluster.name: graylog
node.name: ${HOSTNAME}
network.host: 127.0.0.1
discovery.type: single-node
action.auto_create_index: false
plugins.security.disabled: true
YAML

if ! grep -qx -- '-Xms4g' /etc/opensearch/jvm.options; then
  printf '\n-Xms4g\n-Xmx4g\n' | sudo tee -a /etc/opensearch/jvm.options >/dev/null
fi

sudo systemctl daemon-reload
sudo systemctl enable opensearch
sudo systemctl restart opensearch
sudo systemctl status --no-pager opensearch
