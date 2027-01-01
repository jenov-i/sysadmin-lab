#!/bin/bash
# Capture 05 — journal de détection résumé (07-journal-detection.sh copié dans /tmp).
set -uo pipefail
printf '\033[?25l'
echo
echo
bash /tmp/07-journal-detection.sh /var/log/audit/scenario-518.log resume
