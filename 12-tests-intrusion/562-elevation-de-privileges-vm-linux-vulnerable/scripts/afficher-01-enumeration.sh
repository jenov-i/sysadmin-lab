#!/bin/bash
# Capture 01 — énumération locale vue depuis le compte stagiaire.
set -uo pipefail
printf '\033[?25l'
echo
echo
echo '=== 12-562 · Enumeration locale depuis stagiaire (lab-linux-04) ==='
runuser -u stagiaire -- bash -s <<'STAG' 2>&1
echo "Utilisateur : $(id)"
echo "Acces direct /root/flag-soc.txt : $(cat /root/flag-soc.txt 2>&1)"
echo
echo "-- 1. Droits sudo delegues --"
sudo -n -l 2>&1 | grep -E 'NOPASSWD|/usr/bin/awk' | sed 's/^ */   /'
echo
echo "-- 2. Fichiers SUID root (extrait) --"
find / -xdev -perm -4000 -type f 2>/dev/null \
  | grep -E '/find$|/mount$|/pkexec$|/sudo$' \
  | while read -r f; do printf '   %s  %s\n' "$(stat -c %A "$f")" "$f"; done
echo
echo "-- 3. Capacites de fichiers (getcap) --"
getcap -r / 2>/dev/null | grep -E '/usr/bin/(tar|ping|mtr)' | sed 's/^/   /'
echo
echo "-- 4. Cron root et script modifiable --"
echo "   cron   : $(grep -v '^$' /etc/cron.d/soc-backup)"
echo "   script : $(stat -c '%A %U:%G %n' /opt/soc-tools/backup.sh)"
STAG
