#!/usr/bin/env bash
# 02-initialiser-base-bacula.sh — crée la base MariaDB « bacula » et son utilisateur.
# Synthèse du mémoire (p. 35-37). Les mots de passe sont saisis ou fournis par
# variables d'environnement : BACULA_DB_ROOT_PASSWORD et BACULA_DB_PASSWORD.
set -euo pipefail

: "${BACULA_DB_PASSWORD:?Definir BACULA_DB_PASSWORD avant execution}"
if [[ -z "${BACULA_DB_ROOT_PASSWORD:-}" ]]; then
  read -r -s -p "Mot de passe root MariaDB : " BACULA_DB_ROOT_PASSWORD
  echo
fi
export MYSQL_PWD="${BACULA_DB_ROOT_PASSWORD}"

echo "[1/3] Création de la base et de l'utilisateur bacula"
mysql -u root <<SQL
CREATE DATABASE IF NOT EXISTS bacula CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;
CREATE USER IF NOT EXISTS 'bacula'@'localhost' IDENTIFIED BY '${BACULA_DB_PASSWORD}';
GRANT ALL PRIVILEGES ON bacula.* TO 'bacula'@'localhost';
FLUSH PRIVILEGES;
SQL

echo "[2/3] Vérification de l'utilisateur"
mysql -u root -e "SELECT User, Host FROM mysql.user WHERE User='bacula';"

echo "[3/3] Initialisation du schéma Bacula (dbconfig-common l'a déjà fait si répondu oui)"
if ! sudo -u bacula mysql -u bacula -p"${BACULA_DB_PASSWORD}" bacula -e 'SHOW TABLES;' >/dev/null 2>&1; then
  sudo -u bacula /usr/lib/bacula/create_mysql_database -u root -p"${BACULA_DB_ROOT_PASSWORD}" || true
  sudo -u bacula /usr/lib/bacula/make_mysql_tables -u root -p"${BACULA_DB_ROOT_PASSWORD}" || true
  sudo -u bacula /usr/lib/bacula/grant_mysql_privileges -u root -p"${BACULA_DB_ROOT_PASSWORD}" || true
fi
echo "Base Bacula prête."
