#!/bin/bash
# 05-nettoyer-et-verifier.sh — retire les artefacts de la simulation, restaure
# le contenu d'origine, rebase la base AIDE et vérifie un contrôle propre.
set -uo pipefail
CFG=/etc/aide/aide-soc.conf
LOG=/var/log/aide-fim.log
SAVE=/var/backups/516

echo "== Nettoyage et contre-vérification FIM · $(date -Is) =="
echo "  hôte : $(hostname) · $(uname -sr)"
echo

echo "-- 1. Suppression des artefacts de l'attaque simulée --"
if id soc-backdoor >/dev/null 2>&1; then
  userdel -r soc-backdoor 2>&1 | grep -v 'mail spool' | sed 's/^/  /'
fi
id soc-backdoor 2>&1 | sed 's/^/  id: /'
rm -fv /etc/sudoers.d/ops-backdoor /etc/cron.d/516-persistance 2>&1 | sed 's/^/  /'
echo

echo "-- 2. Restauration du contenu d'origine (en place, inode conservé) --"
if [ -d "$SAVE" ]; then
  cat "$SAVE/config.yml.orig" > /srv/app/config.yml
  touch -r "$SAVE/config.yml.orig" /srv/app/config.yml
  chmod 644 /srv/app/config.yml
  cat "$SAVE/appctl.orig" > /usr/local/bin/appctl
  touch -r "$SAVE/appctl.orig" /usr/local/bin/appctl
  chmod 755 /usr/local/bin/appctl
  cat "$SAVE/passwd.orig" > /etc/passwd
  cat "$SAVE/group.orig" > /etc/group
  cat "$SAVE/shadow.orig" > /etc/shadow
  chmod 644 /etc/passwd /etc/group
  chmod 640 /etc/shadow
  # fichiers de sauvegarde automatiques (passwd-, group-, shadow-) remis au contenu initial
  cat "$SAVE/passwd.orig" > /etc/passwd-
  cat "$SAVE/group.orig" > /etc/group-
  cat "$SAVE/shadow.orig" > /etc/shadow-
  chmod 644 /etc/passwd- /etc/group-
  chmod 640 /etc/shadow-
  echo "  contenus restaurés depuis $SAVE (y compris passwd-, group-, shadow-)"
else
  echo "  ERREUR : sauvegarde $SAVE absente"
fi
echo "  -- comparaison avec les originaux --"
for f in config.yml.orig:/srv/app/config.yml appctl.orig:/usr/local/bin/appctl passwd.orig:/etc/passwd group.orig:/etc/group shadow.orig:/etc/shadow; do
  o=${f%%:*}; c=${f##*:}
  if [ -f "$SAVE/$o" ] && cmp -s "$SAVE/$o" "$c"; then echo "  identique : $c"; else echo "  DIFFERENT : $c"; fi
done
echo

echo "-- 3. Contrôle AIDE après restauration --"
aide --config="$CFG" --check > /tmp/516-aide-apres.txt 2>&1
RC1=$?
echo "  code avant rebase : $RC1"
sed -n '/^Summary:/,/^---/p' /tmp/516-aide-apres.txt | grep -E '^  (Total|Added|Removed|Changed)' | sed 's/^/    /'
grep -E '^[fdl] .*: /' /tmp/516-aide-apres.txt | head -12 | sed 's/^/    /'
if [ "$RC1" -ne 0 ]; then
  echo "  rebase de la base sur l'état restauré (aide --update)…"
  aide --config="$CFG" --update > /tmp/516-aide-update.txt 2>&1
  echo "    code update : $?"
  grep -E '^New AIDE database written' /tmp/516-aide-update.txt | sed 's/^/    /'
  if [ -f /var/lib/aide/aide-soc.db.new ]; then
    mv -f /var/lib/aide/aide-soc.db.new /var/lib/aide/aide-soc.db
    chmod 600 /var/lib/aide/aide-soc.db
    echo "    base remplacée : $(ls -l /var/lib/aide/aide-soc.db | awk '{print $5" octets"}') · sha256 $(sha256sum /var/lib/aide/aide-soc.db | cut -d' ' -f1 | cut -c1-24)…"
  else
    echo "    ERREUR : /var/lib/aide/aide-soc.db.new absent après update"
  fi
fi
echo

echo "-- 4. Contrôle propre après rebase --"
aide --config="$CFG" --check > /tmp/516-aide-propre.txt 2>&1
RC2=$?
echo "  code retour aide --check : $RC2 (0 attendu)"
sed -n '/^Summary:/,/^---/p' /tmp/516-aide-propre.txt | grep -E '^  (Total|Added|Removed|Changed)' | sed 's/^/    /'
echo

echo "-- 5. Remise à zéro du journal de test et cycle propre du timer --"
rm -f /var/log/aide-fim-2*.txt
: > "$LOG"
chmod 640 "$LOG"
systemctl start aide-fim.service 2>&1 | sed 's/^/  /'
sleep 1
tail -2 "$LOG" | sed 's/^/  /'
echo "  timer : $(systemctl is-active aide-fim.timer) / $(systemctl is-enabled aide-fim.timer)"
echo

echo "-- 6. État final du système --"
echo "  compte soc-backdoor : $(id soc-backdoor 2>&1)"
printf '  /etc/sudoers.d/ops-backdoor : %s\n' "$([ -e /etc/sudoers.d/ops-backdoor ] && echo PRESENT || echo absent)"
printf '  /etc/cron.d/516-persistance : %s\n' "$([ -e /etc/cron.d/516-persistance ] && echo PRESENT || echo absent)"
echo "  sha256 /srv/app/config.yml      : $(sha256sum /srv/app/config.yml | cut -d' ' -f1)"
echo "  sha256 /usr/local/bin/appctl    : $(sha256sum /usr/local/bin/appctl | cut -d' ' -f1)"
echo "  base AIDE : $(ls -l /var/lib/aide/aide-soc.db | awk '{print $5" octets"}') · sha256 $(sha256sum /var/lib/aide/aide-soc.db | cut -d' ' -f1 | cut -c1-24)…"
rm -rf "$SAVE"
