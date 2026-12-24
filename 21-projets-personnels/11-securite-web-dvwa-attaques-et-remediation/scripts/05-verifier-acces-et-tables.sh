#!/usr/bin/env bash
# Guide § 3.6 et 4 — contrôles de premier accès et de la base.
set -euo pipefail

HOST="${DVWA_HOST:-127.0.0.1}"
BASE="http://${HOST}/DVWA"

sudo systemctl is-active apache2 mysql
printf 'Login DVWA     : HTTP %s\n' "$(curl -s -o /dev/null -w '%{http_code}' "${BASE}/login.php")"
printf 'Setup DVWA     : HTTP %s\n' "$(curl -s -o /dev/null -w '%{http_code}' "${BASE}/setup.php")"

echo "Tables de la base dvwa :"
sudo mysql -e 'USE dvwa; SHOW TABLES;'

cat <<'MSG'

Étapes manuelles restantes (guide § 3.6 et 4) :
  1. Ouvrir http://<IP_DE_LA_VM>/DVWA/ dans un navigateur.
  2. Se connecter avec le compte par défaut admin / password.
  3. Cliquer sur « Create / Reset Database » pour créer les tables.
  4. Choisir le niveau Low ou Medium dans « DVWA Security ».
MSG
