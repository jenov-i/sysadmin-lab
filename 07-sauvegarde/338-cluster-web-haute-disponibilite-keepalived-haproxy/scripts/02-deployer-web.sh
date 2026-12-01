#!/bin/bash
# 02-deployer-web.sh — installe le site applicatif sur un serveur web.
#
#   sudo bash 02-deployer-web.sh web-01
#
# Le nom passé en argument identifie le serveur dans la page, dans l'en-tête
# X-Serveur et dans la sonde /health utilisée par HAProxy.

set -euo pipefail

NOM="${1:?usage : 02-deployer-web.sh <web-01|web-02>}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOTE="$(hostname -s)"

echo "== Configuration Nginx =="
sed "s|__NOM__|${NOM}|g" "$SCRIPT_DIR/../configs/nginx-cluster.conf" \
    > /etc/nginx/sites-available/cluster
ln -sf /etc/nginx/sites-available/cluster /etc/nginx/sites-enabled/cluster
nginx -t

echo "== Page applicative =="
install -d /var/www/cluster
cat > /var/www/cluster/index.html <<EOF
<!doctype html>
<html lang="fr">
<head>
  <meta charset="utf-8">
  <title>${NOM}</title>
</head>
<body style="font-family: system-ui, sans-serif; margin: 3rem; max-width: 42rem">
  <h1>${NOM}</h1>
  <p>Serveur web du cluster, VM <strong>${HOTE}</strong>.</p>
  <p>Cette page est servie derrière l'adresse virtuelle du cluster ;
     l'en-tête <code>X-Serveur</code> indique quel nœud a répondu.</p>
  <p>Heure de la requête : <span id="t">—</span></p>
  <script>document.getElementById("t").textContent = new Date().toISOString();</script>
</body>
</html>
EOF

echo "== Activation =="
systemctl enable nginx >/dev/null 2>&1
systemctl restart nginx
sleep 1
systemctl is-active nginx
curl -fsS "http://127.0.0.1:8080/health"
