#!/bin/bash
# 02-generer-pki.sh — autorité de certification de labo et certificats rsyslog.
# À exécuter depuis le poste d'administration, pas sur les VM.
# Produit : ca.crt, server.crt/key, client01..03.crt/key
set -euo pipefail

OUT="${1:-/tmp/opencode/rsyslog-pki}"
mkdir -p "$OUT"
cd "$OUT"

# --- Autorité de certification (10 ans, RSA 2048) ---
if [ ! -f ca.crt ]; then
  openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
    -subj "/C=FR/O=Lab Sysadmin/OU=Logs/CN=Lab Logging CA" \
    -keyout ca.key -out ca.crt 2>/dev/null
fi

# --- Certificat serveur : CN log.lab, SAN explicites ---
openssl req -newkey rsa:2048 -sha256 -nodes \
  -subj "/C=FR/O=Lab Sysadmin/OU=Logs/CN=log.lab" \
  -keyout server.key -out server.csr 2>/dev/null
cat > server.ext <<'EOF'
subjectAltName=DNS:log.lab,DNS:lab-linux-02,IP:192.168.99.12
extendedKeyUsage=serverAuth
keyUsage=digitalSignature,keyEncipherment
EOF
openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key -CAcreateserial \
  -days 825 -sha256 -extfile server.ext -out server.crt 2>/dev/null

# --- Un certificat client par machine ---
for n in 01 02 03; do
  openssl req -newkey rsa:2048 -sha256 -nodes \
    -subj "/C=FR/O=Lab Sysadmin/OU=Logs/CN=client${n}.lab" \
    -keyout "client${n}.key" -out "client${n}.csr" 2>/dev/null
  printf 'subjectAltName=DNS:client%s.lab\nextendedKeyUsage=clientAuth\n' "$n" > "client${n}.ext"
  openssl x509 -req -in "client${n}.csr" -CA ca.crt -CAkey ca.key -CAcreateserial \
    -days 825 -sha256 -extfile "client${n}.ext" -out "client${n}.crt" 2>/dev/null
done

# --- Contrôles ---
openssl x509 -in server.crt -noout -subject -issuer -dates -ext subjectAltName
for n in 01 02 03; do
  openssl verify -CAfile ca.crt "client${n}.crt"
done
openssl verify -CAfile ca.crt server.crt

chmod 600 ./*.key
ls -l ca.crt server.crt client01.crt client03.crt
