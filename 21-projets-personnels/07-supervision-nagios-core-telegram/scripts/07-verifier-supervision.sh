#!/bin/bash
# ============================================================
# 07 — Contrôle de l'état de la plateforme de supervision
# Services, ports, interface web, configuration Nagios et
# plugins clés. À exécuter sur nagios-srv.
# ============================================================
set -euo pipefail

NAGIOS_BIN="/usr/local/nagios/bin/nagios"
PLUGINS="/usr/local/nagios/libexec"

echo "== Services =="
systemctl is-active nagios apache2
systemctl is-enabled nagios

echo "== Version et configuration =="
"$NAGIOS_BIN" --version
"$NAGIOS_BIN" -v /usr/local/nagios/etc/nagios.cfg | tail -n 4

echo "== Écoute et interface web =="
ss -tulpn | grep -E ':(80|443)\b' || true
curl -s -o /dev/null -w 'http://192.168.99.10/nagios -> HTTP %{http_code}\n' http://192.168.99.10/nagios || true

echo "== Contrôles des cibles =="
"$PLUGINS/check_ping" -H 192.168.99.20 -w 100.0,20% -c 500.0,60% -p 5 || true
"$PLUGINS/check_ssh" -t 10 192.168.99.20 || true
"$PLUGINS/check_http" -I 192.168.99.20 -w 1 -c 3 || true
"$PLUGINS/check_http" -S -I 192.168.99.20 -w 1 -c 3 || true
"$PLUGINS/check_dns" -H srv-linux.m1.lab -s 192.168.99.20 -a 192.168.99.20 -w 1 -c 3 || true
"$PLUGINS/check_tcp" -H 192.168.99.30 -p 3389 || true

echo "== Journal Telegram (dernières lignes) =="
tail -n 5 /usr/local/nagios/var/telegram.log || true
