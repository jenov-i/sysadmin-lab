#!/bin/bash
# Vue 3 — l'authentification elle-même, vue des trois côtés.
set -uo pipefail
printf '\033[?25l'   # curseur masqué pour la capture
echo
echo

echo '--- supplicant (namespace client) ---'
grep -E 'EAP-STARTED|EAP-SUCCESS' /var/log/dot1x/wpa-alice.log 2>/dev/null \
    | tail -2 | cut -c1-88 | sed 's/^/  /'
echo
echo '--- authentificateur (hostapd) ---'
journalctl -u hostapd --since '-2 minutes' --no-pager -o cat 2>/dev/null \
    | grep 'authenticated - EAP' | tail -1 | cut -c1-88 | sed 's/^/  /'
echo
echo '--- serveur RADIUS : FreeRADIUS et LDAP ---'
grep 'Login OK' /var/log/freeradius/radius.log 2>/dev/null \
    | tail -2 | cut -c1-88 | sed 's/^/  /'
echo
echo "--- ce que l'échange prouve ---"
echo '  EAPOL  le supplicant contacte 01:80:c2:00:00:03'
echo '  EAP    hostapd relaie vers FreeRADIUS (EAP-TTLS, type 21)'
echo '  TTLS   le mot de passe voyage dans le tunnel'
echo '  LDAP   bind uid=alice,ou=people,dc=lab,dc=local réussi'
echo '  RADIUS Access-Accept : le port peut être ouvert'
