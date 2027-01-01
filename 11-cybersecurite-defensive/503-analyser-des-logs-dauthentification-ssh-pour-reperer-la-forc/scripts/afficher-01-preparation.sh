#!/bin/bash
# Capture 01 — cible préparée et configuration SSH relevée (vue console).
set -uo pipefail
echo
echo "=== 11-503 · Cible preparee pour la simulation (lab-linux-04, 2027-01-01) ==="
echo "Hote   : $(hostname) · $(uname -sr)"
echo "OS     : $(lsb_release -ds 2>/dev/null || grep PRETTY_NAME /etc/os-release | cut -d= -f2)"
echo
echo "-- Configuration sshd active (sshd -T) --"
sshd -T 2>/dev/null | grep -Ei '^(passwordauthentication|pubkeyauthentication|kbdinteractiveauthentication|permitrootlogin|maxauthtries|logingracetime|maxstartups) ' | sed 's/^/  /'
echo
echo "-- Journal /var/log/auth.log apres la simulation --"
echo "  lignes : $(wc -l < /var/log/auth.log)  |  octets : $(stat -c %s /var/log/auth.log)"
echo "  sha256 : $(sha256sum /var/log/auth.log | cut -c1-32)..."
echo "  marqueur et debut de rafale :"
grep -E 'MARQUEUR|Failed password' /var/log/auth.log | head -4 | sed -E 's/^Jan +1 ([0-9:]+) lab-linux-04 (sshd\[[0-9]+\]|ssh-503): /\1 /; s/ port [0-9]+//' | cut -c1-88 | sed 's/^/    /'
echo
echo "-- Compte de test --"
id victime 2>/dev/null | sed 's/^/  /'
echo "  mot de passe aleatoire : /root/.503-mot-de-passe (600, hors journal)"
