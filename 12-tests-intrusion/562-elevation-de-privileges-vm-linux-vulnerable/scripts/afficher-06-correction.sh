#!/bin/bash
# Capture 06 — après correctifs : permissions rétablies et quatre chemins rejoués en échec.
set -uo pipefail
printf '\033[?25l'
echo
echo
echo '=== 12-562 · Apres correction : les 4 chemins echouent ==='
echo 'Correctifs appliques :'
echo "  find   : $(stat -c '%A %U:%G %n' /usr/bin/find)"
echo "  sudo   : $(ls /etc/sudoers.d/90-soc-awk 2>&1)"
echo "  tar    : $(getcap /usr/bin/tar 2>/dev/null || echo 'aucune capacite')"
echo "  cron   : $(ls /etc/cron.d/soc-backup 2>&1)"
echo "  script : $(stat -c '%A %U:%G %n' /opt/soc-tools/backup.sh)"
echo
runuser -u stagiaire -- bash -s <<'STAG' 2>&1
echo '-- 1. SUID find --'
cd /tmp
/usr/bin/find . -maxdepth 0 -exec /bin/sh -p -c 'id; cat /root/flag-soc.txt' \; 2>&1 | sed 's/^/   /'
echo '-- 2. sudo awk --'
sudo -n /usr/bin/awk 'BEGIN { system("id; cat /root/flag-soc.txt") }' 2>&1 | sed 's/^/   /'
echo '-- 3. capacite tar --'
/usr/bin/tar -cf /tmp/root-flag.tar /root/flag-soc.txt 2>&1 | sed 's/^/   /'
rm -f /tmp/root-flag.tar
echo '-- 4. cron root --'
echo "   cron   : $(ls /etc/cron.d/soc-backup 2>&1)"
echo '   # test' >> /opt/soc-tools/backup.sh 2>&1 && echo '   ECRITURE POSSIBLE' || echo '   ecriture refusee'
STAG
