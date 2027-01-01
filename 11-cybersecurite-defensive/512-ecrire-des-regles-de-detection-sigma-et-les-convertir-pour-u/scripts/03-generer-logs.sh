#!/bin/bash
# 03-generer-logs.sh — produit de vrais journaux Linux sur lab-linux-04 :
#   phase scénario : 5 actions suspectes réelles (échecs SSH, root, compte,
#   groupe sudo, lecture /etc/shadow, sudoers, cron, authorized_keys, /dev/tcp,
#   règle audit) ;
#   phase contrôle : commandes bénignes réelles (doivent ne déclencher aucune règle).
# Extrait les fenêtres entre marqueurs dans /var/tmp/512/preuves/.
set -uo pipefail
OUT=/var/tmp/512/preuves
mkdir -p "$OUT"
MDP_FAUX="essai-$(head -c 8 /dev/urandom | od -An -tx1 | tr -d ' \n')"

log() { echo "[$(date -u +%H:%M:%S)] $*"; }
mark() {
  logger -p auth.info -t soc512 "$1" 2>/dev/null || true
  logger -p user.notice -t soc512 "$1" 2>/dev/null || true
  auditctl -m "$1" 2>/dev/null || true
}

echo "== Génération de journaux réels : scénario et contrôle · $(date -Is) =="
echo "  hôte : $(hostname) · $(uname -sr) · $(date -u +'%Y-%m-%d %H:%M:%S UTC')"
echo

# Garde-fous si le script est rejoué sur la même VM
if id soc-analyste >/dev/null 2>&1; then
  userdel -r soc-analyste >/dev/null 2>&1 || true
fi
rm -f /etc/sudoers.d/90-soc-512 /etc/cron.d/512-soc-test /etc/audit/rules.d/99-test-512.rules
sed -i '/# audit-512-test$/d' /home/test/.ssh/authorized_keys 2>/dev/null || true

echo "-- 0. Marqueur de début de scénario --"
mark "MARQUEUR-DEBUT-512"
sleep 1
log "marqueur début posé"

echo "-- 1. Trois échecs de mot de passe SSH (compte test) --"
for i in 1 2 3; do
  sshpass -p "$MDP_FAUX" ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    -o PreferredAuthentications=password -o PubkeyAuthentication=no -o NumberOfPasswordPrompts=1 \
    -o ConnectTimeout=3 test@127.0.0.1 true >/dev/null 2>&1 || true
done
log "3 tentatives SSH mot de passe erroné exécutées"

echo "-- 2. Deux tentatives SSH sur le compte root --"
for i in 1 2; do
  sshpass -p "$MDP_FAUX" ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    -o PreferredAuthentications=password -o PubkeyAuthentication=no -o NumberOfPasswordPrompts=1 \
    -o ConnectTimeout=3 root@127.0.0.1 true >/dev/null 2>&1 || true
done
log "2 tentatives SSH root exécutées"

echo "-- 3. Tentative avec un utilisateur inexistant --"
sshpass -p "$MDP_FAUX" ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  -o PreferredAuthentications=password -o PubkeyAuthentication=no -o NumberOfPasswordPrompts=1 \
  -o ConnectTimeout=3 inconnu512@127.0.0.1 true >/dev/null 2>&1 || true
log "tentative utilisateur inconnu exécutée"

echo "-- 4. Création du compte local soc-analyste --"
useradd -m -s /bin/bash soc-analyste
log "compte soc-analyste créé : $(id soc-analyste)"

echo "-- 5. Ajout de soc-analyste au groupe sudo --"
usermod -aG sudo soc-analyste
log "groupe sudo : $(id -nG soc-analyste)"

echo "-- 6. Lecture de /etc/shadow via sudo (compte test) --"
runuser -u test -- bash -c "echo a | sudo -S -p '' cat /etc/shadow >/dev/null 2>&1" || true
log "lecture /etc/shadow via sudo test terminée"

echo "-- 7. Règle sudoers NOPASSWD pour soc-analyste --"
echo 'soc-analyste ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/90-soc-512
chmod 440 /etc/sudoers.d/90-soc-512
visudo -cf /etc/sudoers.d/90-soc-512 | sed 's/^/  /'
log "fichier /etc/sudoers.d/90-soc-512 créé et validé"

echo "-- 8. Tâche cron de persistance --"
echo '* * * * * root /usr/bin/true' > /etc/cron.d/512-soc-test
chmod 644 /etc/cron.d/512-soc-test
log "fichier /etc/cron.d/512-soc-test créé"

echo "-- 9. Modification de authorized_keys --"
echo '# audit-512-test' >> /home/test/.ssh/authorized_keys
log "ligne de commentaire ajoutée à authorized_keys"

echo "-- 10. Tentative de reverse shell via /dev/tcp --"
bash -c 'echo > /dev/tcp/127.0.0.1/9' >/dev/null 2>&1 || true
log "commande bash /dev/tcp exécutée (connexion refusée attendue)"

echo "-- 11. Modification du dossier de règles audit --"
touch /etc/audit/rules.d/99-test-512.rules
log "fichier /etc/audit/rules.d/99-test-512.rules créé"

