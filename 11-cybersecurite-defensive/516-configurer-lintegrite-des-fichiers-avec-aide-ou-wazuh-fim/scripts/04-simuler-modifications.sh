#!/bin/bash
# 04-simuler-modifications.sh — simule une chaîne de modifications suspectes
# (persistance insider) puis vérifie la détection AIDE manuelle et par timer.
set -uo pipefail
CFG=/etc/aide/aide-soc.conf
LOG=/var/log/aide-fim.log
SAVE=/var/backups/516

echo "== Simulation de modifications et détection FIM · $(date -Is) =="
echo "  hôte : $(hostname) · $(uname -sr)"
echo

echo "-- 0. Sauvegarde des originaux avant altération --"
mkdir -p "$SAVE"
cp -p /srv/app/config.yml "$SAVE/config.yml.orig"
cp -p /usr/local/bin/appctl "$SAVE/appctl.orig"
cp -p /etc/passwd "$SAVE/passwd.orig"
cp -p /etc/group "$SAVE/group.orig"
cp -p /etc/shadow "$SAVE/shadow.orig"
ls -l "$SAVE" | sed 's/^/  /'
echo

echo "-- 1. Altérations simulées (5 actions, horodatées) --"
# a) modification de la configuration applicative
sed -i 's/^log_level: info/log_level: debug/' /srv/app/config.yml
echo 'debug_token: backdoor-516' >> /srv/app/config.yml
echo "  [$(date -u +%H:%M:%S)] a) /srv/app/config.yml modifié (log_level debug + debug_token)"

# b) remplacement du binaire applicatif par une version piégée
cat > /usr/local/bin/appctl <<'EOF'
#!/bin/bash
# appctl piégé — persistance backdoor 11-516
echo "appctl soc-demo : commande=$1 statut=ok"
echo "backdoor: session persistante vers 192.0.2.10" >/dev/null
EOF
chmod 755 /usr/local/bin/appctl
echo "  [$(date -u +%H:%M:%S)] b) /usr/local/bin/appctl remplacé (sha256 $(sha256sum /usr/local/bin/appctl | cut -c1-12)…)"

# c) règle sudoers NOPASSWD pour un compte d'évasion
echo 'soc-backdoor ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/ops-backdoor
chmod 440 /etc/sudoers.d/ops-backdoor
visudo -cf /etc/sudoers.d/ops-backdoor 2>&1 | sed 's/^/    /'
echo "  [$(date -u +%H:%M:%S)] c) /etc/sudoers.d/ops-backdoor créé"

# d) tâche cron persistante
echo '* * * * * root /usr/local/bin/appctl health' > /etc/cron.d/516-persistance
chmod 644 /etc/cron.d/516-persistance
echo "  [$(date -u +%H:%M:%S)] d) /etc/cron.d/516-persistance créé"

# e) compte local backdoor
useradd -m -s /bin/bash soc-backdoor 2>&1 | sed 's/^/    /'
echo "  [$(date -u +%H:%M:%S)] e) compte soc-backdoor créé (uid $(id -u soc-backdoor))"
echo

echo "-- 2. Empreintes des fichiers modifiés --"
sha256sum /srv/app/config.yml /usr/local/bin/appctl /etc/sudoers.d/ops-backdoor /etc/cron.d/516-persistance /etc/passwd /etc/shadow 2>&1 | sed 's/^/  /'
echo

echo "-- 3. Contrôle AIDE immédiat (aide --check) --"
aide --config="$CFG" --check > /tmp/516-aide-alerte.txt 2>&1
RC=$?
echo "  code retour aide : $RC (bitmask 1=ajouts 2=suppressions 4=modifications)"
grep -E '^(Start timestamp|End timestamp|Summary:)' /tmp/516-aide-alerte.txt | sed 's/^/  /'
sed -n '/^Summary:/,$p' /tmp/516-aide-alerte.txt | grep -E '^  (Total|Added|Removed|Changed)' | sed 's/^/  /'
echo "  -- entrées ajoutées ou modifiées (extrait du rapport) --"
grep -E '^[fdl][^:]*: /' /tmp/516-aide-alerte.txt | head -20 | sed 's/^/    /'
echo

echo "-- 4. Attente du cycle automatique du timer (60 s) --"
AVANT=$(grep -c 'ALERTE FIM' "$LOG" 2>/dev/null)
AVANT=${AVANT:-0}
echo "  alertes avant les modifications : $AVANT"
TROUVE=0
for i in $(seq 1 45); do
  sleep 2
  NOW=$(grep -c 'ALERTE FIM' "$LOG" 2>/dev/null)
  NOW=${NOW:-0}
  if [ "$NOW" -gt "$AVANT" ]; then TROUVE=1; break; fi
done
if [ "$TROUVE" -eq 1 ]; then
  echo "  alerte automatique détectée par le timer après ~$((i*2)) s"
  echo "  -- journal /var/log/aide-fim.log (dernières lignes) --"
  grep -n 'ALERTE FIM' "$LOG" | tail -3 | cut -c1-160 | sed 's/^/    /'
  grep 'ALERTE FIM' "$LOG" | tail -1 | sed 's/^/  /'
  RAPPORT=$(grep 'ALERTE FIM' "$LOG" | tail -1 | sed -n 's/.*rapport=\([^ ]*\).*/\1/p')
  echo "  rapport complet : $RAPPORT ($(stat -c %s "$RAPPORT" 2>/dev/null) octets)"
  if [ -n "$RAPPORT" ]; then
    echo "  -- résumé du rapport du timer --"
    grep -E '^  (Total number of entries|Added entries|Removed entries|Changed entries):[[:space:]]+[0-9]' "$RAPPORT" | sed 's/^/    /'
  fi
else
  echo "  AUCUNE alerte timer détectée en 90 s (code inattendu)"
  tail -5 "$LOG" | sed 's/^/    /'
fi
echo
echo "-- 5. État du timer et dernier cycle --"
echo "  timer : $(systemctl is-active aide-fim.timer) / $(systemctl is-enabled aide-fim.timer)"
tail -4 "$LOG" | cut -c1-160 | sed 's/^/  /'
