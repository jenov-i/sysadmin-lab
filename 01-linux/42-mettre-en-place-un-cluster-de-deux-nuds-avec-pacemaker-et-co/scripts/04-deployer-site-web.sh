#!/bin/bash
# 04 — Déploie la page nginx qui identifie le nœud actif, sans démarrer nginx.
set -euo pipefail

echo "=== Déploiement du site nginx ==="
echo "date : $(date --iso-8601=seconds) — hôte : $(hostname)"

cat > /etc/nginx/sites-available/cluster42 <<'NGINX'
# Site nginx servi derrière l'IP virtuelle du cluster lab42.
# Le nom du nœud actif est interpolé par nginx ($hostname).
server {
    listen 80 default_server;
    listen [::]:80 default_server;
    server_name _;
    server_tokens off;
    default_type text/plain;

    location / {
        return 200 "cluster-lab42 - noeud actif: $hostname - VIP 192.168.99.100\n";
    }

    location /health {
        return 200 "OK $hostname\n";
    }
}
NGINX

rm -f /etc/nginx/sites-enabled/default
ln -sfn /etc/nginx/sites-available/cluster42 /etc/nginx/sites-enabled/cluster42
nginx -t 2>&1
echo
echo "-- site déployé --"
ls -l /etc/nginx/sites-enabled/
echo
echo "-- service nginx (doit rester arrêté avant le cluster) --"
echo "enabled=$(systemctl is-enabled nginx 2>&1) active=$(systemctl is-active nginx 2>&1)"
echo "terminé : $(date --iso-8601=seconds)"
