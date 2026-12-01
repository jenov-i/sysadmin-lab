#!/bin/bash
# 01-creer-racine-hors-ligne.sh — crée l'autorité racine sur une machine hors ligne.
#
# À exécuter sur un poste qui ne rend aucun service et n'est pas exposé :
#   sudo bash 01-creer-racine-hors-ligne.sh
#
# La clé privée racine ne quitte jamais ce répertoire (700). Seul root.crt est
# ensuite copié vers les machines en service.

set -euo pipefail

ROOT="${PKI_ROOT:-$HOME/pki-offline/root}"
umask 077

install -d -m 700 "$ROOT"

if [ ! -s "$ROOT/root.key" ]; then
    echo "== Génération de la clé racine (RSA 4096) =="
    openssl genrsa -out "$ROOT/root.key" 4096
fi
chmod 600 "$ROOT/root.key"

if [ ! -s "$ROOT/root.crt" ]; then
    echo "== Auto-signature du certificat racine (10 ans) =="
    openssl req -x509 -new -key "$ROOT/root.key" -sha256 -days 3650 \
        -subj "/C=FR/O=Lab Jenovi/CN=Lab Root CA" \
        -addext "basicConstraints=critical,CA:TRUE,pathlen:1" \
        -addext "keyUsage=critical,keyCertSign,cRLSign" \
        -addext "subjectKeyIdentifier=hash" \
        -out "$ROOT/root.crt"
fi
chmod 644 "$ROOT/root.crt"

echo "== Base de l'autorité racine et CRL =="
install -d -m 700 "$ROOT/ca" "$ROOT/ca/newcerts"
[ -f "$ROOT/ca/index.txt" ] || : > "$ROOT/ca/index.txt"
[ -f "$ROOT/ca/serial" ] || echo 1000 > "$ROOT/ca/serial"
[ -f "$ROOT/ca/crlnumber" ] || echo 1000 > "$ROOT/ca/crlnumber"

cat > "$ROOT/ca/openssl.cnf" <<EOF
[ ca ]
default_ca = CA_default

[ CA_default ]
dir             = $ROOT/ca
database        = \$dir/index.txt
new_certs_dir   = \$dir/newcerts
serial          = \$dir/serial
crlnumber       = \$dir/crlnumber
private_key     = $ROOT/root.key
certificate     = $ROOT/root.crt
default_md      = sha256
default_crl_days = 3650
policy          = policy_any

[ policy_any ]
commonName = supplied
EOF

openssl ca -gencrl -config "$ROOT/ca/openssl.cnf" -out "$ROOT/root.crl.pem"
chmod 644 "$ROOT/root.crl.pem"

echo
echo "== Autorité racine =="
openssl x509 -in "$ROOT/root.crt" -noout -subject -issuer -dates
echo
echo "Répertoire : $ROOT"
echo "À copier vers les machines en service : $ROOT/root.crt (uniquement)."
