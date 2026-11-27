#!/bin/bash
# 09 — redémarrage de la VM pour vérifier la persistance.
set -euo pipefail
echo "redémarrage demandé à $(date -Is)"
systemctl reboot
