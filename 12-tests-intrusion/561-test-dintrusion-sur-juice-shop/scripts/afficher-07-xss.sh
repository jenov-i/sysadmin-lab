#!/bin/bash
# Vue 7 — XSS exécuté dans un navigateur et en-têtes de sécurité manquants.
set -uo pipefail
printf '\033[?25l'
echo
echo
bash /root/projet/scripts/10-xss-entetes.sh
