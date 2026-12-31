#!/bin/bash
# 05-configurer-siem.sh — règles locales, intégration n8n (SOAR) et réponse
# automatique firewall-drop sur le manager Wazuh (lab-linux-02).
set -euo pipefail

CONF=/var/ossec/etc/ossec.conf
RULES=/var/ossec/etc/rules/local_rules.xml
INTEG=/var/ossec/integrations/custom-soc.py
HOOK="http://192.168.99.12:5678/webhook/soc-alert"

echo "== Configuration du SIEM Wazuh sur $(hostname) ($(date -Is)) =="

echo
echo "== Règle locale 100210 : FIM /opt/soc-demo =="
cp -n "$RULES" "${RULES}.orig" 2>/dev/null || true
cat > "$RULES" <<'XML'
<group name="soc_demo,syscheck,">
  <!-- Dépôt ou modification d'un fichier dans la zone surveillée /opt/soc-demo. -->
  <rule id="100210" level="12">
    <if_sid>550,553,554</if_sid>
    <field name="file">^/opt/soc-demo/</field>
    <description>SOC demo: fichier suspect depose dans /opt/soc-demo</description>
    <group>soc_demo,fim,</group>
  </rule>
</group>
XML
grep -c '<rule ' "$RULES" | sed 's/^/  règles locales : /'

echo
echo "== Script d'intégration custom-soc.py (webhook n8n) =="
cat > "$INTEG" <<'PY'
#!/usr/bin/env python3
"""Intégration Wazuh -> n8n (SOAR) : relaie l'alerte JSON au webhook."""
import json
import sys
import urllib.request

DEFAULT_HOOK = "http://192.168.99.12:5678/webhook/soc-alert"
LOG = "/var/ossec/logs/soc-integration.log"


def log(msg: str) -> None:
    try:
        with open(LOG, "a", encoding="utf-8") as fh:
            fh.write(msg + "\n")
    except OSError:
        pass


def main() -> int:
    if len(sys.argv) < 2:
        log("custom-soc: argument alerte manquant")
        return 2
    alert_file = sys.argv[1]
    hook = DEFAULT_HOOK
    for arg in sys.argv[2:]:
        if arg.startswith("http"):
            hook = arg
            break
    try:
        with open(alert_file, encoding="utf-8") as fh:
            alert = json.load(fh)
    except Exception as exc:  # noqa: BLE001
        log(f"custom-soc: lecture alerte impossible: {exc}")
        return 3
    rule = alert.get("rule", {})
    body = json.dumps(alert).encode("utf-8")
    req = urllib.request.Request(
        hook, data=body, headers={"Content-Type": "application/json"}, method="POST"
    )
    try:
        with urllib.request.urlopen(req, timeout=8) as resp:
            log(f"custom-soc: rule={rule.get('id')} level={rule.get('level')} "
                f"agent={alert.get('agent', {}).get('name')} http={resp.status}")
    except Exception as exc:  # noqa: BLE001
        log(f"custom-soc: POST {hook} echec: {exc}")
        return 4
    return 0


if __name__ == "__main__":
    sys.exit(main())
PY
# Wazuh-integratord exige un lanceur exécutable sans extension à côté du .py
# (même convention que slack / pagerduty / shuffle).
cat > "${INTEG%.py}" <<'SH'
#!/bin/sh
# SOC-DEMO-11-538 : lanceur de l'intégration Wazuh -> n8n.
exec /var/ossec/framework/python/bin/python3 /var/ossec/integrations/custom-soc.py "$@"
SH
chown root:wazuh "$INTEG" "${INTEG%.py}" 2>/dev/null || chown root:ossec "$INTEG" "${INTEG%.py}"
chmod 750 "$INTEG" "${INTEG%.py}"
touch /var/ossec/logs/soc-integration.log
chown root:wazuh /var/ossec/logs/soc-integration.log 2>/dev/null || true
chmod 660 /var/ossec/logs/soc-integration.log

echo
echo "== Blocs integration + active-response dans ossec.conf =="
cp -n "$CONF" "${CONF}.orig" 2>/dev/null || true
python3 - "$HOOK" <<'PY'
import re
import sys
hook = sys.argv[1]
p = '/var/ossec/etc/ossec.conf'
s = open(p).read()
bloc = f"""  <!-- SOC-DEMO-11-538 : intégration n8n + réponse active force brute -->
  <integration>
    <name>custom-soc</name>
    <hook_url>{hook}</hook_url>
    <level>10</level>
    <alert_format>json</alert_format>
  </integration>

  <command>
    <name>firewall-drop</name>
    <executable>firewall-drop</executable>
    <timeout_allowed>yes</timeout_allowed>
  </command>

  <active-response>
    <command>firewall-drop</command>
    <location>defined-agent</location>
    <agent_id>001</agent_id>
    <rules_id>5712</rules_id>
    <timeout>300</timeout>
  </active-response>

"""
pattern = re.compile(r"  <!-- SOC-DEMO-11-538.*?</active-response>\n\n?", re.S)
if pattern.search(s):
    s = pattern.sub(bloc, s, count=1)
    print("  blocs mis à jour (idempotent)")
else:
    idx = s.rfind('</ossec_config>')
    s = s[:idx] + "\n" + bloc + s[idx:]
    print("  blocs insérés")
open(p, 'w').write(s)
PY

echo
echo "== Validation de la configuration manager =="
/var/ossec/bin/wazuh-analysisd -t 2>&1 | tail -5 | sed 's/^/  /' || true

echo
echo "== Redémarrage du manager =="
systemctl restart wazuh-manager
sleep 8
printf '  wazuh-manager : %s / %s\n' "$(systemctl is-active wazuh-manager)" "$(systemctl is-enabled wazuh-manager)"

echo
echo "== Intégration et réponse active vues par le manager =="
grep -n -A6 "custom-soc" "$CONF" | sed 's/^/  /'
echo
grep -n -A8 "<active-response>" "$CONF" | sed 's/^/  /'
echo
/var/ossec/bin/wazuh-control status 2>/dev/null | sed 's/^/  /' | head -12 || true
