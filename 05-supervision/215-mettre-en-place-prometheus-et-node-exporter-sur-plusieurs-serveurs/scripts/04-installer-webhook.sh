#!/bin/bash
# 04-installer-webhook.sh — récepteur d'alertes sur lab-linux-01.
# Usage : sudo bash 04-installer-webhook.sh /tmp/prometheus-bundle
set -euo pipefail

BUNDLE="${1:-/tmp/prometheus-bundle}"

echo "== Répertoire et script =="
install -d -m 0755 /opt/webhook-alertes
install -m 0755 "$BUNDLE/recepteur.py" /opt/webhook-alertes/recepteur.py

echo "== Service systemd =="
install -m 0644 "$BUNDLE/webhook-alertes.service" /etc/systemd/system/webhook-alertes.service
systemctl daemon-reload
systemctl enable --now webhook-alertes
systemctl restart webhook-alertes
sleep 2

systemctl is-active webhook-alertes
ss -tlnp | grep 5001

echo "== Test local du récepteur =="
: > /var/log/alertes-webhook.log
curl -s -X POST -H 'Content-Type: application/json' \
  -d '{"receiver":"test-local","status":"firing","alerts":[]}' \
  http://127.0.0.1:5001/alerts
echo
tail -1 /var/log/alertes-webhook.log
