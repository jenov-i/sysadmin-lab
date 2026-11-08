#!/bin/bash
# ============================================================
# 03 — Installation de Nagios Core 4.5.14 depuis les sources
# Dépendances, compilation, interface web Apache et service.
# Le mot de passe nagiosadmin est saisi interactivement par htpasswd.
# ============================================================
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Ce script doit être lancé avec sudo." >&2
    exit 1
fi

VERSION="4.5.14"

echo "== Dépendances =="
apt update
apt full-upgrade -y
apt install -y autoconf gcc libc6 make wget unzip apache2 php libapache2-mod-php \
    libgd-dev openssl libssl-dev bc gawk dc build-essential snmp libnet-snmp-perl gettext \
    curl jq bind9-dnsutils

echo "== Téléchargement et compilation de Nagios Core ${VERSION} =="
cd /tmp
wget "https://github.com/NagiosEnterprises/nagioscore/releases/download/nagios-${VERSION}/nagios-${VERSION}.tar.gz"
sha256sum "nagios-${VERSION}.tar.gz"
tar xzf "nagios-${VERSION}.tar.gz"
cd "nagios-${VERSION}"
./configure --with-httpd-conf=/etc/apache2/sites-enabled
make all
make install-groups-users
usermod -a -G nagios www-data
make install
make install-daemoninit
make install-commandmode
make install-config
make install-webconf
a2enmod rewrite cgi
systemctl restart apache2

echo "== Compte web nagiosadmin =="
if [[ ! -f /usr/local/nagios/etc/htpasswd.users ]]; then
    htpasswd -c /usr/local/nagios/etc/htpasswd.users nagiosadmin
else
    echo "Fichier htpasswd.users déjà présent : compte conservé."
fi

echo "== Démarrage du service =="
systemctl enable nagios
systemctl start nagios
systemctl status nagios --no-pager
/usr/local/nagios/bin/nagios --version
echo "Interface web : http://192.168.99.10/nagios"
