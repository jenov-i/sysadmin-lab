#!/usr/bin/env bash
# Guide § 3.2 — création de la base dvwa et de l'utilisateur dédié.
# Lancer d'abord « sudo mysql_secure_installation » (assistant interactif).
# Le mot de passe n'est jamais écrit dans le script : passer par l'environnement.
set -euo pipefail

: "${DVWA_DB_PASSWORD:?Definir DVWA_DB_PASSWORD avant de lancer ce script}"
DVWA_DB_USER="${DVWA_DB_USER:-dvwa_user}"

sudo mysql <<SQL
CREATE DATABASE IF NOT EXISTS dvwa;
CREATE USER IF NOT EXISTS '${DVWA_DB_USER}'@'localhost' IDENTIFIED BY '${DVWA_DB_PASSWORD}';
GRANT ALL PRIVILEGES ON dvwa.* TO '${DVWA_DB_USER}'@'localhost';
FLUSH PRIVILEGES;
SQL

echo "Base et utilisateur prêts (utilisateur : ${DVWA_DB_USER})."
sudo mysql -e 'USE dvwa; SHOW TABLES;'
