#!/bin/bash
# Capture 01 — installation, paquets et état du service SSH.
set -uo pipefail
. /etc/os-release

echo
echo "01-08 - Serveur SSH : installation et etat du service"
echo "systeme : $PRETTY_NAME - noyau $(uname -r)"
echo "hote    : $(hostname) - adresse $(hostname -I | awk '{print $1}')"
echo
echo "-- paquets et services --"
printf "openssh-server : %s\n" "$(dpkg-query -W -f='${Version}' openssh-server)"
printf "openssh-client : %s\n" "$(dpkg-query -W -f='${Version}' openssh-client)"
printf "rsyslog        : %s\n" "$(dpkg-query -W -f='${Version}' rsyslog)"
echo "ssh            : $(systemctl is-enabled ssh)/$(systemctl is-active ssh)"
echo "rsyslog        : $(systemctl is-enabled rsyslog)/$(systemctl is-active rsyslog)"
ss -tlnp 2>/dev/null | awk '/:22 /{print "ecoute         : "$1" "$4" "$6}' | head -1
echo
echo "-- binaires --"
echo "sshd  : $(readlink -f "$(command -v sshd)")"
echo "ssh   : $(command -v ssh)"
echo "valeur: $(sshd -V 2>&1 | head -n 1)"
echo
echo "-- journal dedie --"
ls -l /var/log/ssh/sshd.log 2>/dev/null || echo "  /var/log/ssh/sshd.log : absent"
