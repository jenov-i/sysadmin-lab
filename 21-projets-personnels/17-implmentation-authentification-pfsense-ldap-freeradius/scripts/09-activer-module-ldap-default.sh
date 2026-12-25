#!/usr/bin/env bash
# 09-activer-module-ldap-default.sh — active ldap dans authorize et
# Auth-Type LDAP dans authenticate, puis vérifie la configuration FreeRADIUS.
# D'après le chapitre 1.3.2.d (p. 39) et configs/freeradius-site-default.conf.
set -euo pipefail

if [[ ${EUID} -ne 0 ]]; then
  echo "Exécuter ce script avec sudo." >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${CONFIG_DIR:-${SCRIPT_DIR}/../configs}"
SITE_FILE="/etc/freeradius/3.0/sites-available/default"
SITE_SOURCE="${CONFIG_DIR}/freeradius-site-default.conf"

if [[ ! -f "${SITE_SOURCE}" ]]; then
  echo "Fichier source introuvable : ${SITE_SOURCE}" >&2
  exit 1
fi

cp -a "${SITE_FILE}" "${SITE_FILE}.bak.$(date +%Y%m%d%H%M%S)"
install -m 644 -o freerad -g freerad "${SITE_SOURCE}" "${SITE_FILE}"

echo "Test de configuration FreeRADIUS :"
freeradius -XC

echo "Redémarrage du service :"
systemctl restart freeradius
systemctl --no-pager status freeradius
