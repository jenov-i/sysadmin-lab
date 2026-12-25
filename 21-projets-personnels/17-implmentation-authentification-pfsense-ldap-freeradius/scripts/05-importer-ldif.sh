#!/usr/bin/env bash
# 05-importer-ldif.sh — importe un fichier LDIF dans l'annuaire OpenLDAP.
# Le mot de passe administrateur est demandé interactivement par ldapadd (-W).
# Usage : ./05-importer-ldif.sh <fichier.ldif>
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "Usage : $0 <fichier.ldif>" >&2
  exit 1
fi

LDIF_FILE="$1"
LDAP_BASE_DN="${LDAP_BASE_DN:-dc=test,dc=local}"
LDAP_ADMIN_DN="${LDAP_ADMIN_DN:-cn=admin,${LDAP_BASE_DN}}"

if [[ ! -f "${LDIF_FILE}" ]]; then
  echo "Fichier introuvable : ${LDIF_FILE}" >&2
  exit 1
fi

ldapadd -x -D "${LDAP_ADMIN_DN}" -W -f "${LDIF_FILE}"
echo "Import terminé : ${LDIF_FILE}"
