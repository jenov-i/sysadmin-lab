#!/bin/bash
# Prépare les 4 VM du lab : dépose l'outil VLSM et le plan de référence
# dans /tmp/vlsm. À lancer depuis le poste d'administration (clé ed25519,
# compte test). Les VM sont lab-linux-01 à lab-linux-04 (.11 à .14).
set -euo pipefail

RACINE="$(cd "$(dirname "$0")/.." && pwd)"
OPTIONS=(-i "$HOME/.ssh/id_ed25519" -o BatchMode=yes -o ConnectTimeout=5
         -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR)

for ip in 192.168.99.11 192.168.99.12 192.168.99.13 192.168.99.14; do
  ssh "${OPTIONS[@]}" "test@$ip" "rm -rf /tmp/vlsm && mkdir -p /tmp/vlsm"
  scp -q "${OPTIONS[@]}" \
      "$RACINE/scripts/vlsm.py" \
      "$RACINE/configs/besoins-vlsm.json" \
      "$RACINE/configs/plan-adressage.json" \
      "test@$ip:/tmp/vlsm/"
  echo "== $ip =="
  ssh "${OPTIONS[@]}" "test@$ip" "ls -l /tmp/vlsm; sha256sum /tmp/vlsm/plan-adressage.json"
done
