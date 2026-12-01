#!/bin/bash
# site-web.sh — petit site de démonstration hébergé dans le réseau local du site.
#
# Lit /etc/site-web.env (SITE_HOST_IP) et sert /srv/site sur le port 8080 dans
# le namespace « hote ». Accessible uniquement depuis les autres sites via le
# tunnel WireGuard : c'est la preuve du routage inter-sites.

set -euo pipefail

# shellcheck source=/dev/null
source /etc/site-web.env

exec ip netns exec hote \
    python3 -m http.server 8080 --bind "${SITE_HOST_IP}" --directory /srv/site
