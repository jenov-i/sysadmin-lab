#!/bin/bash
# 08-revoquer-certificat.sh — révoque un certificat et régénère la CRL.
#
#   sudo bash 08-revoquer-certificat.sh /etc/pki/intermediate/certs/jenovi.crt
#
# La CRL produite doit être recopiée sur le serveur web puis Nginx rechargé :
#   scp intermediate.crl.pem …:/var/www/pki-dist/
#   ssh … "install -m 644 /var/www/pki-dist/intermediate.crl.pem /etc/nginx/pki/; systemctl reload nginx"

set -euo pipefail

CERT="${1:?usage : 08-revoquer-certificat.sh <certificat>}"
DIR="/etc/pki/intermediate"
CONF="$DIR/openssl.cnf"

echo "== Révocation =="
openssl ca -batch -config "$CONF" -revoke "$CERT"

echo
echo "== Nouvelle liste de révocation =="
openssl ca -gencrl -config "$CONF" -out "$DIR/emis/intermediate.crl.pem"
openssl crl -in "$DIR/emis/intermediate.crl.pem" -noout -lastupdate -nextupdate

echo
echo "== Certificats révoqués =="
openssl crl -in "$DIR/emis/intermediate.crl.pem" -noout -text \
    | grep -A2 -i "Revoked Certificates" || echo "(aucun)"

echo
echo "== Base de l'autorité =="
cut -f1,3,6 "$DIR/index.txt" | sed 's/^/  /'
