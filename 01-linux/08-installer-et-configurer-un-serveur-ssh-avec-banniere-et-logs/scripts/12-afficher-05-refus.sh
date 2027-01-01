#!/bin/bash
# Capture 05 — bilan des refus et tentatives.
set -uo pipefail

echo
echo "05 - Refus et tentatives (bilan des tests reels)"
echo
tr -d '\r' < /root/ssh-lab-bilan.txt | fold -s -w 86
echo
echo "-- regles appliquees --"
sshd -T 2>/dev/null | grep -E '^(permitrootlogin|passwordauthentication|pubkeyauthentication|maxauthtries|allowusers) ' | sed 's/^/  /'
sshd -T -C user=root,addr=10.0.2.2,host=admin.lab 2>/dev/null | grep '^permitrootlogin ' | sed 's/^/  Match 10.0.2.2 : /'
