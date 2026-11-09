#!/bin/bash
# ============================================================
# 07 — Diagnostic global du labo VoIP/SIP
# Commandes réseau, Kamailio, Asterisk et DNS du guide de dépannage
# (p. 48–49). À lancer sur le serveur concerné ou un client.
# ============================================================
set -euo pipefail

echo "== Réseau =="
ip -br a || true
ping -c 3 192.168.50.20 || true
ping -c 3 192.168.50.30 || true
ping -c 3 192.168.50.41 || true
nc -zvu 192.168.50.20 5060 || true
ss -tulnp | grep -E ':(5060|53)\b' || true
command -v traceroute >/dev/null 2>&1 && traceroute -m 5 192.168.50.30 || true

echo "== Capture SIP (10 paquets max, port 5060) =="
if command -v tcpdump >/dev/null 2>&1; then
    timeout 8 tcpdump -i ens33 -nn -c 10 port 5060 || true
else
    echo "tcpdump absent."
fi

echo "== Kamailio =="
if command -v kamctl >/dev/null 2>&1; then
    kamctl ul show || true
    kamctl stats || true
    journalctl -u kamailio -n 20 --no-pager || true
fi

echo "== Asterisk =="
if command -v asterisk >/dev/null 2>&1; then
    asterisk -rx "pjsip show endpoints" || true
    asterisk -rx "pjsip show contacts" || true
    asterisk -rx "core show channels" || true
fi
tail -n 20 /var/log/asterisk/full 2>/dev/null || true

echo "== DNS =="
named-checkconf 2>/dev/null || true
dig @192.168.50.30 rtn.sn SRV +short 2>/dev/null || true
dig @192.168.50.30 rtn.sn NAPTR +short 2>/dev/null || true
