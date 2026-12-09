#!/bin/bash
# Capture 04 — ausearch sur les fichiers sensibles, cron, module et audit.
set -uo pipefail
printf '\033[?25l'
echo
echo
echo '=== 11-518 · Detection : fichiers, cron, module, audit (journal fige) ==='
echo
for spec in sudoers_mod identity_mod cron_mod kernel_module audit_tamper xattr_mod; do
  out=$(ausearch --input /var/log/audit/scenario-518.log -k "$spec" --format text 2>/dev/null \
        | grep stagiaire \
        | sed -E 's/^At ([0-9:]+) [0-9/]+ /\1 /; s/ successfully / /; s/ unsuccessfully / ECHEC /; s/changed-file-permissions-of/chmod/g; s/changed-file-attributes-of/setxattr/g; s#using /opt/soc-tools/suid-backdoor#via suid-backdoor#g')
  n=$(printf '%s\n' "$out" | grep -c .)
  echo "-- $spec : $n evenement(s) --"
  printf '%s\n' "$out" | head -8 | sed 's/^/  /'
done
