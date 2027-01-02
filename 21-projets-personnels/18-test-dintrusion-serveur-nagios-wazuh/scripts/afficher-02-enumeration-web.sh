#!/usr/bin/env bash
# Capture 02 — énumération web et interface Nagios (exécution réelle).
# Prérequis : NAGIOS_USER et NAGIOS_PASS dans l'environnement.
set -euo pipefail
TARGET="${TARGET:-192.168.99.12}"
: "${NAGIOS_USER:?définir NAGIOS_USER}"
: "${NAGIOS_PASS:?définir NAGIOS_PASS}"
WORDLIST="${WORDLIST:-/usr/share/wordlists/dirb/common.txt}"
printf '\033[H\033[2J'
echo "=== 21-18 · 02 — Énumération web : Nagios Core 4.5.14 ==="
echo "\$ gobuster dir -u http://${TARGET}/ -w common.txt -t 20"
gobuster dir -u "http://${TARGET}/" -w "${WORDLIST}" -t 20 --no-error -q 2>/dev/null \
  | grep -E "nagios|index\.html|server-status|cgi-bin" || true
echo
echo "\$ curl -s -o /dev/null -D - http://${TARGET}/nagios/ | head -5"
curl -s -m 8 -o /dev/null -D - "http://${TARGET}/nagios/" | sed -n '1,5p'
echo "\$ curl -s -u \"\$NAGIOS_USER:\$NAGIOS_PASS\" http://${TARGET}/nagios/main.php"
curl -s -m 8 -u "${NAGIOS_USER}:${NAGIOS_PASS}" "http://${TARGET}/nagios/main.php" \
  | grep -oE 'Version <b>4\.5\.14</b>' | head -1
echo "CGIs authentifiés :"
for p in status.cgi tac.cgi config.cgi extinfo.cgi cmd.cgi avail.cgi; do
  curl -s -m 8 -u "${NAGIOS_USER}:${NAGIOS_PASS}" -o /dev/null \
    -w "  ${p} -> HTTP %{http_code}\n" "http://${TARGET}/nagios/cgi-bin/${p}"
done
