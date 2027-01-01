#!/bin/bash
# Capture 03 — bannière réelle et connexion ops par clé.
set -uo pipefail

echo
echo "03 - Banniere affichee et connexion ops par cle"
echo
echo "-- /etc/issue.net --"
cat /etc/issue.net
echo
echo "-- connexion reelle ops@127.0.0.1 (cle ed25519) --"
ssh -p 22 -i /root/.ssh-lab-client/id_ed25519 -o IdentitiesOnly=yes \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/root/.ssh-lab-client/known_hosts \
  -o LogLevel=INFO -o BatchMode=yes \
  ops@127.0.0.1 'echo "  id=$(id -un) uid=$(id -u)"; echo "  hote=$(hostname)"; echo "  session=$SSH_CONNECTION"' 2>&1
echo "code=$?"
echo
echo "cle publique ops : $(ssh-keygen -lf /home/ops/.ssh/authorized_keys | awk '{print $2}')"
echo "mot de passe ops : $(passwd -S ops | awk '{print $2}')"
