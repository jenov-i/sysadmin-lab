#!/bin/bash
# 04-configurer-agent.sh — collecte auth.log + FIM /opt/soc-demo sur lab-linux-03.
set -euo pipefail

CONF=/var/ossec/etc/ossec.conf
echo "== Configuration agent Wazuh (collecte + FIM) sur $(hostname) ($(date -Is)) =="

cp -n "$CONF" "${CONF}.orig"
if ! grep -q "SOC-DEMO-11-538" "$CONF"; then
  cp "$CONF" /tmp/ossec-conf-agent.avant
  python3 - <<'PY'
p = '/var/ossec/etc/ossec.conf'
s = open(p).read()
bloc = """
  <!-- SOC-DEMO-11-538 : collecte auth.log + FIM /opt/soc-demo -->
  <localfile>
    <log_format>syslog</log_format>
    <location>/var/log/auth.log</location>
  </localfile>
  <syscheck>
    <directories check_all="yes" report_changes="yes" realtime="yes">/opt/soc-demo</directories>
  </syscheck>
"""
idx = s.rfind('</ossec_config>')
s = s[:idx] + bloc + s[idx:]
open(p, 'w').write(s)
PY
  echo "  blocs localfile/syscheck insérés dans ossec.conf"
else
  echo "  blocs déjà présents (idempotent)"
fi

mkdir -p /opt/soc-demo
chmod 755 /opt/soc-demo

echo
echo "== Test syntaxique de la configuration agent =="
/var/ossec/bin/wazuh-agentd -t 2>&1 | tail -3 | sed 's/^/  /' || true

echo
echo "== Redémarrage de wazuh-agent =="
systemctl restart wazuh-agent
sleep 4
printf '  service : %s / %s\n' "$(systemctl is-active wazuh-agent)" "$(systemctl is-enabled wazuh-agent)"

echo
echo "== Blocs actifs (extrait) =="
grep -n -A3 -E "SOC-DEMO-11-538|/opt/soc-demo|/var/log/auth.log" "$CONF" | sed 's/^/  /'

echo
echo "== Journal agent après redémarrage =="
tail -12 /var/ossec/logs/ossec.log | sed 's/^/  /'
