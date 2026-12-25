#!/usr/bin/env bash
# 07-configurer-freeradius-ldap.sh — configure le module ldap de FreeRADIUS
# pour interroger OpenLDAP distant (192.168.10.10 par défaut).
# Le mot de passe du compte de service LDAP est fourni par la variable
# LDAP_ADMIN_PASSWORD et écrit avec des permissions restrictives.
set -euo pipefail

if [[ ${EUID} -ne 0 ]]; then
  echo "Exécuter ce script avec sudo." >&2
  exit 1
fi

MOD_AVAILABLE="/etc/freeradius/3.0/mods-available/ldap"
MOD_ENABLED="/etc/freeradius/3.0/mods-enabled/ldap"

LDAP_URI="${LDAP_URI:-ldap://192.168.10.10}"
LDAP_BASE_DN="${LDAP_BASE_DN:-dc=test,dc=local}"
LDAP_ADMIN_DN="${LDAP_ADMIN_DN:-cn=admin,${LDAP_BASE_DN}}"
: "${LDAP_ADMIN_PASSWORD:?Definir LDAP_ADMIN_PASSWORD dans environnement}"

if [[ ! -f "${MOD_AVAILABLE}" ]]; then
  echo "Fichier introuvable : ${MOD_AVAILABLE}" >&2
  exit 1
fi

cp -a "${MOD_AVAILABLE}" "${MOD_AVAILABLE}.bak.$(date +%Y%m%d%H%M%S)"

# Remplacements ciblés sur les lignes actives du module ldap.
sed -i -E \
  -e "s|^([[:space:]]*server = ).*|\1'${LDAP_URI}'|" \
  -e "s|^([[:space:]]*identity = ).*|\1'${LDAP_ADMIN_DN}'|" \
  -e "s|^([[:space:]]*password = ).*|\1${LDAP_ADMIN_PASSWORD}|" \
  -e "s|^([[:space:]]*base_dn = ).*|\1'${LDAP_BASE_DN}'|" \
  "${MOD_AVAILABLE}"

# Filtre uid et options TLS de laboratoire (à durcir en production).
grep -q "Stripped-User-Name" "${MOD_AVAILABLE}" || \
  sed -i "/^[[:space:]]*base_dn = /a\\    filter = '(uid=%{%{Stripped-User-Name}:-%{User-Name}})'" "${MOD_AVAILABLE}"
sed -i -E \
  -e "s|^([[:space:]]*start_tls = ).*|\1no|" \
  -e "s|^([[:space:]]*tls_require_cert = ).*|\1never|" \
  "${MOD_AVAILABLE}"

ln -sfn ../mods-available/ldap "${MOD_ENABLED}"
chown freerad:freerad "${MOD_AVAILABLE}"
chmod 640 "${MOD_AVAILABLE}"

echo "Module ldap configuré pour ${LDAP_URI} (base ${LDAP_BASE_DN})."
echo "Vérifier la configuration : freeradius -XC"
