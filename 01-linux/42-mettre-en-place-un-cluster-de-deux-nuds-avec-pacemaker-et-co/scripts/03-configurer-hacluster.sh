#!/bin/bash
# 03 — Prépare le compte hacluster et le service pcsd sur chaque nœud.
# Le mot de passe est généré hors dépôt et déposé dans /root/.42-hacluster-pass (600).
set -euo pipefail

PASSFILE=/root/.42-hacluster-pass
if [ ! -s "$PASSFILE" ]; then
  echo "ERREUR : $PASSFILE absent" >&2
  exit 1
fi
chmod 600 "$PASSFILE"

echo "=== Préparation de hacluster et pcsd ==="
echo "date : $(date --iso-8601=seconds) — hôte : $(hostname)"
echo "compte hacluster avant : $(getent passwd hacluster | cut -d: -f1,3,6,7)"

# Mot de passe passé par stdin à chpasswd : il n'apparaît ni dans ps ni dans le journal.
printf 'hacluster:%s\n' "$(tr -d '\r\n' < "$PASSFILE")" | chpasswd -c SHA512

systemctl enable --now pcsd >/dev/null 2>&1
systemctl restart pcsd
echo "pcsd : enabled=$(systemctl is-enabled pcsd) active=$(systemctl is-active pcsd)"
echo "compte hacluster après : $(getent passwd hacluster | cut -d: -f1,3,6,7)"
ss -tlnp 2>/dev/null | grep -E ':(2224)\b' || true
echo
echo "-- version pcs --"
pcs --version
echo
echo "-- corosync / pacemaker --"
corosync -v 2>/dev/null | head -2 || true
crm_mon --version 2>/dev/null || pacemakerd --version 2>/dev/null | head -1 || true
echo
echo "-- /etc/hosts --"
grep -E 'lab-linux-0[34]' /etc/hosts || true
echo
echo "terminé : $(date --iso-8601=seconds)"
