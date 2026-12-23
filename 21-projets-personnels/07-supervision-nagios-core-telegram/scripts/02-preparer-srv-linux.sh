#!/bin/bash
# ============================================================
# 02 — Préparation de srv-linux (Ubuntu Server 22.04 LTS)
# Adresse statique 192.168.99.20/24, Apache HTTP/HTTPS, Bind9
# pour la zone m1.lab et serveur SSH.
# ============================================================
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Ce script doit être lancé avec sudo." >&2
    exit 1
fi

CONFIG_DIR="$(cd "$(dirname "$0")/../configs" && pwd)"

echo "== Nom d'hôte et réseau =="
hostnamectl set-hostname srv-linux
timedatectl set-timezone Africa/Brazzaville
mkdir -p /etc/cloud/cloud.cfg.d
printf 'network: {config: disabled}\n' > /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
install -m 600 -o root -g root "$CONFIG_DIR/netplan-srv-linux.yaml" /etc/netplan/net-conf.yaml
netplan apply
ip -br a
ping -c 3 192.168.99.10

echo "== Installation des services =="
apt update
apt full-upgrade -y
apt install -y apache2 ssl-cert bind9 bind9-utils bind9-dnsutils openssh-server

printf '<h1>srv-linux - Projet 2 supervision</h1>\n' > /var/www/html/index.html
a2enmod ssl
a2ensite default-ssl

echo "== Configuration de la zone DNS m1.lab =="
install -m 644 -o root -g root "$CONFIG_DIR/bind-named.conf.local" /etc/bind/named.conf.local
install -m 644 -o root -g bind "$CONFIG_DIR/bind-db.m1.lab" /etc/bind/db.m1.lab
named-checkconf
named-checkzone m1.lab /etc/bind/db.m1.lab

systemctl enable apache2 bind9
systemctl restart apache2 bind9

echo "== Vérifications =="
systemctl is-active apache2 bind9
ss -tulpn | grep -E ':(22|53|80|443)\b' || true
curl -I http://192.168.99.20
curl -kI https://192.168.99.20
dig @192.168.99.20 srv-linux.m1.lab +short
