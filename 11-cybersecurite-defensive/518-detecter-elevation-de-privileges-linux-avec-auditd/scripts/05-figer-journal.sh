#!/bin/bash
# 05-figer-journal.sh — fige le journal issu du scénario avant les requêtes et le nettoyage.
# À exécuter en root sur lab-linux-04 juste après 04-simuler-attaques.sh.
set -uo pipefail

echo "== Gel du journal d'audit · $(date -Is) =="
echo "  hôte : $(hostname) · $(uname -sr)"
echo

echo "== Rotation du journal courant =="
service auditd rotate 2>&1 | sed 's/^/  /'
sleep 1
ls -la /var/log/audit/ | sed 's/^/  /'
echo

echo "== Copie figée du scénario =="
cp -a /var/log/audit/audit.log.1 /var/log/audit/scenario-518.log
chown root:adm /var/log/audit/scenario-518.log
chmod 640 /var/log/audit/scenario-518.log
echo "  fichier : $(stat -c '%A %U:%G %s octets %n' /var/log/audit/scenario-518.log)"
echo "  lignes  : $(wc -l < /var/log/audit/scenario-518.log)"
echo "  sha256  : $(sha256sum /var/log/audit/scenario-518.log | cut -d' ' -f1)"
echo

echo "== Événements par clé (aureport) =="
aureport --input /var/log/audit/scenario-518.log --key --summary 2>&1 | sed 's/^/  /'
echo

echo "== Règles actives au moment du gel =="
auditctl -l | wc -l | sed 's/^/  règles actives : /'
auditctl -s | grep -E 'enabled|pid|lost|backlog_limit' | sed 's/^/  /'
