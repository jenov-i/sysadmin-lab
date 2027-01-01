#!/bin/bash
# Capture 06 — persistance après redémarrage et nettoyage.
set -uo pipefail
. /etc/os-release

echo
echo "06 - Persistance apres redemarrage et nettoyage"
echo "demarrage : $(uptime -s)"
echo "maintenant: $(date +'%Y-%m-%d %H:%M:%S %Z')"
echo "hote      : $(hostname) - $PRETTY_NAME"
echo
echo "-- services --"
echo "ssh     : $(systemctl is-enabled ssh)/$(systemctl is-active ssh)"
echo "rsyslog : $(systemctl is-enabled rsyslog)/$(systemctl is-active rsyslog)"
if sshd -t; then echo "sshd -t : OK"; else echo "sshd -t : ECHEC"; fi
echo
echo "-- configuration persistante --"
sshd -T 2>/dev/null | grep -E '^(loglevel|banner|permitrootlogin|passwordauthentication|pubkeyauthentication|maxauthtries|allowusers) ' | sed 's/^/  /'
echo "banniere : $(wc -c < /etc/issue.net) octets, $(grep -c '' /etc/issue.net) lignes"
echo "journal  : $(wc -l < /var/log/ssh/sshd.log) lignes, $(stat -c%s /var/log/ssh/sshd.log) octets"
echo
echo "-- nettoyage --"
[ -e /root/.ssh-lab-client ] && echo "cle privee de test : PRESENTE" || echo "cle privee de test : supprimee"
echo "cles privees dans /root/projet : $(find /root/projet -name 'id_*' 2>/dev/null | wc -l)"
echo "cle publique ops : $(ssh-keygen -lf /home/ops/.ssh/authorized_keys | awk '{print $2}')"
echo "mot de passe ops : $(passwd -S ops | awk '{print $2}')"
