#!/bin/bash
# 07-corriger-et-verifier.sh — applique les correctifs puis rejoue les quatre
# attaques depuis stagiaire pour prouver qu'elles échouent toutes.
# À exécuter en root sur lab-linux-04 après les preuves d'exploitation.
set -uo pipefail

echo "== Correction et contre-vérification · $(date -Is) =="
echo "== 1. Correctifs =="
chmod u-s /usr/bin/find
rm -f /etc/sudoers.d/90-soc-awk
visudo -cf /etc/sudoers | sed 's/^/  sudoers : /'
setcap -r /usr/bin/tar 2>/dev/null || true
rm -f /etc/cron.d/soc-backup
chown -R root:root /opt/soc-tools
chmod 755 /opt/soc-tools /opt/soc-tools/backup.sh
echo "  SUID find retiré  : $(stat -c '%A %n' /usr/bin/find)"
echo "  règle sudo retirée: $(ls /etc/sudoers.d/90-soc-awk 2>&1 || true)"
echo "  capacité tar      : $(getcap /usr/bin/tar 2>/dev/null || echo aucune)"
echo "  cron supprimé     : $(ls /etc/cron.d/soc-backup 2>&1 || true)"
echo "  /opt/soc-tools    : $(stat -c '%A %U:%G %n' /opt/soc-tools/backup.sh)"
echo

echo "== 2. Rejeu des quatre chemins en tant que stagiaire =="
runuser -u stagiaire -- bash -lc '
  echo "--- 2.1 SUID find ---"
  cd /tmp
  /usr/bin/find . -maxdepth 0 -exec /bin/sh -p -c "id; cat /root/flag-soc.txt" \; 2>&1 | sed "s/^/  /"
  echo "--- 2.2 sudo awk ---"
  sudo -n /usr/bin/awk "BEGIN { system(\"id; cat /root/flag-soc.txt\") }" 2>&1 | sed "s/^/  /"
  echo "--- 2.3 capacité tar ---"
  echo "  getcap : $(getcap /usr/bin/tar 2>/dev/null || echo aucune)"
  /usr/bin/tar -cf /tmp/root-flag.tar /root/flag-soc.txt 2>&1 | sed "s/^/  /"
  rm -f /tmp/root-flag.tar
  echo "--- 2.4 cron root ---"
  ls -l /opt/soc-tools/backup.sh 2>&1 | sed "s/^/  /"
  echo "  /etc/cron.d/soc-backup : $(ls /etc/cron.d/soc-backup 2>&1)"
  echo "# test" >> /opt/soc-tools/backup.sh 2>&1 && echo "  ÉCRITURE POSSIBLE" || echo "  écriture refusée"
' 2>&1
echo
echo "== 3. Contrôle final =="
echo "  fichiers SUID root contenant find : $(find / -xdev -perm -4000 -type f -name find 2>/dev/null | wc -l)"
echo "  capacités restantes sur tar       : $(getcap /usr/bin/tar 2>/dev/null | wc -l)"
echo "  règles sudo pour stagiaire        : $(ls /etc/sudoers.d/90-soc-awk 2>/dev/null | wc -l)"
echo "  cron de sauvegarde restant        : $(ls /etc/cron.d/soc-backup 2>/dev/null | wc -l)"
