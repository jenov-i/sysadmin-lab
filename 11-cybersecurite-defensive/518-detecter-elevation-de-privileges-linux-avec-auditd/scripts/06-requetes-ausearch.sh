#!/bin/bash
# 06-requetes-ausearch.sh — requêtes brutes ausearch/aureport sur le journal figé.
# À exécuter en root sur lab-linux-04 après 05-figer-journal.sh.
set -uo pipefail
LOG=/var/log/audit/scenario-518.log

echo "== Requêtes ausearch et aureport sur le journal figé · $(date -Is) =="
echo "  journal : $LOG ($(wc -l < "$LOG") lignes, sha256 $(sha256sum "$LOG" | cut -c1-16)…)"
echo

echo "== aureport --key --summary =="
aureport --input "$LOG" --key --summary 2>&1 | sed 's/^/  /'
echo

echo "== aureport --auth --summary (connexions et authentifications) =="
aureport --input "$LOG" --auth --summary 2>&1 | head -20 | sed 's/^/  /'
echo

for key in priv_suid_exec priv_cred_change priv_cap_change sudoers_mod identity_mod cron_mod kernel_module audit_tamper xattr_mod perm_mod; do
  n=$(ausearch --input "$LOG" -k "$key" --format raw 2>/dev/null | grep -c '^type=SYSCALL')
  echo "== clé $key · $n événement(s) SYSCALL =="
  ausearch --input "$LOG" -i -k "$key" 2>/dev/null \
    | grep -E '^type=(SYSCALL|PROCTITLE|PATH|EXECVE|CWD)' \
    | head -n 8 \
    | cut -c1-200 \
    | sed 's/^/  /'
  echo
done

echo "== Marqueur USER de début de scénario (journal courant, avant rotation) =="
grep -ah 'DEBUT-SCENARIO-518' /var/log/audit/audit.log* 2>/dev/null | tail -3 | cut -c1-220 | sed 's/^/  /'
