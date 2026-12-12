#!/bin/bash
# 08-nettoyer-et-verifier.sh — retire les artefacts de la simulation et contre-vérifie.
# À exécuter en root sur lab-linux-04 après le gel du journal.
set -uo pipefail

echo "== Nettoyage et contre-vérification · $(date -Is) =="
echo

echo "-- État avant nettoyage --"
for f in /etc/sudoers.d/90-support /etc/cron.d/soc-update /opt/soc-tools/cap-id /opt/soc-tools/suid-backdoor /etc/audit/rules.d/99-tamper.rules; do
  if [ -e "$f" ]; then
    echo "  présent : $(stat -c '%A %U:%G %n' "$f")"
  else
    echo "  absent  : $f"
  fi
done
echo "  support : $(id support 2>&1)"
echo

echo "-- Suppression des artefacts de l'attaque --"
rm -f /etc/sudoers.d/90-support /etc/cron.d/soc-update /opt/soc-tools/cap-id /opt/soc-tools/suid-backdoor
rm -f /etc/audit/rules.d/99-tamper.rules /tmp/evil.ko /tmp/soc-cron-run.txt
rmdir /opt/soc-tools 2>/dev/null || true
if id support >/dev/null 2>&1; then
  userdel -r support 2>&1 | sed 's/^/  /'
fi
echo "  artefacts supprimés"
echo

echo "-- Contrôles après nettoyage --"
echo "  sudoers.d    : $(ls -A /etc/sudoers.d | tr '\n' ' ')"
echo "  visudo       : $(visudo -cf /etc/sudoers 2>&1 | tail -1)"
echo "  cron.d       : $(ls /etc/cron.d | tr '\n' ' ')"
echo "  support      : $(id support 2>&1)"
echo "  backdoor     : $(ls -l /opt/soc-tools/suid-backdoor 2>&1)"
echo "  /opt/soc-tools : $(ls -ld /opt/soc-tools 2>&1)"
echo "  capacités /opt : $(getcap -r /opt 2>/dev/null | wc -l)"
echo "  tamper       : $(ls -l /etc/audit/rules.d/99-tamper.rules 2>&1)"
echo

echo "-- Contre-vérification depuis stagiaire --"
runuser -u stagiaire -- bash -s <<'STAG' 2>&1 | sed 's/^/  /'
echo "identité   : $(id)"
echo -n "sudo       : "; sudo -n id 2>&1; echo " (code $?)"
echo -n "backdoor   : "; /opt/soc-tools/suid-backdoor -p -c id 2>&1; echo " (code $?)"
STAG
echo

echo "-- Le moteur d'audit et les preuves restent intacts --"
echo "  auditd : $(systemctl is-active auditd) / $(systemctl is-enabled auditd)"
echo "  règles actives : $(auditctl -l | wc -l)"
echo "  auditctl -s : $(auditctl -s | grep -E 'enabled|lost' | tr '\n' ' ')"
echo "  journal figé : $(stat -c '%s octets, %A' /var/log/audit/scenario-518.log)"
echo "  sha256       : $(sha256sum /var/log/audit/scenario-518.log | cut -d' ' -f1)"
echo "  clés figées  : $(aureport --input /var/log/audit/scenario-518.log --key --summary 2>/dev/null | awk 'NR>5 {print $2}' | sort -u | tr '\n' ' ')"
echo "  règles fichier : $(stat -c '%A %U:%G %s octets %n' /etc/audit/rules.d/55-soc-privileges.rules)"
