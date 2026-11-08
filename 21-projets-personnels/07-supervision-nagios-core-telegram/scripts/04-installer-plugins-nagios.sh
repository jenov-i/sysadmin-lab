#!/bin/bash
# ============================================================
# 04 — Installation des Nagios Plugins 2.5 et tests manuels
# ============================================================
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Ce script doit être lancé avec sudo." >&2
    exit 1
fi

VERSION="2.5"

echo "== Dépendances =="
apt install -y autoconf gcc libc6 libmcrypt-dev make libssl-dev wget bc gawk dc \
    build-essential snmp libnet-snmp-perl gettext

echo "== Téléchargement et compilation des plugins ${VERSION} =="
cd /tmp
wget "https://github.com/nagios-plugins/nagios-plugins/releases/download/release-${VERSION}/nagios-plugins-${VERSION}.tar.gz"
sha256sum "nagios-plugins-${VERSION}.tar.gz"
tar xzf "nagios-plugins-${VERSION}.tar.gz"
cd "nagios-plugins-${VERSION}"
if [[ ! -f configure ]]; then
    ./tools/setup
fi
./configure --with-nagios-user=nagios --with-nagios-group=nagios
make
make install

echo "== Présence des plugins =="
ls /usr/local/nagios/libexec | grep -E "check_(ping|ssh|http|dns|tcp|disk|load)$"
/usr/local/nagios/libexec/check_http --version

echo "== Tests manuels avant intégration =="
/usr/local/nagios/libexec/check_ping -H 192.168.99.20 -w 100.0,20% -c 500.0,60% -p 5 || true
/usr/local/nagios/libexec/check_ssh -t 10 192.168.99.20 || true
/usr/local/nagios/libexec/check_http -I 192.168.99.20 -w 1 -c 3 || true
/usr/local/nagios/libexec/check_http -S -I 192.168.99.20 -w 1 -c 3 || true
/usr/local/nagios/libexec/check_dns -H srv-linux.m1.lab -s 192.168.99.20 -a 192.168.99.20 -w 1 -c 3 || true
/usr/local/nagios/libexec/check_tcp -H 192.168.99.30 -p 3389 || true
