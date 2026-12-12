#!/bin/bash
# 01-installer-auditd.sh — installe et active auditd sur lab-linux-04.
# À exécuter en root sur la VM (Ubuntu 22.04.5).
set -uo pipefail

echo "== Installation d'auditd · $(date -Is) =="
echo "  hôte : $(hostname) · $(uname -sr)"
echo "  OS   : $(lsb_release -ds 2>/dev/null || grep PRETTY_NAME /etc/os-release)"
echo

echo "== État avant installation =="
dpkg -l auditd 2>/dev/null | tail -2 || true
echo "  auditctl  : $(command -v auditctl || echo absent)"
echo "  ausearch  : $(command -v ausearch || echo absent)"
echo "  auditd    : $(command -v auditd || echo absent)"
echo "  service   : $(systemctl is-active auditd 2>&1 || true)"
echo "  règles    : $(ls /etc/audit/rules.d/ 2>/dev/null | tr '\n' ' ')"
echo

echo "== Mise à jour des dépôts et installation =="
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y auditd 2>&1 | tail -12
echo

echo "== Versions et service =="
echo "  paquet : $(dpkg-query -W -f='${Package} ${Version}\n' auditd)"
echo "  auditd : $(auditd --version 2>&1 | head -1)"
echo "  auditctl : $(auditctl --version 2>&1 | head -1)"
systemctl enable auditd 2>&1 | tail -2
service auditd start 2>&1 | tail -3 || true
sleep 1
echo "  service : $(systemctl is-active auditd) / $(systemctl is-enabled auditd)"
echo "  règles chargées : $(auditctl -l | wc -l)"
echo

echo "== État du moteur d'audit =="
auditctl -s | sed 's/^/  /'