sleep 1
mark "MARQUEUR-FIN-512"
log "marqueur fin de scénario posé"
sleep 1

echo
echo "-- 12. Phase contrôle : commandes bénignes réelles --"
mark "CONTROLE-DEBUT-512"
sleep 1
id
uname -r
df -h / | tail -1
ls /etc >/dev/null
cat /etc/hosts >/dev/null
runuser -u test -- bash -c "echo a | sudo -S -p '' whoami" >/dev/null 2>&1 || true
log "commandes bénignes exécutées (dont sudo whoami)"
sleep 1
mark "CONTROLE-FIN-512"
log "marqueur fin de contrôle posé"
sleep 1

echo
echo "-- 13. Extraction des fenêtres réelles dans $OUT --"
awk '/MARQUEUR-DEBUT-512/{f=1} f{print} /MARQUEUR-FIN-512/{f=0}' /var/log/auth.log > "$OUT/auth-scenario.log"
awk '/CONTROLE-DEBUT-512/{f=1} f{print} /CONTROLE-FIN-512/{f=0}' /var/log/auth.log > "$OUT/auth-controle.log"
awk '/MARQUEUR-DEBUT-512/{f=1} f{print} /MARQUEUR-FIN-512/{f=0}' /var/log/syslog > "$OUT/syslog-scenario.log"
awk '/CONTROLE-DEBUT-512/{f=1} f{print} /CONTROLE-FIN-512/{f=0}' /var/log/syslog > "$OUT/syslog-controle.log"

S=$(grep -n 'type=USER .*text=MARQUEUR-DEBUT-512' /var/log/audit/audit.log | tail -1 | cut -d: -f1)
E=$(grep -n 'type=USER .*text=MARQUEUR-FIN-512' /var/log/audit/audit.log | tail -1 | cut -d: -f1)
if [ -n "$S" ] && [ -n "$E" ] && [ "$E" -gt "$S" ]; then
  sed -n "${S},${E}p" /var/log/audit/audit.log > "$OUT/audit-scenario.log"
fi
S=$(grep -n 'type=USER .*text=CONTROLE-DEBUT-512' /var/log/audit/audit.log | tail -1 | cut -d: -f1)
E=$(grep -n 'type=USER .*text=CONTROLE-FIN-512' /var/log/audit/audit.log | tail -1 | cut -d: -f1)
if [ -n "$S" ] && [ -n "$E" ] && [ "$E" -gt "$S" ]; then
  sed -n "${S},${E}p" /var/log/audit/audit.log > "$OUT/audit-controle.log"
fi

for f in auth-scenario.log auth-controle.log syslog-scenario.log syslog-controle.log audit-scenario.log audit-controle.log; do
  if [ -f "$OUT/$f" ]; then
    printf '  %-22s : %5d lignes, %7d octets\n' "$f" "$(wc -l < "$OUT/$f")" "$(stat -c %s "$OUT/$f")"
  else
    printf '  %-22s : ABSENT\n' "$f"
  fi
done

echo
echo "-- 14. Contrôles de présence dans auth.log (scénario) --"
grep -c 'Failed password for' "$OUT/auth-scenario.log" 2>/dev/null | sed 's/^/  Failed password for        : /'
grep -c 'Failed password for root\|Invalid user root' "$OUT/auth-scenario.log" 2>/dev/null | sed 's/^/  échecs root                : /'
grep -c 'new user: name=' "$OUT/auth-scenario.log" 2>/dev/null | sed 's/^/  nouveaux comptes           : /'
grep -c 'COMMAND=.*etc/shadow' "$OUT/auth-scenario.log" 2>/dev/null | sed 's/^/  sudo lecture shadow        : /'
grep -c 'Invalid user inconnu512' "$OUT/auth-scenario.log" 2>/dev/null | sed 's/^/  utilisateur inconnu        : /'
echo
echo "-- 15. Contrôles de présence dans audit.log (scénario) --"
for k in soc_sudoers soc_cron soc_sshkeys soc_audit soc_exec; do
  printf '  %-14s : %4d enregistrements\n' "$k" "$(grep -c "key=\"$k\"" "$OUT/audit-scenario.log" 2>/dev/null || echo 0)"
done
echo
echo "-- 16. Extraits réels (tronqués à 150 caractères) --"
echo "  [auth]"
grep -E 'Failed password for|new user: name=|COMMAND=.*etc/shadow|usermod' "$OUT/auth-scenario.log" 2>/dev/null | head -8 | cut -c1-150 | sed 's/^/    /'
echo "  [audit fichier]"
grep -E 'type=PATH.*(90-soc-512|512-soc-test|authorized_keys|99-test-512)' "$OUT/audit-scenario.log" 2>/dev/null | head -6 | cut -c1-150 | sed 's/^/    /'
echo "  [audit processus /dev/tcp]"
grep -E 'PROCTITLE.*6465762F746370' "$OUT/audit-scenario.log" 2>/dev/null | head -2 | cut -c1-150 | sed 's/^/    /'
echo
echo "== Fin de la génération · $(date -Is) =="
