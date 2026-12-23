#!/usr/bin/env bash
# Projet 21-08 — Tests fonctionnels locaux et filtrage (document p. 14, 18, 27–30)
# Les identifiants SMTP/IMAP sont demandés interactivement (read -s), jamais écrits sur disque.

set -euo pipefail

echo "== Test 1 : remise locale via Postfix + Dovecot LMTP =="
echo 'Test de messagerie local' | sudo sendmail -f test@lab.local steven@lab.local
sleep 2
STEVE_HOME="$(getent passwd steven | cut -d: -f6)"
sudo find "$STEVE_HOME/Maildir/new" -type f -printf '%f %s octets\n' | head -3

echo
echo "== Test 2 : GTUBE (SpamAssassin) =="
TMP_SPAM="$(mktemp)"
cat > "$TMP_SPAM" <<'EOF'
From: spammer@example.com
To: steven@lab.local
Subject: Test GTUBE SpamAssassin

XJS*C4JDBQADN1.NSBN3*2IDNEN*GTUBE-STANDARD-ANTI-UBE-TEST-EMAIL*C.34X
EOF
spamc < "$TMP_SPAM" | grep -E 'X-Spam-Status|Subject' || true
rm -f "$TMP_SPAM"

echo
echo "== Test 3 : EICAR (ClamAV) =="
TMP_EICAR="$(mktemp)"
cat > "$TMP_EICAR" <<'EOF'
X5O!P%@AP[4\PZX54(P^)7CC)7}$EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*
EOF
clamscan "$TMP_EICAR" || true
rm -f "$TMP_EICAR"

echo
echo "== Test 4 : authentification SMTP 587 et IMAP 993 =="
read -r -p "Utilisateur de test (ex. steven) : " MAIL_USER
read -r -s -p "Mot de passe de $MAIL_USER : " MAIL_PASS; echo
TOKEN="$(printf '\0%s\0%s' "$MAIL_USER" "$MAIL_PASS" | base64 -w0)"
unset MAIL_PASS
printf 'EHLO client1.lab.local\nAUTH PLAIN %s\nQUIT\n' "$TOKEN" | \
  openssl s_client -starttls smtp -connect mail.lab.local:587 -quiet 2>/dev/null | \
  grep -E '235|authentication' || true
unset TOKEN
echo "Test IMAP : ouvrir une session TLS puis se connecter manuellement :"
echo "  openssl s_client -connect mail.lab.local:993 -quiet"
echo "  a1 LOGIN <utilisateur> <mot de passe>   (saisie manuelle, non journalisée)"
