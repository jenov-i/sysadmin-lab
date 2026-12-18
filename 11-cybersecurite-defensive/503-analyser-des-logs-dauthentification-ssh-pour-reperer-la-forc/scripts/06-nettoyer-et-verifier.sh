#!/bin/bash
# 06-nettoyer-et-verifier.sh — retire le compte de test et restaure le journal d'origine.
# À exécuter en root sur lab-linux-04 après les analyses et les captures.
set -uo pipefail

echo "== Nettoyage et contre-vérification · $(date -Is) =="
echo

echo "-- État avant nettoyage --"
echo "  victime : $(id victime 2>&1)"
echo "  secret  : $(ls -l /root/.503-mot-de-passe 2>&1)"
echo "  journal : $(stat -c '%s octets' /var/log/auth.log) ($(wc -l < /var/log/auth.log) lignes)"
echo "  sauvegarde d'origine : $(ls -l /var/log/auth.log.avant-503 2>&1)"
echo "  règle iptables : $(iptables -S INPUT | grep -- '-j DROP' || echo aucune)"
echo

echo "-- Nettoyage --"
if iptables -C INPUT -s 192.168.99.11 -j DROP 2>/dev/null; then
  iptables -D INPUT -s 192.168.99.11 -j DROP
  echo "  règle iptables résiduelle retirée"
else
  echo "  aucune règle iptables résiduelle"
fi
if id victime >/dev/null 2>&1; then
  userdel -r victime 2>&1 | sed 's/^/  /'
fi
rm -f /root/.503-mot-de-passe /tmp/503-lignes-avant /tmp/503-blocage-debut
if [ -f /var/log/auth.log.avant-503 ]; then
  mv -f /var/log/auth.log /var/log/auth.log.scenario-503
  chown root:adm /var/log/auth.log.scenario-503 2>/dev/null || true
  chmod 640 /var/log/auth.log.scenario-503
  mv -f /var/log/auth.log.avant-503 /var/log/auth.log
  chown syslog:adm /var/log/auth.log 2>/dev/null || true
  chmod 640 /var/log/auth.log
  systemctl restart rsyslog
  sleep 1
  echo "  journal scénario archivé : /var/log/auth.log.scenario-503"
  echo "  journal d'origine restauré : /var/log/auth.log"
fi
echo "  artefacts de test retirés"
echo

echo "-- Contrôles après nettoyage --"
echo "  victime      : $(id victime 2>&1)"
echo "  secret       : $(ls -l /root/.503-mot-de-passe 2>&1)"
echo "  journal      : $(stat -c '%s octets' /var/log/auth.log), $(wc -l < /var/log/auth.log) ligne(s)"
echo "  scénario     : $(stat -c '%s octets' /var/log/auth.log.scenario-503 2>&1), $(wc -l < /var/log/auth.log.scenario-503 2>/dev/null) ligne(s)"
echo "  iptables     : $(iptables -S INPUT | grep -- '-j DROP' || echo aucune règle DROP)"
echo "  ssh          : $(systemctl is-active ssh) / $(systemctl is-enabled ssh)"
echo "  rsyslog      : $(systemctl is-active rsyslog) / $(systemctl is-enabled rsyslog)"
echo "  sshd -t      : $(sshd -t 2>&1 && echo OK)"
echo

echo "-- Le script de détection reste exploitable sur la copie archivée --"
if command -v /tmp/03-analyser-authlog.sh >/dev/null 2>&1; then
  /tmp/03-analyser-authlog.sh /var/log/auth.log.scenario-503 --resume 2>&1 \
    | grep -E 'Evenements|Verdict global|ALERTE' | sed 's/^/  /'
else
  echo "  (script d'analyse non copié dans /tmp, contrôle effectué séparément)"
fi
