#!/usr/bin/env bash
# Projet 21-08 — Certificat TLS auto-signé (extrait du document, p. 14–15)
# Laboratoire uniquement : en production, utiliser une CA interne ou Let's Encrypt.

set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "Exécuter avec sudo." >&2
  exit 1
fi

openssl req -new -x509 -days 3650 -nodes \
  -out /etc/ssl/certs/mail.crt \
  -keyout /etc/ssl/private/mail.key \
  -subj "/C=FR/ST=Paris/L=Paris/O=Lab/OU=Info/CN=mail.lab.local"

chmod 644 /etc/ssl/certs/mail.crt
chmod 640 /etc/ssl/private/mail.key
chgrp ssl-cert /etc/ssl/private/mail.key
usermod -aG ssl-cert dovecot

openssl x509 -in /etc/ssl/certs/mail.crt -text -noout | grep -E 'Subject:|Not After'
echo "[OK] Certificat installé. Vérifier que la clé privée n'est jamais publiée."
