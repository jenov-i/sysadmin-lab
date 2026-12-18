#!/bin/bash
# 04-configurer-zeek.sh — ZeekControl sur ens33, script de détection et service.
# Usage : sudo bash 04-configurer-zeek.sh /tmp/zeek-bundle
set -euo pipefail

BUNDLE="${1:-/tmp/zeek-bundle}"
ZEEK=/opt/zeek

echo "== Script de détection =="
install -m 0644 "$BUNDLE/lab-detection.zeek" "$ZEEK/share/zeek/site/lab-detection.zeek"
wc -l "$ZEEK/share/zeek/site/lab-detection.zeek"

echo
echo "== Interface surveillée : ens33 =="
cp -n "$ZEEK/etc/node.cfg" "$ZEEK/etc/node.cfg.orig"
sed -i 's/^interface=.*/interface=ens33/' "$ZEEK/etc/node.cfg"
grep -E '^\[|^type=|^interface=' "$ZEEK/etc/node.cfg"

echo
echo "== Réseau du labo déclaré =="
if ! grep -q '192.168.99.0/24' "$ZEEK/etc/networks.cfg"; then
  printf '\n# Réseau VMware du labo\n192.168.99.0/24\tLab VMware vmnet8\n' >> "$ZEEK/etc/networks.cfg"
fi
grep -v '^#' "$ZEEK/etc/networks.cfg" | grep -v '^$'

echo
echo "== local.zeek : détections locales =="
if [ ! -f "$ZEEK/share/zeek/site/local.zeek.orig" ]; then
  cp "$ZEEK/share/zeek/site/local.zeek" "$ZEEK/share/zeek/site/local.zeek.orig"
fi
cp "$ZEEK/share/zeek/site/local.zeek.orig" "$ZEEK/share/zeek/site/local.zeek"
cat >> "$ZEEK/share/zeek/site/local.zeek" <<'EOF'

# --- Labo 11-515 : chargement des détections maison ---
@load lab-detection
EOF
tail -5 "$ZEEK/share/zeek/site/local.zeek"

echo
echo "== Contrôle de syntaxe des scripts =="
for f in "$ZEEK/share/zeek/site/lab-detection.zeek" "$ZEEK/share/zeek/site/local.zeek"; do
  sortie=$("$ZEEK/bin/zeek" -b "$f" 2>&1) || true
  if printf '%s' "$sortie" | grep -q 'fatal error'; then
    printf '%s\n' "$sortie"
    echo "syntaxe invalide : $f"
    exit 1
  fi
  echo "  $(basename "$f") : syntaxe valide"
done

echo
echo "== Déploiement ZeekControl =="
"$ZEEK/bin/zeekctl" deploy
sleep 3
"$ZEEK/bin/zeekctl" status

echo
echo "== Journaux produits =="
ls -lh "$ZEEK/logs/current/" | sed 's/^/  /'

echo
echo "== Unité systemd pour le démarrage automatique =="
cat > /etc/systemd/system/zeek.service <<'EOF'
[Unit]
Description=Zeek network security monitor (standalone)
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/opt/zeek/bin/zeekctl deploy
ExecStop=/opt/zeek/bin/zeekctl stop
TimeoutStartSec=120

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable zeek >/dev/null
systemctl is-enabled zeek

echo
echo "== Processus Zeek =="
ps -eo pid,cmd | grep '[/]opt/zeek/bin/zeek' | cut -c1-110
