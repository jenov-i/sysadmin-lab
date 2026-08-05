#!/bin/bash
# 04-installer-client.sh — configure une VM comme client rsyslog TLS.
# Usage : sudo bash 04-installer-client.sh <01|03> /tmp/rsyslog-bundle
set -euo pipefail

NUM="${1:-$(hostname | sed 's/.*-//')}"
case "$NUM" in
  01|02|03) ;;
  *) echo "numéro de client invalide : $NUM" >&2; exit 2 ;;
esac
BUNDLE="${2:-/tmp/rsyslog-bundle}"

echo "== Paquets =="
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq rsyslog-gnutls

echo "== AppArmor : accès au matériel TLS =="
install -m 0644 "$BUNDLE/usr.sbin.rsyslogd.local" \
  /etc/apparmor.d/local/usr.sbin.rsyslogd
apparmor_parser -r /etc/apparmor.d/usr.sbin.rsyslogd
aa-status | grep -c "profiles are in enforce mode"

echo "== Certificats =="
install -d -m 0750 -o root -g syslog /etc/rsyslog/tls
install -m 0640 -o root -g syslog "$BUNDLE/ca.crt"          /etc/rsyslog/tls/ca.crt
install -m 0640 -o root -g syslog "$BUNDLE/client${NUM}.crt" /etc/rsyslog/tls/client.crt
install -m 0640 -o root -g syslog "$BUNDLE/client${NUM}.key" /etc/rsyslog/tls/client.key

echo "== Configuration =="
install -m 0644 "$BUNDLE/50-remote.conf" /etc/rsyslog.d/50-remote.conf
rsyslogd -N1

echo "== Redémarrage =="
systemctl restart rsyslog
sleep 2
systemctl is-active rsyslog
echo "-- connexion vers 192.168.99.12:6514 --"
ss -tnp | grep 6514 || echo "pas encore de connexion (le serveur peut être arrêté)"

echo "== Certificat client =="
openssl x509 -in /etc/rsyslog/tls/client.crt -noout -subject -issuer
