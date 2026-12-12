#!/bin/bash
# 06-tester-alerte.sh — coupe node_exporter sur lab-linux-03, vérifie que
# Prometheus détecte la panne et qu'Alertmanager notifie le webhook de lab-linux-01.
# À exécuter depuis le poste d'administration.
set -uo pipefail

SSH_OPTS=(-i "$HOME/.ssh/id_ed25519"
          -o StrictHostKeyChecking=no
          -o UserKnownHostsFile=/dev/null
          -o ConnectTimeout=8
          -o LogLevel=ERROR)
SRV=192.168.99.12
WEB=192.168.99.11
CIBLE=192.168.99.13

run() { local ip="$1"; shift; ssh "${SSH_OPTS[@]}" "test@$ip" "$@"; }
prom() { run "$SRV" "curl -s $1"; }

echo "==== test d'alerte $(date -Is) ===="
run "$WEB" "sudo truncate -s 0 /var/log/alertes-webhook.log; echo journal webhook vidé"

echo "== 1. arrêt de node_exporter sur lab-linux-03 =="
run "$CIBLE" "sudo systemctl stop prometheus-node-exporter; systemctl is-active prometheus-node-exporter || true"

echo "== 2. attente de la détection et de la notification (55 s) =="
sleep 55

echo "== 3. état des cibles vu par Prometheus =="
prom 'http://127.0.0.1:9090/api/v1/query?query=up' \
  | jq -r '.data.result[] | "\(.metric.hostname // "-") up=\(.value[1])"'

echo
echo "== 4. alertes actives =="
prom 'http://127.0.0.1:9090/api/v1/alerts' \
  | jq -r '.data.alerts[]? | "\(.labels.alertname)  hôte=\(.labels.hostname)  état=\(.state)  depuis=\(.activeAt)"'

echo
echo "== 5. alertes reçues par Alertmanager =="
prom 'http://127.0.0.1:9093/api/v2/alerts' \
  | jq -r '.[] | "\(.labels.alertname)  hôte=\(.labels.hostname)  statut=\(.status.state)  récepteur=\(.receivers[0].name // "-")"'

echo
echo "== 6. notifications reçues par le webhook de lab-linux-01 =="
run "$WEB" "sudo tail -3 /var/log/alertes-webhook.log" | sed 's/^/  /'

echo
echo "== 7. remise en service de node_exporter =="
run "$CIBLE" "sudo systemctl start prometheus-node-exporter; systemctl is-active prometheus-node-exporter"

echo "== 8. attente de la résolution (35 s) =="
sleep 35
prom 'http://127.0.0.1:9090/api/v1/query?query=up' \
  | jq -r '.data.result[] | select(.metric.hostname=="lab-linux-03") | "lab-linux-03 up=\(.value[1])"'

echo
echo "== 9. dernière notification (résolution) =="
run "$WEB" "sudo tail -1 /var/log/alertes-webhook.log" | sed 's/^/  /'
