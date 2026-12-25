#!/usr/bin/env bash
# 04-generer-utilisateur-ldif.sh — génère un LDIF pour un utilisateur LDAP.
# Inspiré du script « Créer un utilisateur » du mémoire (p. 35-36).
# Le mot de passe est saisi sans écho puis haché localement avec slappasswd ({SSHA}).
set -euo pipefail

BASE_DN="${LDAP_BASE_DN:-dc=test,dc=local}"
OU_USERS="${OU_USERS:-users}"
OUTPUT_FILE="${OUTPUT_FILE:-add_user.ldif}"

read -r -p "Nom complet (cn) : " CN
read -r -p "Nom de famille (sn) : " SN
read -r -p "UID (identifiant) : " UID
read -r -p "UID Number : " UID_NUMBER
read -r -p "GID Number (vide = UID Number) : " GID_NUMBER
read -r -p "Adresse e-mail : " MAIL
read -r -s -p "Mot de passe LDAP : " PASSWORD
echo

if [[ -z "${CN}" || -z "${SN}" || -z "${UID}" || -z "${UID_NUMBER}" || -z "${PASSWORD}" ]]; then
  echo "Champs obligatoires manquants (cn, sn, uid, uidNumber, mot de passe)." >&2
  exit 1
fi

GID_NUMBER="${GID_NUMBER:-${UID_NUMBER}}"
HASHED_PASSWORD="$(slappasswd -s "${PASSWORD}")"
unset PASSWORD

{
  echo "dn: uid=${UID},ou=${OU_USERS},${BASE_DN}"
  echo "objectClass: inetOrgPerson"
  echo "objectClass: posixAccount"
  echo "objectClass: shadowAccount"
  echo "cn: ${CN}"
  echo "sn: ${SN}"
  echo "uid: ${UID}"
  echo "uidNumber: ${UID_NUMBER}"
  echo "gidNumber: ${GID_NUMBER}"
  echo "homeDirectory: /home/${UID}"
  echo "loginShell: /bin/bash"
  echo "userPassword: ${HASHED_PASSWORD}"
  if [[ -n "${MAIL}" ]]; then
    echo "mail: ${MAIL}"
  fi
} > "${OUTPUT_FILE}"

echo "Fichier généré : ${OUTPUT_FILE}"
echo "Import : ldapadd -x -D \"cn=admin,${BASE_DN}\" -W -f ${OUTPUT_FILE}"
echo "Penser à supprimer ${OUTPUT_FILE} après import."
