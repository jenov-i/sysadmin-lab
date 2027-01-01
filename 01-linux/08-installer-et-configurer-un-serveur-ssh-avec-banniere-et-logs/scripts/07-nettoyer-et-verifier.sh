#!/bin/bash
# 07 — Nettoyage des clés privées de test et contre-vérification finale.
set -uo pipefail

echo "=== Nettoyage ==="
rm -rf /root/.ssh-lab-client
rm -f /root/.ssh-lab-journal-extrait.log /root/ssh-log-offset
echo "clé privée de test supprimée : $([ -e /root/.ssh-lab-client ] && echo NON || echo oui)"

echo
echo "-- aucune clé privée dans /root/projet ni dans /home/ops --"
find /root/projet /home/ops -type f \( -name 'id_*' -o -name '*.pem' \) 2>/dev/null || true
echo "fichiers clés privées trouvés : $(find /root/projet /home/ops -type f \( -name 'id_*' -o -name '*.pem' \) 2>/dev/null | wc -l)"

echo
echo "-- état final du service --"
echo "ssh     : enabled=$(systemctl is-enabled ssh) active=$(systemctl is-active ssh)"
echo "rsyslog : enabled=$(systemctl is-enabled rsyslog) active=$(systemctl is-active rsyslog)"
if sshd -t; then echo "sshd -t : OK"; else echo "sshd -t : ÉCHEC"; fi
sshd -T 2>/dev/null | grep -E '^(loglevel|syslogfacility|banner|permitrootlogin|passwordauthentication|pubkeyauthentication|maxauthtries|allowusers) ' | sed 's/^/  /'

echo
echo "-- configuration et preuves conservées --"
sha256sum /etc/ssh/sshd_config.d/10-lab-ssh.conf /etc/ssh/sshd_config /etc/issue.net /etc/rsyslog.d/10-ssh.conf | sed 's#/etc/#/etc/#'
ls -l /var/log/ssh/sshd.log
echo "lignes journal : $(wc -l < /var/log/ssh/sshd.log) — octets : $(stat -c%s /var/log/ssh/sshd.log)"
echo "compte ops : $(id ops) — mot de passe : $(passwd -S ops | awk '{print $2}')"
echo "clé publique ops autorisée : $(ssh-keygen -lf /home/ops/.ssh/authorized_keys | awk '{print $2}') — $(wc -l < /home/ops/.ssh/authorized_keys) ligne(s)"
echo
echo "terminé : $(date --iso-8601=seconds)"
