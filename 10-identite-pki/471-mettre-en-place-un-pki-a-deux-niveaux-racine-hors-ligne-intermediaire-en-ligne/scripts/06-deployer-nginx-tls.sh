#!/bin/bash
# 06-deployer-nginx-tls.sh — installe le service HTTPS et le point mTLS.
#
#   sudo bash 06-deployer-nginx-tls.sh /tmp/pki-deploy
#
# Le répertoire attendu contient : server.key, chain.pem, server.crt,
# intermediate.crt, intermediate.crl.pem, root.crt.

set -euo pipefail

SRC="${1:?usage : 06-deployer-nginx-tls.sh <repertoire-des-fichiers>}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "== Installation des fichiers =="
install -d -m 750 /etc/nginx/pki
install -d -m 755 /var/www/pki-dist
install -m 600 "$SRC/server.key" /etc/nginx/pki/server.key
install -m 644 "$SRC/chain.pem" /etc/nginx/pki/chain.pem
install -m 644 "$SRC/server.crt" /etc/nginx/pki/server.crt
install -m 644 "$SRC/intermediate.crt" /etc/nginx/pki/intermediate.crt
install -m 644 "$SRC/intermediate.crl.pem" /etc/nginx/pki/intermediate.crl.pem
install -m 644 "$SRC/root.crl.pem" /etc/nginx/pki/root.crl.pem
# OpenSSL vérifie toute la chaîne : il lui faut la CRL de l'intermédiaire ET
# celle de la racine (qui a signé l'intermédiaire). Les deux sont concaténées.
cat "$SRC/root.crl.pem" "$SRC/intermediate.crl.pem" > /etc/nginx/pki/ssl_crl.pem
chmod 644 /etc/nginx/pki/ssl_crl.pem
# La vérification de la chaîne cliente a besoin de la racine et de
# l'intermédiaire dans le magasin de confiance (CRL_CHECK_ALL).
cat "$SRC/root.crt" "$SRC/intermediate.crt" > /etc/nginx/pki/client-ca.pem
chmod 644 /etc/nginx/pki/client-ca.pem
install -m 644 "$SRC/root.crt" /etc/nginx/pki/root.crt
install -m 644 "$SRC/intermediate.crl.pem" /var/www/pki-dist/intermediate.crl.pem

echo "== Configuration Nginx =="
install -m 644 "$SCRIPT_DIR/../configs/nginx-pki.conf" /etc/nginx/sites-available/pki
ln -sf /etc/nginx/sites-available/pki /etc/nginx/sites-enabled/pki
nginx -t

echo "== Rechargement =="
systemctl reload nginx
sleep 1
ss -lntp | grep -E ':8443|:8081'
