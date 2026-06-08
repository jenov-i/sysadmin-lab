#!/bin/bash
# 01 — état de la VM avant installation.
set -euo pipefail

echo "=== Système ==="
. /etc/os-release
echo "  $PRETTY_NAME — noyau $(uname -r)"
echo "  python3 $(python3 -V 2>&1 | cut -d' ' -f2)"

echo
echo "=== Outils déjà présents ==="
for c in ip nft hostapd freeradius wpa_supplicant ldapsearch; do
    printf '  %-14s %s\n' "$c" "$(command -v "$c" 2>/dev/null || echo absent)"
done

echo
echo "=== Réseau de la VM (QEMU user) ==="
ip -brief addr show scope global | sed 's/^/  /'

echo
echo "=== Dépôt Debian joignable ==="
curl -sS -o /dev/null -w '  deb.debian.org : HTTP %{http_code}\n' \
    http://deb.debian.org/debian/dists/trixie/Release
