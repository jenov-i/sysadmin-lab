#!/bin/bash
# Capture 06 — etat apres nettoyage et contre-verification (vue console).
set -uo pipefail
echo
echo "=== 11-503 · Nettoyage et contre-verification (lab-linux-04) ==="
echo
echo "-- Compte, secret et regle temporaires --"
echo "  victime           : $(id victime 2>&1)"
echo "  /root/.503-...    : $(ls -l /root/.503-mot-de-passe 2>&1 | cut -d: -f2-)"
echo "  iptables DROP     : $(iptables -S INPUT | grep -- '-j DROP' || echo aucune regle DROP)"
echo
echo "-- Journaux --"
echo "  /var/log/auth.log              : $(wc -l < /var/log/auth.log) ligne(s), $(stat -c %s /var/log/auth.log) octets"
echo "  /var/log/auth.log.scenario-503 : $(wc -l < /var/log/auth.log.scenario-503) ligne(s), $(stat -c %s /var/log/auth.log.scenario-503) octets"
echo "  sha256 scenario : $(sha256sum /var/log/auth.log.scenario-503 | cut -c1-48)..."
echo
echo "-- Services et configuration --"
echo "  ssh     : $(systemctl is-active ssh)/$(systemctl is-enabled ssh)"
echo "  rsyslog : $(systemctl is-active rsyslog)/$(systemctl is-enabled rsyslog)"
echo "  sshd -t : $(sshd -t 2>&1 && echo OK)"
echo
echo "-- Le detecteur reste exploitable sur le journal fige --"
bash /tmp/03-analyser-authlog.sh /var/log/auth.log.scenario-503 --resume 2>&1 \
  | grep -E 'Evenements|192.168.99.11|Verdict global|ALERTE' | head -6 | cut -c1-94 | sed 's/^/  /'
