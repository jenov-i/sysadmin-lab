#!/usr/bin/env bash
# Règles UFW documentées dans le rapport (p. 16) — serveur Ubuntu 192.168.50.10
# Réseau Host-Only VMnet1 192.168.50.0/24.
set -euo pipefail

sudo ufw status || true
sudo ufw default deny incoming
sudo ufw default allow outgoing

# SSH — administration (depuis le sous-réseau)
sudo ufw allow from 192.168.50.0/24 to any port 22 proto tcp

# noVNC — accès clients (port 6080 uniquement)
sudo ufw allow from 192.168.50.0/24 to any port 6080 proto tcp

# VNC brut — restreindre à l'hôte (192.168.50.1) uniquement
sudo ufw allow from 192.168.50.1 to any port 5900 proto tcp

sudo ufw --force enable
sudo ufw status verbose
