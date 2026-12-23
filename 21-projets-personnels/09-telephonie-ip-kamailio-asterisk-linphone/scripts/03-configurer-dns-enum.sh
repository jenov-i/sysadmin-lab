#!/bin/bash
# ============================================================
# 03 — DNS Bind9, zones rtn.sn / ec2lt.sn et ENUM (asterisk-server .30)
# Reprend le TP3 du guide (p. 27–29).
# Précision : le guide déclare une zone inverse 50.168.192.in-addr.arpa
# sans fournir /etc/bind/db.192.168.50 ; le script s'arrête si ce fichier
# n'a pas été créé au préalable.
# ============================================================
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Ce script doit être lancé avec sudo." >&2
    exit 1
fi

CONFIG_DIR="$(cd "$(dirname "$0")/../configs" && pwd)"

echo "== Installation de Bind9 =="
apt update
apt install -y bind9 bind9utils bind9-doc dnsutils
named -v

echo "== Déploiement des zones =="
install -m 644 "$CONFIG_DIR/bind-named.conf.local" /etc/bind/named.conf.local
install -m 644 "$CONFIG_DIR/bind-db.rtn.sn" /etc/bind/db.rtn.sn
install -m 644 "$CONFIG_DIR/bind-db.ec2lt.sn" /etc/bind/db.ec2lt.sn
install -m 644 "$CONFIG_DIR/bind-db.e164.arpa" /etc/bind/db.e164.arpa

if [[ ! -f /etc/bind/db.192.168.50 ]]; then
    echo "ERREUR : /etc/bind/db.192.168.50 est absent." >&2
    echo "La zone inverse 50.168.192.in-addr.arpa est déclarée dans named.conf.local" >&2
    echo "mais son contenu ne figure pas dans le guide. Créez ce fichier (SOA/NS/PTR)" >&2
    echo "ou retirez la zone de named.conf.local avant de relancer ce script." >&2
    exit 1
fi

echo "== Validation de la configuration et des zones =="
named-checkconf
named-checkzone rtn.sn /etc/bind/db.rtn.sn
named-checkzone ec2lt.sn /etc/bind/db.ec2lt.sn
named-checkzone e164.arpa /etc/bind/db.e164.arpa

echo "== Redémarrage de Bind9 =="
systemctl enable --now bind9
systemctl restart bind9
systemctl --no-pager --full status bind9 | head -15

echo "== Vérifications DNS =="
dig @192.168.50.30 kamailio.rtn.sn A +short
dig @192.168.50.30 _sip._udp.rtn.sn SRV +short
dig @192.168.50.30 rtn.sn NAPTR +short
dig @192.168.50.30 0.0.0.5.0.2.8.3.3.1.2.2.e164.arpa NAPTR +short
