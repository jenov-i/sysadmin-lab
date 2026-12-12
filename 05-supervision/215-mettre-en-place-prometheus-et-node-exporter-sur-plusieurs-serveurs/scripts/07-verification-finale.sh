#!/bin/bash
# 07-verification-finale.sh — état consolidé de la supervision, sur lab-linux-02.
set -u

echo "==== vérification finale $(date -Is) ===="

echo "== services =="
for s in prometheus prometheus-alertmanager prometheus-node-exporter; do
  printf '%-28s %s\n' "$s" "$(systemctl is-active "$s")"
done

echo
echo "== écouteurs =="
ss -tlnp | grep -E ':(9090|9093|9100)\b'

echo
echo "== cibles (4 attendues) =="
curl -s 'http://127.0.0.1:9090/api/v1/query?query=up' \
  | jq -r '.data.result[] | "\(.metric.job) \(.metric.hostname // "-") up=\(.value[1])"'

echo
echo "== règles =="
curl -s http://127.0.0.1:9090/api/v1/rules \
  | jq -r '.data.groups[] | "\(.name): \([.rules[].name] | join(", "))"'

echo
echo "== alertes en cours =="
curl -s http://127.0.0.1:9090/api/v1/alerts | jq -r '.data.alerts | length'

echo
echo "== versions =="
prometheus --version 2>&1 | head -1
prometheus-alertmanager --version 2>&1 | head -1
dpkg-query -W -f='${Package} ${Version}\n' prometheus prometheus-alertmanager prometheus-node-exporter

echo
echo "== rétention Prometheus =="
grep -E "retention|storage.tsdb.path" /etc/default/prometheus 2>/dev/null || \
  systemctl cat prometheus | grep -E "retention|storage.tsdb.path" || \
  echo "rétention par défaut : 15 jours"
du -sh /var/lib/prometheus 2>/dev/null
