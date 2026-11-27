#!/bin/bash
# 06-installer-iris.sh — Docker + DFIR-IRIS v3.0.0 (gestion de cas) sur lab-linux-02.
# Les secrets sont générés localement dans /opt/iris-web/.env (600) et ne sont
# jamais affichés ni versionnés.
set -euo pipefail

echo "== Préparation de DFIR-IRIS v3.0.0 sur $(hostname) ($(date -Is)) =="

echo
echo "== Docker Engine et plugin compose =="
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq docker.io docker-compose-v2 git openssl curl ca-certificates
systemctl enable --now docker
docker --version
docker compose version

echo
echo "== Dépôt iris-web (tag v3.0.0) =="
if [ ! -d /opt/iris-web/.git ]; then
  git clone -q --depth 1 --branch v3.0.0 https://github.com/dfir-iris/iris-web.git /opt/iris-web
fi
cd /opt/iris-web
git describe --tags --always | sed 's/^/  version : /'

if [ ! -f .env ]; then
  cp .env.example .env
  PG_PASS=$(openssl rand -hex 16)
  PG_ADMIN_PASS=$(openssl rand -hex 16)
  SECRET=$(openssl rand -hex 24)
  SALT=$(openssl rand -hex 24)
  ADM_PASS=$(openssl rand -base64 18 | tr -d '/+=' | cut -c1-20)
  ADM_APIKEY=$(openssl rand -hex 32)
  python3 - "$PG_PASS" "$PG_ADMIN_PASS" "$SECRET" "$SALT" "$ADM_PASS" "$ADM_APIKEY" <<'PY'
import re, sys
pg, pgadm, sec, salt, admpass, apikey = sys.argv[1:]
s = open('.env').read()
rep = {
    r'^POSTGRES_PASSWORD=.*$': f'POSTGRES_PASSWORD={pg}',
    r'^POSTGRES_ADMIN_PASSWORD=.*$': f'POSTGRES_ADMIN_PASSWORD={pgadm}',
    r'^IRIS_SECRET_KEY=.*$': f'IRIS_SECRET_KEY={sec}',
    r'^IRIS_SECURITY_PASSWORD_SALT=.*$': f'IRIS_SECURITY_PASSWORD_SALT={salt}',
    r'^IRIS_HOSTNAME=.*$': 'IRIS_HOSTNAME=192.168.99.12',
    r'^INTERFACE_HTTPS_PORT=.*$': 'INTERFACE_HTTPS_PORT=9443',
    r'^#?IRIS_ADM_USERNAME=.*$': 'IRIS_ADM_USERNAME=administrator',
    r'^#?IRIS_ADM_PASSWORD=.*$': f'IRIS_ADM_PASSWORD={admpass}',
    r'^#?IRIS_ADM_EMAIL=.*$': 'IRIS_ADM_EMAIL=admin@lab.local',
    r'^#?IRIS_ADM_API_KEY=.*$': f'IRIS_ADM_API_KEY={apikey}',
    r'^#?IRIS_ALLOW_ORIGIN=.*$': 'IRIS_ALLOW_ORIGIN=https://192.168.99.12:9443',
    r'^#?IRIS_ORGANISATION_NAME=.*$': 'IRIS_ORGANISATION_NAME=Lab SOC 11-538',
}
for pat, line in rep.items():
    if re.search(pat, s, flags=re.M):
        s = re.sub(pat, line, s, flags=re.M)
    else:
        s += '\n' + line + '\n'
open('.env', 'w').write(s)
PY
  chmod 600 .env
  printf '%s\n' "$ADM_PASS" > /root/iris-admin-password.txt
  printf '%s\n' "$ADM_APIKEY" > /root/iris-admin-api-key.txt
  chmod 600 /root/iris-admin-password.txt /root/iris-admin-api-key.txt
  echo "  .env créé, secrets générés (non affichés)"
fi

echo
echo "== Certificat TLS auto-signé pour 192.168.99.12 =="
mkdir -p certificates/web_certificates
if [ ! -f certificates/web_certificates/iris_dev_cert.pem ]; then
  openssl req -x509 -newkey rsa:2048 -sha256 -days 365 -nodes \
    -keyout certificates/web_certificates/iris_dev_key.pem \
    -out certificates/web_certificates/iris_dev_cert.pem \
    -subj "/CN=192.168.99.12" \
    -addext "subjectAltName=IP:192.168.99.12,DNS:localhost,IP:127.0.0.1" >/dev/null 2>&1
  chmod 600 certificates/web_certificates/iris_dev_key.pem
fi
openssl x509 -in certificates/web_certificates/iris_dev_cert.pem -noout -subject -dates | sed 's/^/  /'

echo
echo "== Images Docker IRIS =="
docker compose config --services | tr '\n' ' '; echo
timeout 1500 docker compose pull -q
docker images --format '{{.Repository}}:{{.Tag}} {{.Size}}' | grep -i iris | sed 's/^/  /' || true

echo
echo "== Démarrage de la pile IRIS =="
docker compose up -d
sleep 20
docker compose ps --format 'table {{.Service}}\t{{.Status}}' | sed 's/^/  /'

echo
echo "== Ressources =="
docker stats --no-stream --format '  {{.Name}}  {{.MemUsage}}  {{.CPUPerc}}' 2>/dev/null || true
