#!/usr/bin/env bash
# Guide § 3.3 et 3.4 — clonage de DVWA et configuration de config.inc.php.
# Le mot de passe MySQL est fourni par DVWA_DB_PASSWORD (jamais stocké ici).
set -euo pipefail

: "${DVWA_DB_PASSWORD:?Definir DVWA_DB_PASSWORD avant de lancer ce script}"
DVWA_DB_USER="${DVWA_DB_USER:-dvwa_user}"

sudo apt-get install -y git
if [ ! -d /var/www/html/DVWA/.git ]; then
  sudo git clone https://github.com/digininja/DVWA.git /var/www/html/DVWA
fi

cd /var/www/html/DVWA
sudo cp -n config/config.inc.php.dist config/config.inc.php

# Remplacement ciblé des valeurs db_user / db_password dans config.inc.php.
sudo perl -0pi -e "s/\\\$_DVWA\\[ 'db_user' \\]\\s*=\\s*'[^']*';/\\\$_DVWA[ 'db_user' ] = '${DVWA_DB_USER}';/; s/\\\$_DVWA\\[ 'db_password' \\]\\s*=\\s*'[^']*';/\\\$_DVWA[ 'db_password' ] = '${DVWA_DB_PASSWORD}';/" config/config.inc.php

# Le guide applique « chown -R www-data:www-data /var/www/html/* » ; on cible
# uniquement le dossier DVWA pour ne pas modifier les autres contenus web.
sudo chown -R www-data:www-data /var/www/html/DVWA
sudo chmod 640 config/config.inc.php

grep -E "db_(user|database|server)" config/config.inc.php || true
