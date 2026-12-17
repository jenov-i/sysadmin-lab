#!/bin/bash
# 02-installer-suricata.sh — Suricata 6 sur lab-linux-02.
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive
echo "== Installation de Suricata =="
apt-get update -qq

# Le verrou dpkg peut être tenu par unattended-upgrades : on réessaie.
for essai in $(seq 1 15); do
  if apt-get install -y -qq suricata jq; then
    break
  fi
  if [ "$essai" = 15 ]; then
    echo "échec après 15 essais : verrou dpkg toujours tenu"
    exit 1
  fi
  echo "verrou dpkg, nouvel essai dans 20 s ($essai/15)"
  sleep 20
done

echo
echo "== Version =="
suricata -V

echo
echo "== Fichiers installés =="
dpkg-query -W -f='${Package} ${Version}\n' suricata jq
ls -l /etc/suricata/suricata.yaml /etc/suricata/rules 2>/dev/null

echo
echo "== État du service avant configuration =="
systemctl is-active suricata || true
