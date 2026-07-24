#!/bin/bash
# 04-installer-certificat-intermediaire.sh — installe le certificat signé.
#
#   sudo bash 04-installer-certificat-intermediaire.sh /tmp/intermediate.crt /tmp/root.crt
#
# Vérifie que le certificat a bien été signé par la racine avant de l'installer.

set -euo pipefail

CERT="${1:?usage : 04-installer-certificat-intermediaire.sh <intermediate.crt> <root.crt>}"
RACINE="${2:?certificat racine requis}"
DIR="/etc/pki/intermediate"

echo "== Vérification de la signature =="
openssl verify -CAfile "$RACINE" "$CERT"

install -m 644 "$CERT" "$DIR/certs/intermediate.crt"
install -m 644 "$RACINE" "$DIR/certs/root.crt"

echo
echo "== Autorité intermédiaire installée =="
openssl x509 -in "$DIR/certs/intermediate.crt" -noout -subject -issuer -dates
openssl x509 -in "$DIR/certs/intermediate.crt" -noout -ext basicConstraints,keyUsage
