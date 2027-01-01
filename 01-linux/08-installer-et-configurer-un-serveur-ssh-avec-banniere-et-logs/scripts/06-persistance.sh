#!/bin/bash
# 06 — Après redémarrage : services, configuration, journal et nouvelle connexion.
set -uo pipefail
. /etc/os-release
SSH_BASE=(ssh -p 22 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5)

echo "=== Après redémarrage ==="
echo "démarrage : $(uptime -s)   maintenant : $(date --iso-8601=seconds)"
echo "système   : $PRETTY_NAME — noyau $(uname -r)"
echo "hôte      : $(hostname) — IP $(hostname -I | awk '{print $1}')"
echo
echo "services : ssh $(systemctl is-enabled ssh)/$(systemctl is-active ssh) · rsyslog $(systemctl is-enabled rsyslog)/$(systemctl is-active rsyslog)"
ss -tlnp 2>/dev/null | grep -E ':22[[:space:]]' || true
echo
echo "-- configuration toujours prise en compte --"
if sshd -t; then echo "sshd -t : OK"; else echo "sshd -t : ÉCHEC"; fi
sshd -T 2>/dev/null | grep -E '^(loglevel|syslogfacility|banner|permitrootlogin|passwordauthentication|pubkeyauthentication|kbdinteractiveauthentication|maxauthtries|allowusers|clientaliveinterval|clientalivecountmax|logingracetime) ' | sed 's/^/  /'
echo
echo "-- fichiers et clés --"
ls -l /etc/issue.net /etc/ssh/sshd_config.d/10-lab-ssh.conf /etc/rsyslog.d/10-ssh.conf
echo "clé ops : $(wc -l < /home/ops/.ssh/authorized_keys) ligne(s) — $(ssh-keygen -lf /home/ops/.ssh/authorized_keys | awk '{print $2}')"
echo
echo "-- journal dédié persistant --"
ls -l /var/log/ssh/sshd.log
echo "lignes : $(wc -l < /var/log/ssh/sshd.log) — extrait de fin :"
tail -n 2 /var/log/ssh/sshd.log | cut -c1-116 | sed 's/^/  /'
echo
echo "-- nouvelle connexion ops après redémarrage --"
out=$("${SSH_BASE[@]}" -i /root/.ssh-lab-client/id_ed25519 -o IdentitiesOnly=yes -o BatchMode=yes \
  ops@127.0.0.1 'echo "connecte=$(id -un) hote=$(hostname) heure=$(date +%H:%M:%S)"' 2>&1)
rc=$?
printf '%s\n' "$out"
echo "code=$rc"
echo
echo "terminé : $(date --iso-8601=seconds)"
