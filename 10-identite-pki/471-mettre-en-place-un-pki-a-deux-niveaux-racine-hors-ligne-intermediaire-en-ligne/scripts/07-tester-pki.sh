#!/bin/bash
# 07-tester-pki.sh — vérifie la chaîne, le HTTPS et l'accès mTLS.
#
#   sudo bash 07-tester-pki.sh /tmp/pki-client
#
# Le répertoire attendu contient root.crt (racine), intermediate.crt,
# client.crt et client.key.

set -euo pipefail

SRC="${1:?usage : 07-tester-pki.sh <repertoire-des-fichiers>}"
URL="https://web.lab.local:8443"

echo "== 1. Chaîne de certification =="
openssl verify -CAfile "$SRC/root.crt" -untrusted "$SRC/intermediate.crt" "$SRC/client.crt"
openssl x509 -in "$SRC/client.crt" -noout -subject -issuer -dates

echo
echo "== 2. HTTPS avec la racine de confiance =="
code="$(curl -sS --cacert "$SRC/root.crt" -o /dev/null -w '%{http_code}' "$URL/")"
echo "HTTP $code (attendu 200)"

echo
echo "== 3. HTTPS sans la racine de confiance =="
if curl -sS -o /dev/null "$URL/" 2>/tmp/err-sans-ca; then
    echo "INATTENDU : la connexion a réussi sans CA"
else
    echo "Refus attendu : $(head -1 /tmp/err-sans-ca)"
fi

echo
echo "== 4. mTLS avec le certificat client =="
curl -sS --cacert "$SRC/root.crt" --cert "$SRC/client.crt" --key "$SRC/client.key" "$URL/secure/"
echo

echo "== 5. mTLS sans certificat client =="
code="$(curl -sS --cacert "$SRC/root.crt" -o /dev/null -w '%{http_code}' "$URL/secure/" 2>/dev/null || true)"
echo "HTTP $code (attendu 403)"
