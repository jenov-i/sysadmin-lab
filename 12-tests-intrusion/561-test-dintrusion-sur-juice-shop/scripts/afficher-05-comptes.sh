#!/bin/bash
# Vue 5 — mot de passe administrateur faible et énumération des comptes.
set -uo pipefail
printf '\033[?25l'
echo
echo
bash /root/projet/scripts/08-comptes-faibles.sh
