#!/bin/bash
# 05 — topologie du commutateur simulé, filtres nftables, hostapd.
set -euo pipefail

echo "=== Installation des fichiers ==="
install -m 755 /root/projet/configs/dot1x-topologie.sh /usr/local/sbin/dot1x-topologie.sh
install -m 755 /root/projet/configs/dot1x-serveur.sh   /usr/local/sbin/dot1x-serveur.sh
install -m 755 /root/projet/configs/ouvrir-port.sh     /usr/local/sbin/ouvrir-port.sh
install -d -m 755 /etc/dot1x
install -m 644 /root/projet/configs/filtre.nft /etc/dot1x/filtre.nft
install -m 644 /root/projet/configs/dot1x-topologie.service /etc/systemd/system/
install -m 644 /root/projet/configs/dot1x-serveur.service   /etc/systemd/system/
install -m 644 /root/projet/configs/hostapd.conf /etc/hostapd/hostapd.conf
install -m 600 /root/projet/configs/wpa_supplicant-alice.conf /etc/wpa_supplicant/alice.conf
install -m 600 /root/projet/configs/wpa_supplicant-mauvais-mot-de-passe.conf /etc/wpa_supplicant/mauvais.conf
install -m 600 /root/projet/configs/wpa_supplicant-inconnu.conf /etc/wpa_supplicant/inconnu.conf
sed -i 's|^#*DAEMON_CONF=.*|DAEMON_CONF="/etc/hostapd/hostapd.conf"|' /etc/default/hostapd

# hostapd doit démarrer après la création du pont.
install -d -m 755 /etc/systemd/system/hostapd.service.d
printf '[Unit]\nAfter=dot1x-topologie.service\nWants=dot1x-topologie.service\n' \
    > /etc/systemd/system/hostapd.service.d/attente-topologie.conf

systemctl daemon-reload

echo
echo "=== Démarrage de la topologie et du serveur protégé ==="
systemctl enable dot1x-topologie.service dot1x-serveur.service >/dev/null 2>&1
systemctl restart dot1x-topologie.service
systemctl restart dot1x-serveur.service
systemctl enable freeradius slapd >/dev/null 2>&1

echo
echo "=== Démarrage de hostapd ==="
systemctl unmask hostapd >/dev/null 2>&1 || true
systemctl enable hostapd >/dev/null 2>&1
systemctl restart hostapd
sleep 2
systemctl is-active hostapd | sed 's/^/  état : /'
journalctl -u hostapd -n 3 --no-pager -o cat | sed 's/^/  /'

echo
echo "=== Topologie ==="
ip -brief link show br0 | sed 's/^/  /'
ip -brief addr show veth-p | sed 's/^/  /'
ip netns exec client ip -brief addr show veth-c | sed 's/^/  client : /'
ip netns exec lan    ip -brief addr show veth-s | sed 's/^/  lan    : /'

echo
echo "=== Ports autorisés (le jeu doit être vide) ==="
nft list set bridge filtre autorises | sed 's/^/  /'

echo
echo "=== Serveur du réseau protégé ==="
ip netns exec lan curl -sS --max-time 2 http://10.10.0.1:8080/ | sed 's/^/  /'
