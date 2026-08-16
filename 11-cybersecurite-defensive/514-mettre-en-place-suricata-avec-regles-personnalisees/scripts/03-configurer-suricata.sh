#!/bin/bash
# 03-configurer-suricata.sh — règles personnalisées et configuration du capteur.
# Usage : sudo bash 03-configurer-suricata.sh [/tmp/suricata-bundle]
set -euo pipefail

BUNDLE="${1:-/tmp/suricata-bundle}"
CONF=/etc/suricata/suricata.yaml

echo "== Règle personnalisée =="
install -m 0644 "$BUNDLE/local.rules" /etc/suricata/rules/local.rules
wc -l /etc/suricata/rules/local.rules
grep -c '^alert ' /etc/suricata/rules/local.rules

echo
echo "== Sauvegarde et adaptation de suricata.yaml =="
cp -n "$CONF" "$CONF.orig"
python3 - "$CONF" <<'EOF'
import re, sys
from pathlib import Path

p = Path(sys.argv[1])
s = p.read_text()
avant = s

# 1. Réseau protégé = réseau du labo.
s, n1 = re.subn(r'^(\s*)HOME_NET:.*$', r'\1HOME_NET: "[192.168.99.0/24]"', s, flags=re.M)
# 2. Capture sur ens33 (interface VMware du labo).
s, n2 = re.subn(r'^(\s*-\s*interface:\s*)eth0\s*$', r'\1ens33', s, flags=re.M)
# 3. Seules nos règles locales sont chargées.
s, n3 = re.subn(r'^(\s*-\s*)suricata\.rules\s*$', r'\1local.rules', s, flags=re.M)

# 4. Active pcap-log (preuve réseau) dans la section outputs.
lignes = s.splitlines(keepends=True)
for i, ligne in enumerate(lignes):
    if re.match(r'^\s*-\s*pcap-log:\s*$', ligne):
        for j in range(i + 1, min(i + 8, len(lignes))):
            if re.match(r'^\s*enabled:\s*no\s*$', lignes[j]):
                lignes[j] = re.sub(r'enabled:\s*no', 'enabled: yes', lignes[j])
                break
        break
s = ''.join(lignes)

if s == avant:
    print("configuration déjà à jour, aucune modification")
else:
    p.write_text(s)
    print(f"HOME_NET: {n1} remplacement(s), interface: {n2}, rule-files: {n3}")
EOF

echo
echo "== Vérification des changements =="
grep -n 'HOME_NET: \[' "$CONF" || true
grep -n 'interface: ens33' "$CONF" || true
grep -n 'local.rules' "$CONF" || true
grep -n -A3 '^\s*-\s*pcap-log:' "$CONF" | head -8 || true

echo
echo "== Test statique de la configuration =="
suricata -T -c "$CONF" -v 2>&1 | tail -12

echo
echo "== Démarrage du service =="
systemctl enable --now suricata
systemctl restart suricata
sleep 5
systemctl is-active suricata
systemctl --no-pager --lines=8 status suricata | sed -n '1,12p' || true

echo
echo "== Journal Suricata =="
tail -8 /var/log/suricata/suricata.log 2>/dev/null || true

echo
echo "== Fichiers créés =="
ls -l /var/log/suricata/ 2>/dev/null
