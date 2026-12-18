#!/bin/bash
# Capture 04 — sortie resumee du detecteur sur le journal fige.
set -uo pipefail
echo
echo "=== 11-503 · Detection de force brute SSH · 03-analyser-authlog.sh --resume ==="
echo
bash /tmp/03-analyser-authlog.sh /var/log/auth.log.scenario-503 --resume --seuil 10 --fenetre 60 2>&1 \
  | grep -vE '^(  [a-z]+ +[0-9]+ echec|-- Comptes|  oracle|  deploy|  support|  admin|  ubuntu|  postgres|  stagiaire|  root|  test|  victime)' \
  | head -22 | fold -s -w 88 | sed 's/^/  /'
