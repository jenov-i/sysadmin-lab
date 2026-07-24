#!/bin/bash
# 03-installer-intermediaire.sh — prépare l'autorité intermédiaire (lab-linux-02).
#
#   sudo bash 03-installer-intermediaire.sh
#
# Crée la base de certification OpenSSL dans /etc/pki/intermediate, la clé
# privée et le CSR. Le CSR est ensuite signé sur la machine hors ligne
# (02-signer-intermediaire.sh), qui ne renvoie que le certificat public.

set -euo pipefail

DIR="/etc/pki/intermediate"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "== Arborescence de l'autorité =="
install -d -m 755 "$DIR" "$DIR/certs" "$DIR/newcerts" "$DIR/crl"
install -d -m 700 "$DIR/private"

[ -f "$DIR/index.txt" ] || : > "$DIR/index.txt"
[ -f "$DIR/serial" ] || echo 1000 > "$DIR/serial"
[ -f "$DIR/crlnumber" ] || echo 1000 > "$DIR/crlnumber"
chmod 600 "$DIR/index.txt" "$DIR/serial" "$DIR/crlnumber"

install -m 644 "$SCRIPT_DIR/../configs/intermediate-openssl.cnf" "$DIR/openssl.cnf"

echo "== Clé privée de l'intermédiaire (RSA 4096, 600) =="
if [ ! -s "$DIR/private/intermediate.key" ]; then
    openssl genrsa -out "$DIR/private/intermediate.key" 4096
fi
chmod 600 "$DIR/private/intermediate.key"

echo "== Demande de certificat (CSR) =="
openssl req -new -sha256 \
    -key "$DIR/private/intermediate.key" \
    -subj "/C=FR/O=Lab Jenovi/CN=Lab Issuing CA" \
    -out "$DIR/intermediate.csr"

echo
echo "CSR à signer hors ligne : $DIR/intermediate.csr"
openssl req -in "$DIR/intermediate.csr" -noout -subject
