#!/bin/bash
# 09-verification-finale.sh — état consolidé du collecteur, sur le serveur.
set -u

echo "==== vérification finale $(date -Is) ===="
echo "== service =="
systemctl is-active rsyslog
ss -tlnp | grep 6514
ss -ulnp | grep 514

echo
echo "== fichiers reçus et permissions =="
find /var/log/remote -type f -printf '%M %u:%g %8s o  %p\n' | sort

echo
echo "== volumétrie par hôte =="
for h in lab-linux-01 lab-linux-03; do
  n=$(cat /var/log/remote/"$h"/*.log 2>/dev/null | grep -c "test-0[123] centralisation")
  echo "$h : $n messages de test reçus"
done

echo
echo "== rotation configurée (simulation) =="
logrotate -d /etc/logrotate.d/remote-logs 2>&1 \
  | grep -E "considering log|rotating pattern|log needs rotating|does not need rotating" \
  | head -6

echo
echo "== certificats =="
openssl x509 -in /etc/rsyslog/tls/server.crt -noout -subject -enddate
openssl verify -CAfile /etc/rsyslog/tls/ca.crt /etc/rsyslog/tls/server.crt
