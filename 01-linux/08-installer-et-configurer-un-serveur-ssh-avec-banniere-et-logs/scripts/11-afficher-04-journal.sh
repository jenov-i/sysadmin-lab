#!/bin/bash
# Capture 04 — extrait du journal dédié après les tests.
set -uo pipefail
LOG=/var/log/ssh/sshd.log

echo
echo "04 - Journal detaille /var/log/ssh/sshd.log (LogLevel VERBOSE)"
echo "lignes=$(wc -l < "$LOG") octets=$(stat -c%s "$LOG")"
echo

extrait() {
  local label="$1" motif="$2"
  echo "-- $label --"
  grep -E "$motif" "$LOG" | tail -n 1 \
    | sed -E 's/^[0-9-]+T([0-9:.]+)\+[0-9:]+ srv-ssh (sshd[^:]*):[[:space:]]+/\1 \2: /' \
    | fold -s -w 86
}

extrait "cle ops reconnue : empreinte et fichier" 'Accepted key .*found at /home/ops'
extrait "compte inconnu" 'Invalid user inconnu'
extrait "root refuse depuis 127.0.0.1" 'ROOT LOGIN REFUSED FROM 127\.0\.0\.1'
extrait "cle refusee pour ops" 'Failed publickey for ops'
extrait "MaxAuthTries 3 atteint" 'maximum authentication attempts exceeded'
extrait "root accepte depuis 10.0.2.2" 'Accepted publickey for root from 10\.0\.2\.2'
extrait "session PAM ouverte pour ops" 'session opened for user ops'
