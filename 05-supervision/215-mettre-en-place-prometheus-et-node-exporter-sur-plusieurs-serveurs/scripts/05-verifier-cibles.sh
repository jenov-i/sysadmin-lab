#!/bin/bash
# 05-verifier-cibles.sh — état de la collecte, exécuté sur lab-linux-02.
set -u

echo "==== vérification des cibles $(date -Is) ===="
echo "== cibles et santé =="
curl -s http://127.0.0.1:9090/api/v1/targets \
  | jq -r '.data.activeTargets[] | "\(.labels.job)\t\(.labels.hostname // "-")\t\(.scrapeUrl)\t\(.health)\t\(.lastError // "")"'

echo
echo "== nombre de cibles UP =="
curl -s http://127.0.0.1:9090/api/v1/query?query=up \
  | jq -r '.data.result[] | "\(.metric.job)/\(.metric.hostname // "-") = \(.value[1])"'

echo
echo "== séries collectées par hôte (node_uname_info) =="
curl -s 'http://127.0.0.1:9090/api/v1/query?query=node_uname_info' \
  | jq -r '.data.result[] | "\(.metric.hostname) -> \(.metric.nodename) (\(.metric.release))"'

echo
echo "== règles chargées =="
curl -s http://127.0.0.1:9090/api/v1/rules \
  | jq -r '.data.groups[].rules[] | "\(.name) [\(.state)] \(.health)"'

echo
echo "== alertes actives =="
curl -s http://127.0.0.1:9090/api/v1/alerts \
  | jq -r '.data.alerts[]? | "\(.labels.alertname) \(.labels.hostname) \(.state)"' \
  || echo "aucune alerte"

echo
echo "== alertmanager =="
curl -s http://127.0.0.1:9093/api/v2/status | jq -r '.cluster.status, .versionInfo.version'
