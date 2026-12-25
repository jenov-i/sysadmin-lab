#!/usr/bin/env bash
# 03-generer-groupe-ldif.sh — génère un fichier LDIF pour un groupe groupOfNames.
# Inspiré du script « Créer un groupe » du mémoire (p. 34).
# Usage : ./03-generer-groupe-ldif.sh <nom_groupe> <ou> <domaine> [membre_dn ...]
set -euo pipefail

if [[ $# -lt 3 ]]; then
  echo "Usage : $0 <nom_groupe> <ou> <domaine> [membre_dn ...]" >&2
  echo "Exemple : $0 employes users test.local uid=employe1,ou=users,dc=test,dc=local" >&2
  exit 1
fi

GROUP_NAME="$1"
OU_NAME="$2"
DOMAIN="$3"
shift 3

BASE_DN="dc=${DOMAIN//./,dc=}"
LDIF_FILE="group_${GROUP_NAME}.ldif"

{
  echo "dn: cn=${GROUP_NAME},ou=${OU_NAME},${BASE_DN}"
  echo "objectClass: groupOfNames"
  echo "cn: ${GROUP_NAME}"
  if [[ $# -eq 0 ]]; then
    echo "member: "
    echo "# groupOfNames exige au moins un membre : renseigner member avant l'import." >&2
  else
    for DN in "$@"; do
      echo "member: ${DN}"
    done
  fi
} > "${LDIF_FILE}"

echo "Fichier généré : ${LDIF_FILE}"
echo "Import : ldapadd -x -D \"cn=admin,${BASE_DN}\" -W -f ${LDIF_FILE}"
echo "Nettoyage : rm ${LDIF_FILE} après import (le fichier n'est pas un secret mais reste temporaire)."
