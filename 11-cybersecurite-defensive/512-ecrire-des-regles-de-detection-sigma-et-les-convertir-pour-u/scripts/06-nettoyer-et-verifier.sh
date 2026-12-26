#!/bin/bash
# 06-nettoyer-et-verifier.sh — retire tous les artefacts du scénario 11-512
# (compte, sudoers, cron, commentaire authorized_keys, fichier de règle audit)
# et contre-vérifie l'état sain. Les preuves JSONL et captures sont conservées
# dans /var/tmp/512/preuves et /opt/512-sigma jusqu'à la restauration de la VM.
set -uo pipefail

echo "== Nettoyage et contre-vérification · $(date -Is) =="
echo "  hôte : $(hostname) · $(uname -sr)"
echo

echo "-- 1. Suppression des artefacts du scénario --"
if id soc-analyste >/dev/null 2>&1; then
  userdel -r soc-analyste 2>&1 | sed 's/^/  userdel : /' || true
  echo "  compte soc-analyste supprimé"
else
  echo "  compte soc-analyste déjà absent"
fi
rm -f /etc/sudoers.d/90-soc-512 /etc/cron.d/512-soc-test /etc/audit/rules.d/99-test-512.rules
sed -i '/# audit-512-test$/d' /home/test/.ssh/authorized_keys
echo "  fichiers 90-soc-512, 512-soc-test, 99-test-512.rules retirés"
echo "  commentaire '# audit-512-test' retiré de authorized_keys"
echo

echo "-- 2. Contre-vérifications --"
printf '  id soc-analyste              : '
if id soc-analyste >/dev/null 2>&1; then echo "PRÉSENT (ÉCHEC)"; else echo "absent (no such user)"; fi
printf '  getent passwd soc-analyste   : '
getent passwd soc-analyste >/dev/null 2>&1 && echo "PRÉSENT (ÉCHEC)" || echo "absent"
printf '  getent group soc-analyste    : '
getent group soc-analyste >/dev/null 2>&1 && echo "PRÉSENT (ÉCHEC)" || echo "absent"
for f in /etc/sudoers.d/90-soc-512 /etc/cron.d/512-soc-test /etc/audit/rules.d/99-test-512.rules; do
  printf '  %-28s : ' "$(basename "$f")"
  [ -e "$f" ] && echo "PRÉSENT (ÉCHEC)" || echo "absent"
done
printf '  commentaire authorized_keys  : '
N=$(grep -c '# audit-512-test' /home/test/.ssh/authorized_keys || true)
echo "$N occurrence(s)"
printf '  authorized_keys permissions  : '
stat -c '%a %U:%G %s octets' /home/test/.ssh/authorized_keys
printf '  clés SSH toujours valides    : '
grep -c '^ssh-' /home/test/.ssh/authorized_keys | sed 's/$/ clé(s) publique(s)/'
echo
visudo -cf /etc/sudoers 2>&1 | sed 's/^/  visudo -cf \/etc\/sudoers : /'
echo "  sudoers.d : $(ls -A /etc/sudoers.d | tr '\n' ' ')"
echo "  cron.d (fichiers 512) : $(ls /etc/cron.d | grep -c 512 || true) fichier(s)"
echo

echo "-- 3. État de la télémétrie et des règles Sigma --"
echo "  auditd : $(systemctl is-active auditd)"
echo "  règles audit chargées (projet 11-512, sans le fichier simulé) :"
auditctl -l | sed 's/^/    /'
echo "  fichiers de règles audit :"
ls -1 /etc/audit/rules.d | sed 's/^/    /'
echo "  règles Sigma déployées : $(find /opt/512-sigma/rules -maxdepth 1 -name '*.yml' | wc -l) dans /opt/512-sigma/rules"
echo "  conversions SIEM : $(ls /opt/512-sigma/conversions | tr '\n' ' ')"
echo "  preuves JSONL : $(ls /var/tmp/512/preuves/events | tr '\n' ' ')"
echo

echo "-- 4. Contrôle final du journal d'audit (les preuves restent figées) --"
echo "  fenêtre scénario : $(wc -l < /var/tmp/512/preuves/audit-scenario.log) lignes, $(stat -c %s /var/tmp/512/preuves/audit-scenario.log) octets"
echo "  fenêtre contrôle : $(wc -l < /var/tmp/512/preuves/audit-controle.log) lignes, $(stat -c %s /var/tmp/512/preuves/audit-controle.log) octets"
echo "  correspondances sigma : $(cat /var/tmp/512/preuves/matches/*.jsonl 2>/dev/null | wc -l) au total (scénario + contrôle)"
echo
echo "== État propre vérifié · $(date -Is) =="
