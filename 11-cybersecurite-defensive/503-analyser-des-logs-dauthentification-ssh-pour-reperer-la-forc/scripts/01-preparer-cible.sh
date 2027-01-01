#!/bin/bash
# 01-preparer-cible.sh — prépare lab-linux-04 pour la simulation de force brute SSH.
# À exécuter en root sur lab-linux-04 : sauvegarde et remet à zéro /var/log/auth.log,
# crée un compte de test « victime » avec un mot de passe aléatoire stocké hors journal.
set -uo pipefail

echo "== Préparation de la cible SSH · $(date -Is) =="
echo "  hôte : $(hostname) · $(uname -sr)"
echo "  OS   : $(lsb_release -ds 2>/dev/null || grep PRETTY_NAME /etc/os-release)"
echo

echo "== Services et configuration SSH =="
for s in ssh rsyslog; do
  printf '  %-8s %s / %s\n' "$s" "$(systemctl is-active "$s" 2>&1)" "$(systemctl is-enabled "$s" 2>&1)"
done
sshd -T 2>/dev/null \
  | grep -Ei '^(passwordauthentication|pubkeyauthentication|kbdinteractiveauthentication|permitrootlogin|maxauthtries|logingracetime|maxstartups) ' \
  | sed 's/^/  /'
echo

echo "== Remise à zéro du journal d'authentification =="
if [ -f /var/log/auth.log ] && [ ! -f /var/log/auth.log.avant-503 ]; then
  cp -a /var/log/auth.log /var/log/auth.log.avant-503
  echo "  copie de référence : /var/log/auth.log.avant-503 ($(stat -c '%s octets' /var/log/auth.log.avant-503), $(wc -l < /var/log/auth.log.avant-503) lignes)"
fi
: > /var/log/auth.log
chown syslog:adm /var/log/auth.log 2>/dev/null || true
chmod 640 /var/log/auth.log
systemctl restart rsyslog
sleep 1
logger -p auth.info -t ssh-503 "MARQUEUR-DEBUT-503 $(date -Is)"
sleep 1
echo "  journal après remise à zéro : $(wc -l < /var/log/auth.log) ligne(s)"
sed 's/^/  /' /var/log/auth.log
echo

echo "== Compte de test victime =="
if id victime >/dev/null 2>&1; then
  userdel -r victime >/dev/null 2>&1 || true
fi
MOT=$(openssl rand -base64 32 | tr -dc 'A-Za-z0-9' | head -c 16)
useradd -m -s /bin/bash victime
printf 'victime:%s\n' "$MOT" | chpasswd
printf '%s' "$MOT" > /root/.503-mot-de-passe
chmod 600 /root/.503-mot-de-passe
unset MOT
echo "  compte : $(id victime)"
echo "  mot de passe aléatoire (16 caractères) : /root/.503-mot-de-passe (600, hors journal)"
echo

echo "== Outils disponibles sur la cible =="
for o in sshd iptables python3 ausearch; do
  printf '  %-10s %s\n' "$o" "$(command -v "$o" || echo absent)"
done
