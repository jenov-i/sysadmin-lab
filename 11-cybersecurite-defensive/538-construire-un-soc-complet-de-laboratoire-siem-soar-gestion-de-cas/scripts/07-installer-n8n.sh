#!/bin/bash
# 07-installer-n8n.sh — n8n 2.50.23 (SOAR) en conteneur Docker sur lab-linux-02.
# Le webhook /webhook/soc-alert reçoit les alertes Wazuh (niveau >= 10),
# crée l'alerte dans DFIR-IRIS et escalade en cas pour les niveau >= 12.
set -euo pipefail

N8N_IMAGE="n8nio/n8n:2.50.23"
WORKFLOW_SRC="${1:-/tmp/soc-n8n-workflow.json}"

echo "== Préparation de n8n (SOAR) sur $(hostname) ($(date -Is)) =="

if ! command -v docker >/dev/null 2>&1; then
  echo "ERREUR : Docker est requis (installé par 06-installer-iris.sh)" >&2
  exit 1
fi
if [ ! -f /root/iris-admin-api-key.txt ]; then
  echo "ERREUR : /root/iris-admin-api-key.txt absent (lancer 06-installer-iris.sh d'abord)" >&2
  exit 1
fi
if [ ! -f "$WORKFLOW_SRC" ]; then
  echo "ERREUR : workflow introuvable : $WORKFLOW_SRC" >&2
  exit 1
fi

echo
echo "== Image n8n =="
docker pull -q "$N8N_IMAGE"
docker images --format '{{.Repository}}:{{.Tag}} {{.Size}}' | grep n8nio/n8n | sed 's/^/  /'

echo
echo "== Variables d'environnement (secret IRIS injecté depuis /root, fichier 600) =="
mkdir -p /opt/n8n/data
# Le conteneur n8n tourne en utilisateur node (uid/gid 1000).
chown -R 1000:1000 /opt/n8n/data
chmod 700 /opt/n8n/data
cat > /root/n8n.env <<'ENV'
TZ=Europe/Paris
GENERIC_TIMEZONE=Europe/Paris
N8N_PORT=5678
N8N_SECURE_COOKIE=false
N8N_BLOCK_ENV_ACCESS_IN_NODE=false
N8N_DIAGNOSTICS_ENABLED=false
N8N_VERSION_NOTIFICATIONS_ENABLED=false
N8N_ENFORCE_SETTINGS_FILE_PERMISSIONS=true
EXECUTIONS_DATA_PRUNE=true
EXECUTIONS_DATA_MAX_AGE=168
EXECUTIONS_DATA_PRUNE_MAX_COUNT=500
IRIS_BASE_URL=https://192.168.99.12:9443
ENV
printf 'IRIS_API_KEY=%s\n' "$(cat /root/iris-admin-api-key.txt)" >> /root/n8n.env
chmod 600 /root/n8n.env

echo
echo "== Démarrage du conteneur n8n =="
docker rm -f n8n >/dev/null 2>&1 || true
docker run -d --name n8n --restart unless-stopped \
  --env-file /root/n8n.env \
  -p 5678:5678 \
  -v /opt/n8n/data:/home/node/.n8n \
  "$N8N_IMAGE" >/dev/null

for i in $(seq 1 60); do
  if curl -fsS http://127.0.0.1:5678/healthz >/dev/null 2>&1; then
    break
  fi
  sleep 2
done
docker ps --filter name=n8n --format '  {{.Names}}  {{.Status}}  {{.Ports}}'
curl -fsS http://127.0.0.1:5678/healthz && echo

echo
echo "== Import et activation du workflow SOC =="
docker cp "$WORKFLOW_SRC" n8n:/tmp/soc-workflow.json
docker exec n8n n8n import:workflow --input=/tmp/soc-workflow.json 2>&1 \
  | grep -v -E 'license SDK|Encryption key' | sed 's/^/  /' || true

WF_ID=$(docker exec n8n n8n list:workflow --onlyId 2>/dev/null | grep -v 'license SDK' | head -1 | tr -d ' \r')
if [ -z "$WF_ID" ]; then
  echo "ERREUR : identifiant du workflow introuvable" >&2
  exit 1
fi
echo "  workflow : $WF_ID"
docker exec n8n n8n publish:workflow --id="$WF_ID" 2>&1 \
  | grep -v -E 'license SDK|Encryption key' | sed 's/^/  /' || true

echo
echo "== Redémarrage pour appliquer le workflow publié =="
docker restart n8n >/dev/null
for i in $(seq 1 60); do
  if curl -fsS http://127.0.0.1:5678/healthz >/dev/null 2>&1; then
    break
  fi
  sleep 2
done
sleep 3

echo
echo "== Workflows enregistrés (actif = oui) =="
docker exec n8n n8n list:workflow 2>&1 | grep -v -E 'license SDK|Encryption key' | sed 's/^/  /' || true
docker exec n8n n8n list:workflow --active=true --onlyId 2>&1 | grep -v -E 'license SDK|Encryption key' | sed 's/^/  actif : /' || true
echo "  webhook : POST http://192.168.99.12:5678/webhook/soc-alert"

echo
echo "== Ressources =="
docker stats --no-stream --format '  {{.Name}}  {{.MemUsage}}  {{.CPUPerc}}' 2>/dev/null || true
free -m | head -2 | sed 's/^/  /'
df -h / | tail -1 | sed 's/^/  /'
