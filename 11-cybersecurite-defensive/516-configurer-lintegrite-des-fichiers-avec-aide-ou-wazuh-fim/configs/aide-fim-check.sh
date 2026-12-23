#!/bin/bash
# Cycle FIM AIDE exécuté par le timer systemd aide-fim.timer (chaque minute).
# Journalise chaque cycle dans /var/log/aide-fim.log et conserve le rapport
# complet en cas d'alerte dans /var/log/aide-fim-<horodatage>.txt.
set -uo pipefail

CFG=/etc/aide/aide-soc.conf
DB=/var/lib/aide/aide-soc.db
LOG=/var/log/aide-fim.log
LOCK=/run/aide-fim.lock
TS=$(date -Is)

exec 9>"$LOCK"
if ! flock -n 9; then
  printf '%s cycle ignoré (verrou actif)\n' "$TS" >> "$LOG"
  exit 0
fi

if [ ! -f "$DB" ]; then
  printf '%s BASE ABSENTE (%s)\n' "$TS" "$DB" >> "$LOG"
  exit 0
fi

OUT=$(mktemp /tmp/aide-fim.XXXXXX)
aide --config="$CFG" --check >"$OUT" 2>&1
RC=$?

if [ "$RC" -eq 0 ]; then
  printf '%s OK aucune modification (code 0)\n' "$TS" >> "$LOG"
else
  HORO=$(date +%Y%m%dT%H%M%S)
  RAPPORT="/var/log/aide-fim-$HORO.txt"
  cp -f "$OUT" "$RAPPORT"
  chmod 640 "$RAPPORT"
  {
    printf '%s ALERTE FIM : modifications detectees (code %s) rapport=%s\n' "$TS" "$RC" "$RAPPORT"
    echo "  -- resume AIDE --"
    grep -E '^(Summary:|  (Total number of entries|Added entries|Removed entries|Changed entries))' "$OUT" | sed 's/^/  /'
    echo "  -- entrees modifiees (extrait) --"
    grep -E '^[[:space:]]*(f|d|l)[ :+>|]|^[[:space:]]*/' "$OUT" | head -30 | sed 's/^/  /'
  } >> "$LOG"
  logger -p auth.warning -t aide-fim "ALERTE FIM code=$RC rapport=$RAPPORT"
fi
rm -f "$OUT"
exit 0
