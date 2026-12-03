#!/bin/bash
# 02-enumeration.sh — énumération locale depuis le compte non privilégié.
# À exécuter en tant que stagiaire sur lab-linux-04 : aucun privilège requis.
set -uo pipefail

echo "== Énumération locale · $(date -Is) =="
echo "  utilisateur : $(id)"
echo "  hôte        : $(hostname) · $(uname -sr)"
echo "  répertoire  : $(pwd)"
echo "  accès /root = $(cat /root/flag-soc.txt 2>&1 || true)"
echo

echo "== 1. Droits sudo délégués =="
sudo -n -l 2>&1 | sed 's/^/  /'
echo

echo "== 2. Fichiers SUID root (extrait) =="
find / -xdev -perm -4000 -type f -printf '%m %u:%g %p\n' 2>/dev/null \
    | sort -k3 | sed 's/^/  /'
echo

echo "== 3. Capacités de fichiers (getcap) =="
getcap -r / 2>/dev/null | grep -v '^$' | sed 's/^/  /' || true
echo

echo "== 4. Tâches planifiées et répertoires associés =="
cat /etc/cron.d/soc-backup 2>/dev/null | sed 's/^/  cron : /'
ls -ld /opt/soc-tools 2>/dev/null | sed 's/^/  dossier : /'
ls -l /opt/soc-tools/backup.sh 2>/dev/null | sed 's/^/  script  : /'
ls -la /opt/soc-tools 2>/dev/null | sed 's/^/  contenu : /'
echo

echo "== 5. Versions et noyau =="
echo "  $(lsb_release -ds 2>/dev/null || grep PRETTY_NAME /etc/os-release)"
echo "  $(uname -a)"
echo "  $(sudo -V 2>/dev/null | head -1 || true)"
echo "  $(find --version | head -1)"
echo "  $(tar --version | head -1)"
echo

echo "== Synthèse : 4 chemins candidats =="
echo "  1. /usr/bin/find porte le bit SUID root"
echo "  2. stagiaire peut lancer sudo /usr/bin/awk sans mot de passe"
echo "  3. /usr/bin/tar porte cap_dac_read_search"
echo "  4. /opt/soc-tools/backup.sh appartient à stagiaire et root l'exécute par cron"
