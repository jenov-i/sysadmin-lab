#!/usr/bin/env bash
# Projet 01-38 — Analyse des refus et correction du profil
# A executer apres 01-install-and-enforce-apparmor-nginx.sh
set -euo pipefail

LOG=/root/projet/logs/apparmor-denials.log
PROFILE=/etc/apparmor.d/usr.sbin.nginx

mkdir -p "$(dirname "$LOG")"

echo "[1/3] Extraction des refus AppArmor"
dmesg | grep 'apparmor="DENIED"' | tee "$LOG"
COUNT=$(grep -c 'apparmor="DENIED"' "$LOG" || true)
echo "Refus enregistres : $COUNT"

echo "[2/3] Analyse avec aa-logprof (detection des regles manquantes)"
printf 'F\n' | aa-logprof -f "$LOG" 2>/dev/null || \
  echo "aa-logprof interactif indisponible en SSH : analyse manuelle des chemins/capacites"

echo "[3/3] Verification du profil corrige"
grep -nE 'capability|/etc/nginx|/var/log/nginx|/var/www' "$PROFILE"
apparmor_parser -r "$PROFILE"
systemctl restart nginx
curl -s -o /dev/null -w 'HTTP %{http_code}\n' http://localhost/
