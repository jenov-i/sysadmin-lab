#!/usr/bin/env bash
# 10-tester-radtest.sh — teste l'authentification RADIUS/LDAP avec radtest.
# Usage :
#   ./10-tester-radtest.sh <utilisateur> [serveur] [port_nas]
# Le mot de passe LDAP et le secret partagé du client de test sont demandés
# interactivement s'ils ne sont pas fournis par les variables d'environnement
# RADTEST_PASSWORD et RADTEST_SECRET.
set -euo pipefail

LDAP_USER="${1:-}"
RADIUS_SERVER="${2:-127.0.0.1}"
NAS_PORT="${3:-0}"

if [[ -z "${LDAP_USER}" ]]; then
  echo "Usage : $0 <utilisateur> [serveur] [port_nas]" >&2
  exit 1
fi

if [[ -z "${RADTEST_PASSWORD:-}" ]]; then
  read -r -s -p "Mot de passe LDAP de ${LDAP_USER} : " RADTEST_PASSWORD
  echo
fi

if [[ -z "${RADTEST_SECRET:-}" ]]; then
  read -r -s -p "Secret partagé du client RADIUS de test : " RADTEST_SECRET
  echo
fi

# Le mot de passe et le secret sont passés en arguments à radtest ; ils
# n'apparaissent pas dans un fichier du dépôt.
radtest "${LDAP_USER}" "${RADTEST_PASSWORD}" "${RADIUS_SERVER}" "${NAS_PORT}" "${RADTEST_SECRET}"
