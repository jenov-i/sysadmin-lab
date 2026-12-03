#!/bin/bash
# 01-preparer-cible.sh — prépare la VM cible lab-linux-04 (192.168.99.14).
# À exécuter en root sur la VM. Crée un compte non privilégié `stagiaire`,
# un fichier preuve lisible uniquement par root, puis installe QUATRE
# mauvaises configurations volontaires (SUID find, sudo awk, capacité
# cap_dac_read_search sur tar, script de sauvegarde root modifiable par cron).
# VM jetable uniquement : à réinitialiser par instantané après le projet.
set -uo pipefail

FLAG="/root/flag-soc.txt"
echo "== Préparation de la cible 12-562 · $(date -Is) =="
echo "Hôte : $(hostname) · $(uname -sr) · $(lsb_release -ds 2>/dev/null || true)"
echo

echo "== 1. État initial (avant durcissement volontairement absent) =="
echo "  compte stagiaire : $(id stagiaire 2>&1 || true)"
echo "  SUID find        : $(stat -c '%A %U:%G %n' /usr/bin/find)"
echo "  capacité tar     : $(getcap /usr/bin/tar 2>/dev/null || echo aucune)"
echo "  cron             : $(systemctl is-active cron) / $(systemctl is-enabled cron)"
echo "  /opt/soc-tools   : $(ls -ld /opt/soc-tools 2>&1 || true)"
echo

echo "== 2. Fichier preuve root-only =="
printf '%s\n' 'SOC{562-escalade-root-prouvee}' > "$FLAG"
chown root:root "$FLAG"
chmod 600 "$FLAG"
stat -c '  %A %U:%G %s octets %n' "$FLAG"

echo
echo "== 3. Compte non privilégié stagiaire =="
id stagiaire >/dev/null 2>&1 || useradd -m -s /bin/bash stagiaire
# accès SSH par clé publique uniquement (la clé publique est copiée depuis test)
install -d -m 700 -o stagiaire -g stagiaire /home/stagiaire/.ssh
cp /home/test/.ssh/authorized_keys /home/stagiaire/.ssh/authorized_keys
chown stagiaire:stagiaire /home/stagiaire/.ssh/authorized_keys
chmod 600 /home/stagiaire/.ssh/authorized_keys
passwd -l stagiaire >/dev/null 2>&1 || true
id stagiaire
echo "  clé SSH de stagiaire  : $(wc -l < /home/stagiaire/.ssh/authorized_keys) clé(s)"
echo "  groupes supplémentaires : $(id -nG stagiaire)"
echo "  sudo -l (depuis stagiaire) :"
runuser -u stagiaire -- bash -lc 'sudo -n -l 2>&1 | sed "s/^/    /"' || true

echo
echo "== 4. Vulnérabilité 1 : /usr/bin/find en SUID root =="
chown root:root /usr/bin/find
chmod u+s /usr/bin/find
stat -c '  %A %U:%G %n' /usr/bin/find

echo
echo "== 5. Vulnérabilité 2 : sudo NOPASSWD sur /usr/bin/awk =="
cat > /etc/sudoers.d/90-soc-awk <<'SUDO'
stagiaire ALL=(ALL) NOPASSWD: /usr/bin/awk
SUDO
chmod 440 /etc/sudoers.d/90-soc-awk
visudo -cf /etc/sudoers.d/90-soc-awk | sed 's/^/  /'
echo "  fichier : $(stat -c '%A %U:%G %n' /etc/sudoers.d/90-soc-awk)"

echo
echo "== 6. Vulnérabilité 3 : capacité cap_dac_read_search sur /usr/bin/tar =="
setcap cap_dac_read_search+ep /usr/bin/tar
getcap /usr/bin/tar | sed 's/^/  /'

echo
echo "== 7. Vulnérabilité 4 : script de sauvegarde root modifiable par stagiaire =="
mkdir -p /opt/soc-tools
cat > /opt/soc-tools/backup.sh <<'BACKUP'
#!/bin/bash
# Sauvegarde de démonstration exécutée toutes les minutes par root (cron).
echo "$(date -Is) sauvegarde OK" >> /var/log/soc-backup.log
BACKUP
chmod 775 /opt/soc-tools/backup.sh
chown stagiaire:stagiaire /opt/soc-tools /opt/soc-tools/backup.sh
touch /var/log/soc-backup.log
chmod 644 /var/log/soc-backup.log
cat > /etc/cron.d/soc-backup <<'CRON'
* * * * * root /opt/soc-tools/backup.sh
CRON
chmod 644 /etc/cron.d/soc-backup
echo "  $(stat -c '%A %U:%G %n' /opt/soc-tools/backup.sh)"
echo "  $(stat -c '%A %U:%G %n' /etc/cron.d/soc-backup)"
echo "  règle cron : $(grep -v '^$' /etc/cron.d/soc-backup)"

echo
echo "== 8.Synthèse des quatre portes ouvertes =="
echo "  1. SUID root   : $(stat -c '%A %n' /usr/bin/find)"
echo "  2. sudo        : $(runuser -u stagiaire -- bash -lc 'sudo -n -l 2>&1' | grep -E '/usr/bin/awk' | sed 's/^ *//' || true)"
echo "  3. capacité    : $(getcap /usr/bin/tar | sed 's#^/usr/bin/tar ##')"
echo "  4. cron root   : $(grep -v '^$' /etc/cron.d/soc-backup) — script appartenant à stagiaire"
echo
echo "  Test d'accès direct de stagiaire au fichier preuve :"
runuser -u stagiaire -- bash -lc 'id; cat /root/flag-soc.txt 2>&1' | sed 's/^/    /'
