#!/usr/bin/env bash
# 02-initialiser-annuaire-ldap.sh — initialise la base OpenLDAP et la structure de base.
# Le mot de passe administrateur LDAP est saisi interactivement et n'est jamais
# stocké dans le script ni dans un fichier du dépôt.
set -euo pipefail

LDAP_BASE_DN="${LDAP_BASE_DN:-dc=test,dc=local}"
LDAP_ADMIN_DN="${LDAP_ADMIN_DN:-cn=admin,${LDAP_BASE_DN}}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${CONFIG_DIR:-${SCRIPT_DIR}/../configs}"

if [[ ${EUID} -ne 0 ]]; then
  echo "Exécuter ce script avec sudo." >&2
  exit 1
fi

echo "=== 1. Configuration interactive de slapd ==="
echo "Réponses attendues : domaine test.local ; base ${LDAP_BASE_DN} ; choisir un mot de passe admin robuste."
dpkg-reconfigure slapd

echo "=== 2. Import de l'unité organisationnelle ou=users ==="
ldapadd -x -D "${LDAP_ADMIN_DN}" -W -f "${CONFIG_DIR}/openldap-base.ldif"

echo "=== 3. Import des utilisateurs puis des groupes ==="
ldapadd -x -D "${LDAP_ADMIN_DN}" -W -f "${CONFIG_DIR}/openldap-utilisateurs-exemple.ldif"
ldapadd -x -D "${LDAP_ADMIN_DN}" -W -f "${CONFIG_DIR}/openldap-groupes.ldif"

echo "=== 4. Vérification ==="
ldapsearch -x -LLL -D "${LDAP_ADMIN_DN}" -W -b "${LDAP_BASE_DN}" "(objectClass=*)"
