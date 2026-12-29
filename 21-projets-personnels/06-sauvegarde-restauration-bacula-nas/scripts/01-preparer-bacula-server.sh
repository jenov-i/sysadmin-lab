#!/usr/bin/env bash
# 01-preparer-bacula-server.sh — prépare bacula-server (Ubuntu Server 22.04).
# Synthèse du mémoire (p. 34-37). Les mots de passe ne sont jamais en dur :
# dbconfig-common et mysql_secure_installation les demandent interactivement.
set -euo pipefail

if [[ ${EUID} -ne 0 ]]; then
  echo "Exécuter avec sudo." >&2
  exit 1
fi

echo "[1/4] Mise à jour du système et outils de base"
apt update && apt upgrade -y
apt autoremove -y
apt install -y curl wget vim net-tools htop tree

echo "[2/4] MariaDB"
apt install -y mariadb-server mariadb-client
systemctl enable --now mariadb
systemctl status mariadb --no-pager || true

cat <<'MSG'

[3/4] Sécurisation MariaDB (interactive)
Lancer maintenant : sudo mysql_secure_installation
  - définir un mot de passe root solide (saisie masquée, non publié) ;
  - répondre y pour la suppression des bases de test et l'accès distant.
Puis créer la base et l'utilisateur Bacula : sudo ./02-initialiser-base-bacula.sh
MSG

echo "[4/4] Paquets Bacula (l'assistant dbconfig-common demande les mots de passe)"
apt install -y bacula-director-mysql bacula-storage bacula-console bacula-client

mkdir -p /var/log/bacula
chown bacula:bacula /var/log/bacula
systemctl enable bacula-director bacula-sd bacula-fd
echo "Installation terminée. Configurer ensuite /etc/bacula/*.conf (voir configs/)."
