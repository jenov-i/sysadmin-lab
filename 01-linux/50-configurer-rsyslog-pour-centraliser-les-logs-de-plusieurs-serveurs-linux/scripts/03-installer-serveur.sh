#!/bin/bash
# 03-installer-serveur.sh — prépare lab-linux-02 comme collecteur rsyslog.
# Usage : sudo bash 03-installer-serveur.sh /tmp/rsyslog-bundle
set -euo pipefail

BUNDLE="${1:-/tmp/rsyslog-bundle}"

echo "== Paquets =="
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq rsyslog-gnutls logrotate

echo "== AppArmor : accès au matériel TLS =="
install -m 0644 "$BUNDLE/usr.sbin.rsyslogd.local" \
  /etc/apparmor.d/local/usr.sbin.rsyslogd
apparmor_parser -r /etc/apparmor.d/usr.sbin.rsyslogd
aa-status | grep -c "profiles are in enforce mode"

echo "== Certificats =="
install -d -m 0750 -o root -g syslog /etc/rsyslog/tls
install -m 0640 -o root -g syslog "$BUNDLE/ca.crt"     /etc/rsyslog/tls/ca.crt
install -m 0640 -o root -g syslog "$BUNDLE/server.crt" /etc/rsyslog/tls/server.crt
install -m 0640 -o root -g syslog "$BUNDLE/server.key" /etc/rsyslog/tls/server.key

echo "== Configuration =="
install -m 0644 "$BUNDLE/10-remote-server.conf" /etc/rsyslog.d/10-remote-server.conf
install -m 0644 "$BUNDLE/remote-logs"           /etc/logrotate.d/remote-logs
install -d -m 0750 /var/log/remote
chown syslog:adm /var/log/remote
chmod 0750 /var/log/remote

rsyslogd -N1

echo "== Redémarrage =="
systemctl restart rsyslog
sleep 2
systemctl is-active rsyslog
ss -tlnp | grep 6514
ss -ulnp | grep 514

echo "== Certificat présenté =="
openssl x509 -in /etc/rsyslog/tls/server.crt -noout -subject -dates
