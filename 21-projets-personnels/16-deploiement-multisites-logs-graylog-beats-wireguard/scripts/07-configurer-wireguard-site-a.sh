#!/usr/bin/env bash
# VM client-srv (Site A, Ubuntu) : WireGuard en client (10.10.10.2/24) vers graylog-srv.
# Source : mémoire ESGAE 2025-2026, pages 42-43 (figure 13). La clé publique du serveur
# et son endpoint sont fournis par l'environnement.
set -euo pipefail

: "${WG_SERVER_PUBKEY:?Definir WG_SERVER_PUBKEY (wg pubkey de graylog-srv)}"
: "${WG_SERVER_ENDPOINT:?Definir WG_SERVER_ENDPOINT (ex. 192.168.20.10:51820)}"

sudo apt-get update
sudo apt-get -y upgrade
sudo apt-get install -y wireguard

sudo install -d -m 700 /etc/wireguard
if ! sudo test -s /etc/wireguard/siteA_private.key; then
  umask 077
  wg genkey | sudo tee /etc/wireguard/siteA_private.key >/dev/null
  sudo chmod 600 /etc/wireguard/siteA_private.key
fi
sudo cat /etc/wireguard/siteA_private.key | wg pubkey | sudo tee /etc/wireguard/siteA_public.key >/dev/null

WG_SITE_A_PRIVKEY="$(sudo cat /etc/wireguard/siteA_private.key)"
sudo tee /etc/wireguard/wg0.conf >/dev/null <<CONF
[Interface]
Address = 10.10.10.2/24
PrivateKey = ${WG_SITE_A_PRIVKEY}

[Peer]
PublicKey = ${WG_SERVER_PUBKEY}
Endpoint = ${WG_SERVER_ENDPOINT}
AllowedIPs = 10.10.10.0/24
PersistentKeepalive = 25
CONF
sudo chmod 600 /etc/wireguard/wg0.conf

sudo wg-quick down wg0 2>/dev/null || true
sudo wg-quick up wg0
sudo systemctl enable wg-quick@wg0

ping -c 3 10.10.10.1
sudo wg show
