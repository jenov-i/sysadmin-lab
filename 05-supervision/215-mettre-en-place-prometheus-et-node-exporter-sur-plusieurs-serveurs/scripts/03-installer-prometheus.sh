#!/bin/bash
# 03-installer-prometheus.sh — Prometheus + Alertmanager sur lab-linux-02.
# Usage : sudo bash 03-installer-prometheus.sh /tmp/prometheus-bundle
set -euo pipefail

BUNDLE="${1:-/tmp/prometheus-bundle}"

export DEBIAN_FRONTEND=noninteractive
echo "== Paquets =="
apt-get update -qq
apt-get install -y -qq prometheus prometheus-alertmanager

echo "== Configuration =="
install -d -m 0755 /etc/prometheus/rules
install -m 0644 "$BUNDLE/prometheus.yml"    /etc/prometheus/prometheus.yml
install -m 0644 "$BUNDLE/labo.yml"          /etc/prometheus/rules/labo.yml
install -m 0644 "$BUNDLE/alertmanager.yml"  /etc/prometheus/alertmanager.yml

promtool check config /etc/prometheus/prometheus.yml
promtool check rules /etc/prometheus/rules/labo.yml
amtool check-config /etc/prometheus/alertmanager.yml

echo "== Démarrage =="
systemctl enable --now prometheus prometheus-alertmanager
systemctl restart prometheus prometheus-alertmanager
sleep 4

systemctl is-active prometheus prometheus-alertmanager
ss -tlnp | grep -E ':(9090|9093)\b'

echo "== Santé =="
curl -s http://127.0.0.1:9090/-/healthy; echo
curl -s http://127.0.0.1:9093/-/healthy; echo

echo "== Versions =="
prometheus --version 2>&1 | head -1
prometheus-alertmanager --version 2>&1 | head -1
