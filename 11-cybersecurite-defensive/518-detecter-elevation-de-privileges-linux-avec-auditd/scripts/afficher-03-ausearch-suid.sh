#!/bin/bash
# Capture 03 — ausearch sur l'exécution SUID (journal figé).
set -uo pipefail
printf '\033[?25l'
echo
echo
echo '=== 11-518 · Detection : execution SUID (ausearch --format text) ==='
echo 'Journal : /var/log/audit/scenario-518.log  |  cle : priv_suid_exec'
echo
ausearch --input /var/log/audit/scenario-518.log -k priv_suid_exec --format text 2>/dev/null \
  | grep stagiaire \
  | sed -E 's/^At ([0-9:]+) [0-9/]+ /\1 /; s/ successfully / /; s/ unsuccessfully / ECHEC /' \
  | head -24 \
  | sed 's/^/  /'
