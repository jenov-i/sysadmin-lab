#!/bin/bash
# 07-tester-tls.sh — preuve du contrôle d'accès TLS, exécuté sur le serveur.
set -u

echo "== 1. Handshake avec un certificat client valide =="
timeout 6 openssl s_client -connect 192.168.99.12:6514 \
  -CAfile /etc/rsyslog/tls/ca.crt \
  -cert /tmp/rsyslog-bundle/client01.crt \
  -key /tmp/rsyslog-bundle/client01.key </dev/null 2>&1 \
  | grep -E "^subject=|^issuer=|Verify return code|Protocol|Cipher is"

echo
echo "== 2. Handshake sans certificat client : refus côté serveur =="
timeout 6 openssl s_client -connect 192.168.99.12:6514 \
  -CAfile /etc/rsyslog/tls/ca.crt </dev/null >/dev/null 2>&1 || true
sleep 1
journalctl -u rsyslog --since "2 min ago" --no-pager -o cat \
  | grep -E "peer did not provide|will be closed due to error" | tail -4 \
  || echo "aucun rejet journalisé"

echo
echo "== 3. Liste des pairs autorisés dans la configuration =="
grep -n "PermittedPeer" /etc/rsyslog.d/10-remote-server.conf
