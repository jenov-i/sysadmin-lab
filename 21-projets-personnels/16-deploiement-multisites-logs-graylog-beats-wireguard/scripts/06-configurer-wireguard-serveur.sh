#!/usr/bin/env bash
# VM graylog-srv : WireGuard côté serveur central (10.10.10.1/24, UDP 51820).
# Les clés publiques des deux sites sont fournies par l'environnement.
# Source : mémoire ESGAE 2025-2026, pages 40-41 (figures 11 et 12).
set -euo pipefail

: "${WG_SITE_A_PUBKEY:?Definir WG_SITE_A_PUBKEY (wg pubkey du Site A)}"
: "${WG_SITE_B_PUBKEY:?Definir WG_SITE_B_PUBKEY (wg pubkey du Site B)}"

sudo apt-get update
sudo apt-get -y upgrade
sudo apt-get install -y wireguard

sudo install -d -m 700 /etc/wireguard
if ! sudo test -s /etc/wireguard/server_private.key; then
  umask 077
  wg genkey | sudo tee /etc/wireguard/server_private.key >/dev/null
  sudo chmod 600 /etc/wireguard/server_private.key
fi
sudo cat /etc/wireguard/server_private.key | wg pubkey | sudo tee /etc/wireguard/server_public.key >/dev/null

WG_SERVER_PRIVKEY="$(sudo cat /etc/wireguard/server_private.key)"
sudo tee /etc/wireguard/wg0.conf >/dev/null <<CONF
[Interface]
Address = 10.10.10.1/24
ListenPort = 51820
PrivateKey = ${WG_SERVER_PRIVKEY}
PostUp = echo 1 > /proc/sys/net/ipv4/ip_forward
PostDown = echo 0 > /proc/sys/net/ipv4/ip_forward

[Peer]
PublicKey = ${WG_SITE_A_PUBKEY}
AllowedIPs = 10.10.10.2/32

[Peer]
PublicKey = ${WG_SITE_B_PUBKEY}
AllowedIPs = 10.10.10.3/32
CONF
sudo chmod 600 /etc/wireguard/wg0.conf

sudo wg-quick down wg0 2>/dev/null || true
sudo wg-quick up wg0
sudo systemctl enable wg-quick@wg0

if command -v ufw >/dev/null 2>&1; then
  sudo ufw allow 51820/udp
  sudo ufw reload
fi

sudo wg show
