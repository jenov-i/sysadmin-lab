#!/bin/bash
# 02b — navigateur sans interface pour prouver l’exécution d’un XSS.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

echo "=== Installation ==="
apt-get install -y -qq chromium chromium-driver >/tmp/apt-navigateur.log 2>&1
echo "  paquets installés (détail : /tmp/apt-navigateur.log)"

echo
echo "=== Versions ==="
printf '  chromium         %s\n' "$(chromium --version | awk '{print $2}')"
printf '  chromedriver     %s\n' "$(chromedriver --version | awk '{print $2}')"
