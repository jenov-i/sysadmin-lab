#!/bin/bash
# 02-preparer-cible.sh — compte de test « stagiaire » et binaire SUID de démonstration.
# À exécuter en root sur lab-linux-04 avant le chargement des règles d'audit.
set -uo pipefail

echo "== Préparation de la cible · $(date -Is) =="
echo "  hôte : $(hostname) · $(uname -sr)"
echo

echo "== État initial =="
echo "  stagiaire   : $(id stagiaire 2>&1 || true)"
echo "  /opt/soc-tools : $(ls -ld /opt/soc-tools 2>&1 || true)"
echo "  clé SSH test : $(test -f /home/test/.ssh/authorized_keys && echo présente || echo absente)"
echo "  espace /    : $(df -h / | awk 'NR==2 {print $4 " libres"}')"
echo

echo "== Création du compte stagiaire (uid 1001 attendu) =="
if ! id stagiaire >/dev/null 2>&1; then
  useradd -m -s /bin/bash -u 1001 stagiaire && echo "  compte créé : $(id stagiaire)"
else
  echo "  compte déjà présent : $(id stagiaire)"
fi
passwd -l stagiaire >/dev/null 2>&1 || true
install -d -m 700 -o stagiaire -g stagiaire /home/stagiaire/.ssh
cp /home/test/.ssh/authorized_keys /home/stagiaire/.ssh/authorized_keys
chown stagiaire:stagiaire /home/stagiaire/.ssh/authorized_keys
chmod 600 /home/stagiaire/.ssh/authorized_keys
echo "  clé publique autorisée : $(awk '{print $1}' /home/stagiaire/.ssh/authorized_keys | cut -c1-30)…"
echo

echo "== Binaire SUID de démonstration (porte dérobée préexistante) =="
install -d -m 755 -o root -g root /opt/soc-tools
install -m 4755 -o root -g root /bin/bash /opt/soc-tools/suid-backdoor
echo "  binaire : $(stat -c '%A %U:%G %n' /opt/soc-tools/suid-backdoor)"
echo "  sha256  : $(sha256sum /opt/soc-tools/suid-backdoor | cut -d' ' -f1)"
echo

echo "== Vérifications depuis stagiaire (avant règles auditd) =="
echo "-- identité --"
runuser -u stagiaire -- id
echo "-- sudo doit être refusé --"
runuser -u stagiaire -- sudo -n id 2>&1; echo "  code retour sudo = $?"
echo "-- exécution du binaire SUID --"
runuser -u stagiaire -- /opt/soc-tools/suid-backdoor -p -c 'id; echo "euid=$(id -u)"' 2>&1
echo "-- outils de détection et de test --"
printf '  %-9s %-28s %s\n' runuser "$(command -v runuser)" "$(runuser --version | head -1)"
printf '  %-9s %-28s %s\n' python3 "$(command -v python3)" "$(python3 --version 2>&1)"
printf '  %-9s %-28s %s\n' setpriv "$(command -v setpriv)" "util-linux $(setpriv --version 2>&1 | awk '{print $3}')"
printf '  %-9s %-28s %s\n' insmod "$(command -v insmod)" "$(insmod --version 2>&1 | head -1)"
printf '  %-9s %-28s %s\n' visudo "$(command -v visudo)" "sudo $(sudo --version | head -1 | awk '{print $3}')"
printf '  %-9s %-28s %s\n' cron "$(systemctl is-active cron)" "$(systemctl is-enabled cron 2>&1)"
echo

echo "== État final =="
id stagiaire
stat -c '%A %U:%G %n' /opt/soc-tools/suid-backdoor
echo "  SSH stagiaire : $(test -s /home/stagiaire/.ssh/authorized_keys && echo prêt || echo absent)"
