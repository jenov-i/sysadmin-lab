#!/usr/bin/env bash
# 06-installer-freeradius.sh — installe FreeRADIUS 3 et le module LDAP sur radius-srv.
# Référence mémoire : chapitre 1.2.3 (p. 26).
set -euo pipefail

if [[ ${EUID} -ne 0 ]]; then
  echo "Exécuter ce script avec sudo." >&2
  exit 1
fi

echo "[1/3] Mise à jour des paquets"
apt-get update
apt-get -y upgrade

echo "[2/3] Installation de freeradius et freeradius-ldap"
DEBIAN_FRONTEND=noninteractive apt-get install -y freeradius freeradius-ldap

echo "[3/3] Activation et état du service"
systemctl enable --now freeradius
systemctl --no-pager status freeradius

cat <<'EOF'
Prochaines étapes :
  1. Configurer /etc/freeradius/3.0/mods-available/ldap (configs/freeradius-mods-ldap.conf)
  2. Ajouter le client pfSense dans /etc/freeradius/3.0/clients.conf
  3. Activer ldap dans sites-available/default puis redémarrer freeradius
EOF
