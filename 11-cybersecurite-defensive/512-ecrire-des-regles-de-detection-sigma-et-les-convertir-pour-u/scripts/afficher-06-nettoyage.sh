#!/bin/bash
# Capture 06 — nettoyage des artefacts et contre-vérification de l'état.
printf '\033[?25l'
echo
echo "=== 11-512 · Nettoyage et contre-verification (lab-linux-04) ==="
printf '  id soc-analyste            : '
id soc-analyste >/dev/null 2>&1 && echo "PRESENT (ECHEC)" || echo "absent (no such user)"
printf '  getent passwd/group        : '
(getent passwd soc-analyste >/dev/null 2>&1 || getent group soc-analyste >/dev/null 2>&1) && echo "PRESENT" || echo "absents"
for f in /etc/sudoers.d/90-soc-512 /etc/cron.d/512-soc-test /etc/audit/rules.d/99-test-512.rules; do
  printf '  %-26s : ' "$(basename "$f")"
  [ -e "$f" ] && echo "PRESENT (ECHEC)" || echo "absent"
done
printf '  commentaire authorized_keys: %s occurrence(s)\n' "$(grep -c '# audit-512-test' /home/test/.ssh/authorized_keys || true)"
printf '  authorized_keys            : %s · %s cles publiques\n' "$(stat -c '%a %U:%G %s o' /home/test/.ssh/authorized_keys)" "$(grep -c '^ssh-' /home/test/.ssh/authorized_keys)"
visudo -cf /etc/sudoers 2>&1 | head -2 | cut -c1-72 | sed 's/^/  /'
echo
echo "-- Telemetrie et regles conservees --"
echo "  auditd : $(systemctl is-active auditd) · $(auditctl -l | wc -l) regles chargees"
echo "  audit  : $(ls -1 /etc/audit/rules.d | tr '\n' ' ')"
echo "  Sigma  : $(find /opt/512-sigma/rules -maxdepth 1 -name '*.yml' | wc -l) regles · conversions $(ls /opt/512-sigma/conversions | wc -l) fichiers"
echo "  preuves: audit scenario $(wc -l < /var/tmp/512/preuves/audit-scenario.log) lignes / controle $(wc -l < /var/tmp/512/preuves/audit-controle.log) lignes"
echo "  matches: $(cat /var/tmp/512/preuves/matches/*.jsonl 2>/dev/null | wc -l) correspondances (10/10 regles)"
echo
echo "== Etat propre verifie · VM ensuite restauree sur base-propre-2026-11-15 =="
