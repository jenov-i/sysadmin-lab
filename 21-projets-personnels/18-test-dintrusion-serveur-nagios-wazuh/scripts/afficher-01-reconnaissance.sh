#!/usr/bin/env bash
# Capture 01 — reconnaissance des services exposés (exécution réelle, sortie courte).
set -euo pipefail
TARGET="${TARGET:-192.168.99.12}"
printf '\033[H\033[2J'
echo "=== 21-18 · 01 — Reconnaissance des services exposés ==="
echo "\$ nmap -Pn -sT -sV --version-light -p 22,80,1514,1515,8443,55000 ${TARGET}"
nmap -Pn -sT -sV --version-light -p 22,80,1514,1515,8443,55000 "${TARGET}" 2>/dev/null \
  | grep -E 'Nmap scan report|Host is up|^PORT|^[0-9]+/tcp'
echo
echo "\$ curl -sk -o /dev/null -w 'Dashboard 8443 -> HTTP %{http_code}\\n' https://${TARGET}:8443/"
curl -sk -m 8 -o /dev/null -w "Dashboard 8443 -> HTTP %{http_code}\n" "https://${TARGET}:8443/" || true
echo "\$ curl -sk -o /dev/null -w 'API Wazuh 55000 -> HTTP %{http_code}\\n' https://${TARGET}:55000/"
curl -sk -m 8 -o /dev/null -w "API Wazuh 55000 -> HTTP %{http_code}\n" "https://${TARGET}:55000/" || true
