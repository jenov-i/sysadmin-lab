#!/bin/bash
# 08-tester-file-attente.sh — coupe le serveur, journalise côté client, puis
# vérifie le rejeu des messages après redémarrage.
# À exécuter depuis le poste d'administration (accès SSH par clé aux VM).
set -uo pipefail

SSH_OPTS=(-i "$HOME/.ssh/id_ed25519"
          -o StrictHostKeyChecking=no
          -o UserKnownHostsFile=/dev/null
          -o ConnectTimeout=8
          -o LogLevel=ERROR)
IP_SRV=192.168.99.12
IP_CLI=192.168.99.11

run() { local ip="$1"; shift; ssh "${SSH_OPTS[@]}" "test@$ip" "$@"; }

echo "==== test de la file d'attente $(date -Is) ===="

echo "== 1. arrêt de rsyslog sur le serveur =="
run "$IP_SRV" "sudo systemctl stop rsyslog.service syslog.socket; sleep 1; systemctl is-active rsyslog || true; ss -tln | grep 6514 || echo 'aucun écouteur 6514'"

echo "== 2. messages émis depuis lab-linux-01 pendant la panne =="
for n in 1 2 3; do
  run "$IP_CLI" "logger -p local0.warning -t panne-test 'message $n emis pendant la panne'"
  echo "  message $n envoyé (code $?)"
done
sleep 2

echo "== 3. état du client pendant la panne =="
run "$IP_CLI" "systemctl is-active rsyslog; ss -tnp | grep 6514 || echo 'aucune connexion vers 6514'"

echo "== 4. redémarrage du serveur =="
run "$IP_SRV" "sudo systemctl start syslog.socket rsyslog.service; sleep 1; systemctl is-active rsyslog"

echo "== 5. attente du rejeu (12 s) =="
sleep 12

echo "== 6. messages reçus après la reprise =="
run "$IP_SRV" "sudo bash -c \"grep -h panne-test /var/log/remote/lab-linux-01/*.log | tail -3\""
