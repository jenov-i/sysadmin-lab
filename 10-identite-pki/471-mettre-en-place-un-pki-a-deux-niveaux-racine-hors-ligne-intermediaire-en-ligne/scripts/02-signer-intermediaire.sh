#!/bin/bash
# 02-signer-intermediaire.sh — signe le CSR de l'autorité intermédiaire.
#
# À exécuter sur la machine hors ligne, après avoir reçu le CSR :
#   sudo bash 02-signer-intermediaire.sh chemin/vers/intermediate.csr
#
# Contraintes imposées : CA:TRUE avec pathlen:0 — l'intermédiaire peut signer
# des certificats finaux, mais aucune sous-autorité.

set -euo pipefail

CSR="${1:?usage : 02-signer-intermediaire.sh <intermediate.csr>}"
ROOT="${PKI_ROOT:-$HOME/pki-offline/root}"
SORTIE="${2:-$ROOT/intermediate.crt}"

if [ ! -s "$ROOT/root.key" ] || [ ! -s "$ROOT/root.crt" ]; then
    echo "Autorité racine absente : lancez 01-creer-racine-hors-ligne.sh" >&2
    exit 1
fi

EXT="$(mktemp)"
trap 'rm -f "$EXT"' EXIT
cat > "$EXT" <<'EOF'
basicConstraints=critical,CA:TRUE,pathlen:0
keyUsage=critical,keyCertSign,cRLSign
subjectKeyIdentifier=hash
authorityKeyIdentifier=keyid,issuer
EOF

echo "== Signature du certificat intermédiaire (5 ans) =="
openssl x509 -req -in "$CSR" \
    -CA "$ROOT/root.crt" -CAkey "$ROOT/root.key" -CAcreateserial \
    -days 1825 -sha256 -extfile "$EXT" -out "$SORTIE"

echo
echo "== Vérification de la chaîne =="
openssl verify -CAfile "$ROOT/root.crt" "$SORTIE"

echo
echo "== Contenu du certificat émis =="
openssl x509 -in "$SORTIE" -noout -subject -issuer -dates
openssl x509 -in "$SORTIE" -noout -ext basicConstraints,keyUsage

echo
echo "Certificat à rapporter sur la machine intermédiaire : $SORTIE"
