#!/usr/bin/env bash
# 01 — Reconnaissance des services exposés par lab-linux-02 (192.168.99.12).
# Usage : ./01-reconnaissance-services.sh
set -euo pipefail

TARGET="${TARGET:-192.168.99.12}"
PORTS="${PORTS:-22,80,1514,1515,8443,55000}"

echo "# $(date -Is) — reconnaissance des services exposés"
echo "\$ nmap -Pn -sT -sV -sC -p ${PORTS} ${TARGET}"
nmap -Pn -sT -sV -sC -p "${PORTS}" --version-light "${TARGET}"

echo
echo "## Bannières HTTP/HTTPS"
for url in "http://${TARGET}/" "http://${TARGET}/nagios/" \
           "https://${TARGET}:8443/" "https://${TARGET}:55000/"; do
  echo "\$ curl -sk -D - -o /dev/null ${url}"
  curl -sk -m 8 -D - -o /dev/null "${url}" | sed -n '1,8p' || true
  echo
done
