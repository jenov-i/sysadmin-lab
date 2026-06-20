#!/usr/bin/env bash
# Projet 01-38 — AppArmor sur nginx (Debian 13)
# Installe les outils, applique un profil enforce et capture les refus.
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

echo "[1/6] Installation des paquets"
apt-get update -qq
apt-get install -y apparmor apparmor-utils nginx auditd

echo "[2/6] Activation d'AppArmor"
systemctl enable --now apparmor
aa-status | head -4

echo "[3/6] Depot du profil nginx"
install -m 0644 "$(dirname "$0")/../configs/usr.sbin.nginx" /etc/apparmor.d/usr.sbin.nginx

echo "[4/6] Chargement du profil en mode enforce"
apparmor_parser -r /etc/apparmor.d/usr.sbin.nginx
aa-status | grep -x '   nginx'

echo "[5/6] Redemarrage du service et correction des droits de logs"
chown -R www-data:www-data /var/log/nginx
systemctl restart nginx
systemctl is-active nginx

echo "[6/6] Verification HTTP et capture des refus"
curl -s -o /dev/null -w 'GET http://localhost/ -> HTTP %{http_code}\n' http://localhost/
dmesg | grep 'apparmor="DENIED"' || true

echo "Termine."
