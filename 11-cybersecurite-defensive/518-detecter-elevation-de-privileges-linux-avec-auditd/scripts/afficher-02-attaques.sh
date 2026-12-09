#!/bin/bash
# Capture 02 — état laissé par la chaîne d'élévation simulée.
set -uo pipefail
printf '\033[?25l'
echo
echo
echo '=== 11-518 · Chaine simulee : artefacts laisses par stagiaire ==='
echo "Compte stagiaire : $(id stagiaire)"
echo
echo "1. Backdoor SUID : $(stat -c '%A %U:%G %n' /opt/soc-tools/suid-backdoor)"
echo "   Execution     : $(runuser -u stagiaire -- /opt/soc-tools/suid-backdoor -p -c 'id' 2>&1)"
echo "   Sudo direct   : $(runuser -u stagiaire -- sudo -n id 2>&1)  [refuse]"
echo
echo "2. Persistance sudoers : $(cat /etc/sudoers.d/90-support)"
echo "   Compte cree         : $(id support 2>&1)"
echo "   Cron depose         : $(tr '\n' ' ' < /etc/cron.d/soc-update)"
echo "   Regle audit factice : $(stat -c '%A %U:%G %n' /etc/audit/rules.d/99-tamper.rules)"
echo "   Capacite fichier    : $(getcap /opt/soc-tools/cap-id)"
echo
echo "3. Racine obtenue via support (sudo NOPASSWD) :"
echo "   $(/opt/soc-tools/suid-backdoor -p -c 'setpriv --reuid=0 --regid=0 --clear-groups runuser -u support -- sudo -n id' 2>&1)"
