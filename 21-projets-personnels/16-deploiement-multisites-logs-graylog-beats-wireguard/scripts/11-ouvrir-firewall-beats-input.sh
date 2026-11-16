#!/usr/bin/env bash
# VM graylog-srv : ouverture du port 5044/TCP pour le Beats Input et contrôle du service.
# Source : mémoire ESGAE 2025-2026, page 47 (figure 15). L'Input se crée dans l'interface :
# System > Inputs > Beats > Launch new input : titre Beats-Input, bind 0.0.0.0, port 5044,
# 2 threads, TLS désactivé (le chiffrement est porté par WireGuard) ; vérifier l'état RUNNING.
set -euo pipefail

sudo ufw allow 5044/tcp
sudo ufw reload
sudo ufw status

sudo systemctl status --no-pager graylog-server
sudo ss -lntp | grep ':5044' || true

cat <<'MSG'
Vérifier dans Graylog que l'Input Beats-Input est RUNNING sur 0.0.0.0:5044.
La capture publiée ne montre pas cet écran : la réception des messages par Filebeat
et Winlogbeat (captures 17 et 19) constitue la preuve fonctionnelle de l'Input.
MSG
