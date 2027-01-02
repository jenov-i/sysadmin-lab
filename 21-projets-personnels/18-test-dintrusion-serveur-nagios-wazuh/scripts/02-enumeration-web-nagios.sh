#!/usr/bin/env bash
# 02 — Énumération web : Apache, interface Nagios Core protégée par Basic Auth et CGIs.
# Prérequis : NAGIOS_USER et NAGIOS_PASS définis dans l'environnement.
# Usage : NAGIOS_USER=nagiosadmin NAGIOS_PASS=... ./02-enumeration-web-nagios.sh
set -euo pipefail

TARGET="${TARGET:-192.168.99.12}"
: "${NAGIOS_USER:?définir NAGIOS_USER}"
: "${NAGIOS_PASS:?définir NAGIOS_PASS}"
WORDLIST="${WORDLIST:-/usr/share/wordlists/dirb/common.txt}"

echo "# $(date -Is) — énumération web : Apache, /nagios et CGIs"
if command -v gobuster >/dev/null 2>&1 && [[ -f "${WORDLIST}" ]]; then
  echo "\$ gobuster dir -u http://${TARGET}/ -w ${WORDLIST} -t 20"
  gobuster dir -u "http://${TARGET}/" -w "${WORDLIST}" -t 20 --no-error -q || true
fi

echo
echo "\$ curl -s -D - -o /dev/null http://${TARGET}/"
curl -s -m 10 -D - -o /dev/null "http://${TARGET}/" | sed -n '1,4p'

echo
echo "\$ curl -s -o /dev/null -D - http://${TARGET}/nagios/"
curl -s -m 10 -o /dev/null -D - "http://${TARGET}/nagios/" | sed -n '1,7p'

echo
echo "\$ curl -s -u \"\$NAGIOS_USER:\$NAGIOS_PASS\" ... http://${TARGET}/nagios/"
curl -s -m 10 -u "${NAGIOS_USER}:${NAGIOS_PASS}" -o /dev/null \
  -w "HTTP %{http_code} — %{size_download} octets\n" "http://${TARGET}/nagios/"
curl -s -m 10 -u "${NAGIOS_USER}:${NAGIOS_PASS}" "http://${TARGET}/nagios/main.php" \
  | grep -oE 'Version <b>4\.[0-9.]+</b>|4\.5\.14' | head -2 || true

echo
echo "## CGIs accessibles avec le compte ${NAGIOS_USER}"
for p in status.cgi tac.cgi config.cgi extinfo.cgi cmd.cgi avail.cgi trends.cgi histogram.cgi; do
  curl -s -m 8 -u "${NAGIOS_USER}:${NAGIOS_PASS}" -o /dev/null \
    -w "${p} -> HTTP %{http_code} (%{size_download} octets)\n" \
    "http://${TARGET}/nagios/cgi-bin/${p}"
done
