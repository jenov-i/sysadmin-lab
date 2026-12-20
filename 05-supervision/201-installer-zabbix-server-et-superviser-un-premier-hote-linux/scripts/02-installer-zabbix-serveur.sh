#!/bin/bash
# Installe et configure le serveur Zabbix 7.0 sur srv-zabbix (Debian 13) :
# MariaDB + schéma Zabbix, zabbix-server, frontend PHP sur Apache.
# Le mot de passe de la base est généré sur la VM et gardé dans
# /root/.zabbix-db.env (mode 600, jamais publié dans le dépôt).
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

echo "== $(date -Is) — installation Zabbix sur $(hostname) =="
. /etc/os-release
echo "Système : $PRETTY_NAME — noyau $(uname -r)"

echo "== Paquets =="
apt-get update -qq
apt-get install -y -qq mariadb-server mariadb-client zabbix-server-mysql \
    zabbix-frontend-php zabbix-agent apache2 php8.4-mysql curl >/dev/null
dpkg-query -W -f='  ${Package} ${Version}\n' \
    mariadb-server zabbix-server-mysql zabbix-frontend-php zabbix-agent apache2 php8.4-mysql
zabbix_server -V | head -1

echo "== Base de données MariaDB =="
systemctl enable --now mariadb
if [ ! -f /root/.zabbix-db.env ]; then
    DBPASS=$(python3 -c 'import secrets; print(secrets.token_hex(18))')
    printf 'DBPASS=%s\n' "$DBPASS" > /root/.zabbix-db.env
    chmod 600 /root/.zabbix-db.env
fi
# shellcheck disable=SC1091
. /root/.zabbix-db.env

if ! mysql -N -e "SELECT 1 FROM information_schema.tables WHERE table_schema='zabbix' AND table_name='hosts'" | grep -q 1; then
    mysql <<SQL
CREATE DATABASE IF NOT EXISTS zabbix CHARACTER SET utf8mb4 COLLATE utf8mb4_bin;
CREATE USER IF NOT EXISTS 'zabbix'@'localhost' IDENTIFIED BY '${DBPASS}';
ALTER USER 'zabbix'@'localhost' IDENTIFIED BY '${DBPASS}';
GRANT ALL PRIVILEGES ON zabbix.* TO 'zabbix'@'localhost';
SET GLOBAL log_bin_trust_function_creators = 1;
FLUSH PRIVILEGES;
SQL
    echo "Import du schéma (schema.sql.gz, images.sql.gz, data.sql.gz)..."
    zcat /usr/share/zabbix-server-mysql/schema.sql.gz | mysql -uzabbix -p"${DBPASS}" zabbix
    zcat /usr/share/zabbix-server-mysql/images.sql.gz | mysql -uzabbix -p"${DBPASS}" zabbix
    zcat /usr/share/zabbix-server-mysql/data.sql.gz | mysql -uzabbix -p"${DBPASS}" zabbix
else
    echo "Base zabbix déjà initialisée."
fi
echo "Tables dans zabbix : $(mysql -N -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='zabbix'")"
echo "Version de schéma : $(mysql -N -e 'SELECT mandatory FROM zabbix.dbversion' 2>/dev/null || echo n/a)"

echo "== Configuration de zabbix-server =="
sed -i "s|^# DBPassword=.*|DBPassword=${DBPASS}|; s|^DBPassword=.*|DBPassword=${DBPASS}|" /etc/zabbix/zabbix_server.conf
grep -E '^(DBHost|DBName|DBUser|DBPassword)=' /etc/zabbix/zabbix_server.conf | sed 's/^DBPassword=.*/DBPassword=*** masque ***/'
systemctl enable --now zabbix-server
sleep 2
echo "Service zabbix-server : $(systemctl is-active zabbix-server)"

echo "== Frontend web Zabbix =="
# Le paquet Debian 13 lit /etc/zabbix/zabbix.conf.php (chemin du frontend).
cat > /etc/zabbix/zabbix.conf.php <<PHP
<?php
// Configuration du frontend Zabbix (générée sur la VM, mot de passe non publié).
global \$DB;
\$DB['TYPE'] = 'MYSQL';
\$DB['SERVER'] = 'localhost';
\$DB['PORT'] = '0';
\$DB['DATABASE'] = 'zabbix';
\$DB['USER'] = 'zabbix';
\$DB['PASSWORD'] = '${DBPASS}';
\$DB['SCHEMA'] = '';
\$DB['ENCRYPTION'] = false;
\$DB['KEY_FILE'] = '';
\$DB['CERT_FILE'] = '';
\$DB['CA_FILE'] = '';
\$DB['VERIFY_HOST'] = false;
\$DB['CIPHER_LIST'] = '';
\$DB['VAULT'] = '';
\$DB['VAULT_URL'] = '';
\$DB['VAULT_DB_PATH'] = '';
\$DB['VAULT_TOKEN'] = '';
\$DB['DOUBLE_ESCAPE'] = false;
\$ZBX_SERVER = 'localhost';
\$ZBX_SERVER_PORT = '10051';
\$ZBX_SERVER_NAME = 'Supervision Lab';
\$IMAGE_FORMAT_DEFAULT = IMAGE_FORMAT_PNG;
PHP
chown www-data:www-data /etc/zabbix/zabbix.conf.php
chmod 640 /etc/zabbix/zabbix.conf.php

cat > /etc/apache2/sites-available/zabbix.conf <<'APACHE'
<VirtualHost *:80>
    ServerName srv-zabbix.lab.local
    DocumentRoot /usr/share/zabbix
    DirectoryIndex index.php

    <Directory /usr/share/zabbix>
        Options FollowSymLinks
        AllowOverride None
        Require all granted
    </Directory>
    <DirectoryMatch "^/usr/share/zabbix/(conf|app|include|local)/">
        Require all denied
    </DirectoryMatch>

    php_value max_execution_time 300
    php_value memory_limit 256M
    php_value post_max_size 16M
    php_value upload_max_filesize 2M
    php_value max_input_time 300
    php_value max_input_vars 10000
    php_value date.timezone Africa/Brazzaville

    ErrorLog ${APACHE_LOG_DIR}/zabbix-error.log
    CustomLog ${APACHE_LOG_DIR}/zabbix-access.log combined
</VirtualHost>
APACHE
a2dissite 000-default >/dev/null 2>&1 || true
a2ensite zabbix >/dev/null
systemctl reload apache2
echo "Service apache2 : $(systemctl is-active apache2)"

echo "== Contrôle HTTP local =="
curl -sS -o /dev/null -w "GET / -> HTTP %{http_code}, %{size_download} octets\n" http://127.0.0.1/
curl -sS -X POST -H 'Content-Type: application/json-rpc' \
    -d '{"jsonrpc":"2.0","method":"apiinfo.version","params":{},"id":1}' \
    http://127.0.0.1/api_jsonrpc.php; echo
ss -ltnp | grep -E ':(80|10051|3306) ' || true
