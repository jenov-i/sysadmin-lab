#!/usr/bin/env bash
# 12-generer-secret-partage.sh — génère un secret partagé RADIUS aléatoire.
# Le secret doit être identique dans clients.conf (FreeRADIUS) et dans
# pfSense > System > User Manager > Authentication Servers > Shared Secret.
set -euo pipefail

if command -v openssl >/dev/null 2>&1; then
  openssl rand -hex 32
elif command -v pwgen >/dev/null 2>&1; then
  pwgen -N 1 -s 48
else
  echo "Installer openssl ou pwgen." >&2
  exit 1
fi
