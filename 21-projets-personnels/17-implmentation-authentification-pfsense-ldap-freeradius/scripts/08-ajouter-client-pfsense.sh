#!/usr/bin/env bash
# 08-ajouter-client-pfsense.sh — ajoute le client pfSense dans clients.conf.
# Le secret partagé est fourni par RADIUS_CLIENT_SECRET (jamais en dur).
# Usage : sudo RADIUS_CLIENT_SECRET=... ./08-ajouter-client-pfsense.sh
set -euo pipefail

if [[ ${EUID} -ne 0 ]]; then
  echo "Exécuter ce script avec sudo." >&2
  exit 1
fi

CLIENTS_CONF="/etc/freeradius/3.0/clients.conf"
PFSENSE_IP="${PFSENSE_IP:-192.168.10.1/24}"
CLIENT_NAME="${CLIENT_NAME:-pfSense}"
: "${RADIUS_CLIENT_SECRET:?Definir RADIUS_CLIENT_SECRET dans environnement}"

if [[ ! -f "${CLIENTS_CONF}" ]]; then
  echo "Fichier introuvable : ${CLIENTS_CONF}" >&2
  exit 1
fi

if grep -q "client ${CLIENT_NAME} {" "${CLIENTS_CONF}"; then
  echo "Le client ${CLIENT_NAME} existe déjà dans ${CLIENTS_CONF}." >&2
  exit 1
fi

cp -a "${CLIENTS_CONF}" "${CLIENTS_CONF}.bak.$(date +%Y%m%d%H%M%S)"

cat >> "${CLIENTS_CONF}" <<EOF

# Client pfSense — ajouté par scripts/08-ajouter-client-pfsense.sh
client ${CLIENT_NAME} {
    ipaddr = ${PFSENSE_IP}
    secret = ${RADIUS_CLIENT_SECRET}
    shortname = ${CLIENT_NAME}
    nas_type = other
}
EOF

chown freerad:freerad "${CLIENTS_CONF}"
chmod 640 "${CLIENTS_CONF}"
echo "Client ${CLIENT_NAME} (${PFSENSE_IP}) ajouté à ${CLIENTS_CONF}."
echo "Le même secret doit être saisi dans pfSense > Authentication Servers."
