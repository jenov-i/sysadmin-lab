#!/bin/bash
# 08-scenario-incident.sh — rejoue l'incident de démonstration du SOC.
# À exécuter sur lab-linux-02 (192.168.99.12, root) une fois les scripts 01 à 07
# passés :
#   1. dépôt d'un fichier marqueur dans /opt/soc-demo sur lab-linux-03
#      → FIM temps réel → règle locale 100210 (niveau 12) → webhook n8n
#      → alerte DFIR-IRIS Critical → escalade automatique en cas ;
#   2. 9 tentatives SSH avec des utilisateurs inexistants depuis une adresse
#      secondaire 192.168.99.50 (portée par ens33 de lab-linux-02, pour ne pas
#      couper l'accès d'administration depuis .12) vers .13
#      → règle 5712 (niveau 10) → alerte IRIS High (pas d'escalade, seuil 12)
#      → réponse active firewall-drop sur l'agent 001 pendant 300 s.
# Les preuves sont ensuite relevées par les commandes de synthèse en fin de script.
set -uo pipefail

TARGET=192.168.99.13
SRC_ALIAS=192.168.99.50
IRIS=https://127.0.0.1:9443
KEYFILE=/root/iris-admin-api-key.txt

echo "== Scénario incident SOC 11-538 · $(date -Is) =="

echo
echo "== 1. Dépôt d'un fichier marqueur dans /opt/soc-demo sur lab-linux-03 =="
MARKER="incident-fim-$(date +%s).txt"
if [ "$(hostname)" = "lab-linux-02" ] && [ -d /opt/soc-demo ]; then
  echo "  (exécution locale)"
  echo "Preuve incident SOC 11-538 - depot fichier suspect" > "/opt/soc-demo/$MARKER"
  chmod 644 "/opt/soc-demo/$MARKER"
  ls -la /opt/soc-demo | sed 's/^/  /'
elif timeout 8 ssh -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null root@"$TARGET" true 2>/dev/null; then
  ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null root@"$TARGET" \
    "printf '%s\n' 'Preuve incident SOC 11-538 - depot fichier suspect' > /opt/soc-demo/$MARKER && chmod 644 /opt/soc-demo/$MARKER && ls -la /opt/soc-demo"
else
  echo "  Déposer le fichier sur lab-linux-03 :"
  echo "  echo 'Preuve incident SOC 11-538 - depot fichier suspect' > /opt/soc-demo/$MARKER"
fi
sleep 8

echo
echo "== 2. Force brute SSH depuis $SRC_ALIAS vers $TARGET (9 utilisateurs inexistants) =="
ip addr replace "$SRC_ALIAS/24" dev ens33
ip -4 addr show ens33 | grep -E 'inet ' | sed 's/^/  /'
for i in $(seq 1 9); do
  out=$(timeout 5 ssh -b "$SRC_ALIAS" -o BatchMode=yes -o PreferredAuthentications=none \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=2 \
    "intrus$i@$TARGET" true 2>&1)
  rc=$?
  printf '  tentative %d/9 : rc=%s (%s)\n' "$i" "$rc" "$(echo "$out" | tail -1 | cut -c1-80)"
  sleep 1
done
sleep 8
ip addr del "$SRC_ALIAS/24" dev ens33 2>/dev/null || true

echo
echo "== 3. Alertes Wazuh déclenchées =="
python3 - <<'PY'
import json
found = {}
for line in open('/var/ossec/logs/alerts/alerts.json'):
    try:
        a = json.loads(line)
    except Exception:
        continue
    rid = str(a.get('rule', {}).get('id'))
    if rid in ('100210', '5712'):
        found[rid] = a
for rid in ('100210', '5712'):
    a = found.get(rid)
    if not a:
        print(f'  règle {rid} : absente')
        continue
    r = a['rule']
    print(f"  règle {rid} | niveau {r.get('level')} | {a.get('timestamp')} | {r.get('description')}")
PY

echo
echo "== 4. Intégration Wazuh -> n8n =="
tail -3 /var/ossec/logs/soc-integration.log 2>/dev/null | sed 's/^/  /'

echo
echo "== 5. Alertes et cas DFIR-IRIS (API v2) =="
if [ -r "$KEYFILE" ]; then
  KEY=$(cat "$KEYFILE")
  curl -sk -H "Authorization: Bearer $KEY" "$IRIS/api/v2/alerts?per_page=50" | python3 -c '
import json, sys
d = json.load(sys.stdin)
for a in sorted(d.get("data", []), key=lambda x: x["alert_id"]):
    print("  alerte #%s | %s | %s | cas %s | %s" % (
        a["alert_id"], a["severity"]["severity_name"], a["status"]["status_name"],
        a.get("cases"), a["alert_title"][:80]))'
  curl -sk -H "Authorization: Bearer $KEY" "$IRIS/api/v2/cases?per_page=50" | python3 -c '
import json, sys
d = json.load(sys.stdin)
for c in sorted(d.get("data", []), key=lambda x: x["case_id"]):
    print("  cas #%s | %s" % (c["case_id"], c["case_name"]))'
else
  echo "  clé API IRIS absente ($KEYFILE)"
fi

echo
echo "== 6. Réponse active (journal agent lab-linux-03, à relever sur .13) =="
echo "  grep firewall-drop /var/ossec/logs/active-responses.log"
echo "  iptables -S INPUT   # règle DROP pour $SRC_ALIAS pendant 300 s"
