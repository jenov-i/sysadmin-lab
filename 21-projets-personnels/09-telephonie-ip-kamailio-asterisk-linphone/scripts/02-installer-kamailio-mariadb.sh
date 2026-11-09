#!/bin/bash
# ============================================================
# 02 — Installation de Kamailio + MariaDB (kamailio-server 192.168.50.20)
# Reprend le TP2 du guide (p. 19–24). Le mot de passe DB est saisi
# interactivement et injecté dans kamailio.cfg / kamctlrc ; aucun secret
# n'est stocké dans ce script.
# ============================================================
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Ce script doit être lancé avec sudo." >&2
    exit 1
fi

CONFIG_DIR="$(cd "$(dirname "$0")/../configs" && pwd)"

echo "== Installation des dépendances et de Kamailio =="
apt update
apt install -y build-essential bison flex default-libmysqlclient-dev \
    libssl-dev libcurl4-openssl-dev libxml2-dev libpcre3-dev
apt install -y kamailio kamailio-mysql-modules kamailio-tls-modules \
    kamailio-utils-modules kamailio-websocket-modules mariadb-server
kamailio -v || true

echo "== Activation de MariaDB =="
systemctl enable --now mariadb

read -rsp "Mot de passe de la base Kamailio : " db_pass
echo
if [[ -z "$db_pass" ]]; then
    echo "Mot de passe vide : abandon." >&2
    exit 1
fi
read -rsp "Confirmer le mot de passe de la base : " db_pass_confirm
echo
if [[ "$db_pass" != "$db_pass_confirm" ]]; then
    echo "Les mots de passe ne correspondent pas : abandon." >&2
    exit 1
fi

echo "== Création de la base et du compte MySQL/MariaDB =="
mysql -u root <<SQL
CREATE DATABASE IF NOT EXISTS kamailio CHARACTER SET utf8 COLLATE utf8_general_ci;
CREATE USER IF NOT EXISTS 'kamailio'@'localhost' IDENTIFIED BY '${db_pass}';
GRANT ALL PRIVILEGES ON kamailio.* TO 'kamailio'@'localhost';
FLUSH PRIVILEGES;
SQL

echo "== Déploiement des configurations avec remplacement du placeholder =="
if [[ -f /etc/kamailio/kamailio.cfg ]]; then
    cp -a /etc/kamailio/kamailio.cfg "/etc/kamailio/kamailio.cfg.bak.$(date +%s)"
fi
python3 - "$CONFIG_DIR/kamailio.cfg" "/etc/kamailio/kamailio.cfg" "$db_pass" <<'PY'
import sys
from pathlib import Path
src, dst, secret = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
dst.write_text(src.read_text(encoding="utf-8").replace("<MOT_DE_PASSE_DB>", secret), encoding="utf-8")
PY
python3 - "$CONFIG_DIR/kamctlrc" "/etc/kamailio/kamctlrc" "$db_pass" <<'PY'
import sys
from pathlib import Path
src, dst, secret = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
dst.write_text(src.read_text(encoding="utf-8").replace("<MOT_DE_PASSE_DB>", secret), encoding="utf-8")
PY
chmod 640 /etc/kamailio/kamailio.cfg /etc/kamailio/kamctlrc
unset db_pass db_pass_confirm

echo "== Création du schéma Kamailio (répondre y aux questions) =="
kamdbctl create

echo "== Vérification de la configuration =="
kamailio -c -f /etc/kamailio/kamailio.cfg

echo "== Démarrage du service =="
systemctl enable --now kamailio
systemctl --no-pager --full status kamailio | head -20
ss -tulnp | grep 5060 || true

cat <<'MSG'

Étapes suivantes :
  1. Créer les comptes SIP avec « sudo kamctl add <utilisateur> » (mot de passe
     saisi interactivement) puis vérifier avec « sudo kamctl show <utilisateur> ».
  2. Configurer Linphone : Registrar 192.168.50.20, port 5060, domaine rtn.sn.
MSG
