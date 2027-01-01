#!/bin/bash
# 04 — Extrait le journal SSH dédié produit pendant les tests.
set -uo pipefail

LOG=/var/log/ssh/sshd.log
OFFSET=$(cat /root/ssh-log-offset 2>/dev/null || echo 0)

echo "=== Journal dédié ==="
ls -l "$LOG"
echo "lignes : $(wc -l < "$LOG")"
echo "octets : $(stat -c%s "$LOG")"
echo "offset avant tests : $OFFSET"
echo
echo "=== Empreinte SHA-256 du journal complet ==="
sha256sum "$LOG"
echo
echo "=== Extrait réel depuis le début des tests ==="
tail -n +$((OFFSET + 1)) "$LOG" | tee /root/ssh-lab-journal-extrait.log
echo
echo "lignes dans l'extrait : $(wc -l < /root/ssh-lab-journal-extrait.log)"
echo "terminé : $(date --iso-8601=seconds)"
