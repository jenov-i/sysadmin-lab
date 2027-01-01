#!/bin/bash
# 02-deployer-collecte.sh — déploie les 10 règles Sigma et les règles auditd
# qui produiront les journaux réels, puis repart d'un audit.log propre.
# Prérequis : /tmp/512-configs/ contient auditd-soc.rules et rules/*.yml.
set -uo pipefail
SRC=/tmp/512-configs
SIG=/home/test/sigma-venv/bin/sigma

echo "== Déploiement des règles Sigma et de la télémétrie auditd · $(date -Is) =="
echo "  hôte : $(hostname) · $(uname -sr)"
echo

echo "-- 1. Règles Sigma (10 fichiers) --"
install -d -o root -g root -m 755 /opt/512-sigma/rules
install -o root -g root -m 644 "$SRC"/rules/*.yml /opt/512-sigma/rules/
ls -1 /opt/512-sigma/rules | sed 's/^/  /'
echo "  total : $(find /opt/512-sigma/rules -maxdepth 1 -name '*.yml' | wc -l) règles YAML"
echo "  contrôle de lecture par sigma-cli :"
"$SIG" convert -t splunk --without-pipeline /opt/512-sigma/rules >/tmp/512-splunk-check.txt 2>/tmp/512-splunk-check.err
echo "  code conversion Splunk : $? · $(grep -c . /tmp/512-splunk-check.txt) requêtes produites"
sed -n '1,6p' /tmp/512-splunk-check.err | sed 's/^/    /'
echo

echo "-- 2. Règles auditd de collecte --"
install -o root -g root -m 640 "$SRC/auditd-soc.rules" /etc/audit/rules.d/99-soc-512.rules
echo "  /etc/audit/rules.d/99-soc-512.rules : $(stat -c '%s octets, %A %U:%G' /etc/audit/rules.d/99-soc-512.rules)"
sed -n '3,7p' /etc/audit/rules.d/99-soc-512.rules | sed 's/^/    /'
echo

echo "-- 3. Rechargement propre d'auditd --"
auditctl -D 2>/dev/null || true
systemctl stop auditd 2>/dev/null || true
rm -f /var/log/audit/audit.log /var/log/audit/audit.log.[0-9]*
systemctl start auditd
sleep 1
augenrules --load 2>&1 | tail -4 | sed 's/^/  /'
echo "  auditd : $(systemctl is-active auditd)"
echo "  règles chargées :"
auditctl -l | sed 's/^/    /'
echo

echo "-- 4. Préparation du dossier de preuves --"
mkdir -p /var/tmp/512/preuves
echo "  /var/tmp/512/preuves prêt"
echo "  version sigma : $("$SIG" version 2>&1 | head -1)"
echo "  versions : $(dpkg-query -W -f='auditd=${Version}\n' auditd 2>/dev/null | head -1) · python $(/home/test/sigma-venv/bin/python --version 2>&1 | cut -d' ' -f2)"
echo
echo "== Fin du déploiement · $(date -Is) =="
