#!/usr/bin/env bash
# 01-preparer-serveur-ldap.sh — prépare la VM Ubuntu 22.04 du serveur OpenLDAP.
# Référence mémoire : chapitre 1.2.1 à 1.2.3 (p. 24-26).
set -euo pipefail

if [[ ${EUID} -ne 0 ]]; then
  echo "Exécuter ce script avec sudo." >&2
  exit 1
fi

echo "[1/3] Mise à jour des paquets"
apt-get update
apt-get -y upgrade

echo "[2/3] Installation de slapd et ldap-utils"
DEBIAN_FRONTEND=noninteractive apt-get install -y slapd ldap-utils

echo "[3/3] Activation du service slapd"
systemctl enable --now slapd
systemctl --no-pager status slapd

cat <<'EOF'
Prochaine étape :
  1. Adapter /etc/netplan/config-static.yaml (voir configs/netplan-ldap-srv.yaml)
  2. sudo netplan try && sudo netplan apply
  3. sudo dpkg-reconfigure slapd  (domaine test.local, base dc=test,dc=local)
  4. Importer configs/openldap-base.ldif puis les utilisateurs et groupes
EOF
