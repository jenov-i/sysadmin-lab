#!/bin/bash
# 05-verifier-alertes.sh — synthèse des alertes et de la capture, sur lab-linux-02.
set -u

EVE=/var/log/suricata/eve.json

echo "==== alertes Suricata $(date -Is) ===="
echo "service : $(systemctl is-active suricata) · $(suricata -V 2>&1)"

echo
echo "== alertes par règle (eve.json) =="
jq -r 'select(.event_type=="alert") | "\(.alert.signature_id)\t\(.alert.signature)"' "$EVE" \
  | sort | uniq -c | sed 's/^/  /'

echo
echo "== détail de la dernière alerte de chaque règle =="
jq -r 'select(.event_type=="alert") | "\(.alert.signature_id) \(.timestamp) \(.src_ip) → \(.dest_ip):\(.dest_port)"' "$EVE" \
  | sort -u -k1,1 | sed 's/^/  /'

echo
echo "== types d'événements journalisés =="
jq -r '.event_type' "$EVE" | sort | uniq -c | sort -rn | head -8 | sed 's/^/  /'

echo
echo "== statistiques du moteur (dernier relevé) =="
jq -c 'select(.event_type=="stats") | {capture: .stats.capture.kernel_packets, drops: .stats.capture.kernel_drops, decoder: .stats.decoder.pkts, alerts: .stats.detect.alert}' "$EVE" | tail -1

echo
echo "== fichiers produits =="
ls -lh /var/log/suricata/ | sed 's/^/  /'

echo
echo "== fast.log (toutes les alertes) =="
cat /var/log/suricata/fast.log 2>/dev/null | cut -c1-135
