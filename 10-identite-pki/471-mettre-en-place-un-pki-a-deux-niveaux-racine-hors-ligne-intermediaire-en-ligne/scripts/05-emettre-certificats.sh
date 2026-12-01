#!/bin/bash
# 05-emettre-certificats.sh — émet les certificats serveur et client.
#
#   sudo bash 05-emettre-certificats.sh
#
# Émet :
#   - web.lab.local (SAN DNS + IP 192.168.99.13, serverAuth)
#   - jenovi (clientAuth)
# puis construit la chaîne et la liste de révocation (CRL).

set -euo pipefail

DIR="/etc/pki/intermediate"
CONF="$DIR/openssl.cnf"
OUT="$DIR/emis"
install -d -m 755 "$OUT"

echo "== Certificat serveur web.lab.local =="
openssl genrsa -out "$OUT/web.lab.local.key" 3072
chmod 600 "$OUT/web.lab.local.key"
openssl req -new -sha256 -key "$OUT/web.lab.local.key" \
    -subj "/C=FR/O=Lab Jenovi/CN=web.lab.local" \
    -out "$OUT/web.lab.local.csr"
openssl ca -batch -config "$CONF" -extensions server_ext -days 825 \
    -in "$OUT/web.lab.local.csr" \
    -out "$DIR/certs/web.lab.local.crt" -notext

echo
echo "== Certificat client jenovi =="
openssl genrsa -out "$OUT/jenovi.key" 3072
chmod 600 "$OUT/jenovi.key"
openssl req -new -sha256 -key "$OUT/jenovi.key" \
    -subj "/C=FR/O=Lab Jenovi/CN=jenovi/emailAddress=jenovi@lab.local" \
    -out "$OUT/jenovi.csr"
openssl ca -batch -config "$CONF" -extensions client_ext -days 825 \
    -in "$OUT/jenovi.csr" \
    -out "$DIR/certs/jenovi.crt" -notext

echo
echo "== Chaîne serveur (certificat + intermédiaire) =="
cat "$DIR/certs/web.lab.local.crt" "$DIR/certs/intermediate.crt" > "$OUT/chain.pem"

echo "== Liste de révocation =="
openssl ca -gencrl -config "$CONF" -out "$OUT/intermediate.crl.pem"

echo
echo "== Vérifications =="
openssl verify -CAfile "$DIR/certs/root.crt" \
    -untrusted "$DIR/certs/intermediate.crt" \
    "$DIR/certs/web.lab.local.crt" "$DIR/certs/jenovi.crt"

for c in web.lab.local jenovi; do
    echo "--- $c ---"
    openssl x509 -in "$DIR/certs/$c.crt" -noout -subject -issuer -dates
    openssl x509 -in "$DIR/certs/$c.crt" -noout -ext extendedKeyUsage
done

echo
echo "Fichiers à déployer vers lab-linux-03 (nginx) et lab-linux-04 (client) :"
echo "  $DIR/certs/web.lab.local.crt  $OUT/web.lab.local.key  $OUT/chain.pem"
echo "  $DIR/certs/jenovi.crt         $OUT/jenovi.key"
echo "  $DIR/certs/root.crt           $OUT/intermediate.crl.pem"
