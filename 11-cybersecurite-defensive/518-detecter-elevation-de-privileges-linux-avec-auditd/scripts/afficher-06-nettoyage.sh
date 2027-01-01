#!/bin/bash
# Capture 06 — nettoyage, contre-vérification et preuve figée.
set -uo pipefail
printf '\033[?25l'
echo
echo
echo '=== 11-518 · Nettoyage, contre-verification et preuve ==='
echo 'Retires : backdoor SUID, sudoers 90-support, support, cron soc-update, cap-id, regle tamper'
echo
echo "-- Controles apres nettoyage --"
echo "  sudoers.d : $(ls -A /etc/sudoers.d | tr '\n' ' ')"
echo "  cron.d    : $(ls /etc/cron.d | tr '\n' ' ')"
echo "  support   : $(id support 2>&1)"
echo "  backdoor  : $(ls /opt/soc-tools/suid-backdoor 2>&1)"
echo "  auditd    : $(systemctl is-active auditd) / $(systemctl is-enabled auditd)"
echo "  regles    : $(auditctl -l | wc -l) actives"
echo
runuser -u stagiaire -- bash -s <<'STAG' 2>&1
echo "-- Tentatives depuis stagiaire apres nettoyage --"
echo "  sudo     : $(sudo -n id 2>&1) [refuse]"
echo "  backdoor : $(/opt/soc-tools/suid-backdoor -p -c id 2>&1) [absent]"
STAG
echo
echo "-- Journal fige preserve : $(stat -c '%s octets' /var/log/audit/scenario-518.log) sha256 $(sha256sum /var/log/audit/scenario-518.log | cut -c1-32)"
echo "-- Synthese aureport (journal fige) --"
aureport --input /var/log/audit/scenario-518.log --key --summary 2>&1 | sed 's/^/  /'
