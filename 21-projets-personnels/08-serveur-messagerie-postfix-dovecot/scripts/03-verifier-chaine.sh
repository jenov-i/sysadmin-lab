#!/usr/bin/env bash
# Projet 21-08 — Vérifications de la chaîne Postfix/Dovecot/DNS (document p. 8, 12, 23, 30)
# Script de contrôle non destructif ; n'affiche ni mot de passe ni secret.

set -uo pipefail
ok=0; ko=0
check() { # check "libellé" "commande"
  local label="$1" cmd="$2"
  if bash -c "$cmd" >/dev/null 2>&1; then
    printf '[ OK ] %s\n' "$label"; ok=$((ok+1))
  else
    printf '[ KO ] %s\n' "$label"; ko=$((ko+1))
  fi
}

systemctl is-active --quiet postfix && echo "[ OK ] service postfix actif" || echo "[ KO ] service postfix"
systemctl is-active --quiet dovecot && echo "[ OK ] service dovecot actif" || echo "[ KO ] service dovecot"
systemctl is-active --quiet spamassassin && echo "[ OK ] service spamassassin actif" || echo "[ KO ] service spamassassin"
systemctl is-active --quiet clamav-daemon && echo "[ OK ] service clamav-daemon actif" || echo "[ KO ] service clamav-daemon"
systemctl is-active --quiet bind9 && echo "[ OK ] service bind9 actif" || echo "[ KO ] service bind9"

check "Postfix ecoute sur 25 et 587" "ss -tlnp | grep -q ':25 ' && ss -tlnp | grep -q ':587 '"
check "Dovecot ecoute sur 993"      "ss -tlnp | grep -q ':993 '"
check "Sockets auth + lmtp presents" "ls /var/spool/postfix/private/auth >/dev/null && ls /var/spool/postfix/private/dovecot-lmtp >/dev/null"
check "Configuration Postfix valide" "postfix check"
check "Zone directe lab.local valide" "named-checkzone lab.local /etc/bind/zones/db.lab.local"
check "Zone inverse valide" "named-checkzone 20.168.192.in-addr.arpa /etc/bind/zones/db.192.168.20"
check "MX lab.local resolu" "dig +short @127.0.0.1 lab.local MX | grep -q 'mail-srv.lab.local'"
check "SPF lab.local publie" "dig +short @127.0.0.1 lab.local TXT | grep -q 'v=spf1'"
check "TLS SMTP 587 operationnel" "echo QUIT | openssl s_client -starttls smtp -connect localhost:587 -brief 2>&1 | grep -qiE 'Protocol version: TLSv1\\.[23]'"
check "TLS IMAPS 993 operationnel" "echo QUIT | openssl s_client -connect localhost:993 -brief 2>&1 | grep -q 'Dovecot ready'"

printf '\nBilan : %d OK, %d KO\n' "$ok" "$ko"
[[ $ko -eq 0 ]]
