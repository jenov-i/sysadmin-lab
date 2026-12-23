#!/bin/bash
# ============================================================
# 06 — Vérification d'Asterisk et de Bind9 (asterisk-server 192.168.50.30)
# Contrôle les zones DNS, les endpoints PJSIP, le dialplan, les
# conférences, la messagerie vocale et les ports 53/5060.
# ============================================================
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Ce script doit être lancé avec sudo." >&2
    exit 1
fi

echo "== Bind9 : configuration et zones =="
named-checkconf
named-checkzone rtn.sn /etc/bind/db.rtn.sn || true
named-checkzone ec2lt.sn /etc/bind/db.ec2lt.sn || true
named-checkzone e164.arpa /etc/bind/db.e164.arpa || true
systemctl is-active bind9
dig @192.168.50.30 kamailio.rtn.sn A +short || true
dig @192.168.50.30 _sip._udp.rtn.sn SRV +short || true
dig @192.168.50.30 rtn.sn NAPTR +short || true
dig @192.168.50.30 0.0.0.5.0.2.8.3.3.1.2.2.e164.arpa NAPTR +short || true

echo "== Asterisk : service et ports =="
systemctl is-active asterisk
systemctl is-enabled asterisk
ss -tulnp | grep -E ':(5060|53)\b' || true

echo "== Asterisk CLI : endpoints, contacts, dialplan =="
asterisk -rx "core show version" || true
asterisk -rx "pjsip show endpoints" || true
asterisk -rx "pjsip show contacts" || true
asterisk -rx "pjsip show aors" || true
asterisk -rx "core show channels" || true
asterisk -rx "dialplan show lab-context" || true
asterisk -rx "confbridge list" || true

echo "== Messagerie vocale : stockage =="
ls -la /var/spool/asterisk/voicemail/lab-voicemail/1000/INBOX/ 2>/dev/null || \
    echo "Aucune boîte 1000/INBOX (créer un message via le test TP7)."
ls -la /var/spool/asterisk/voicemail/lab-voicemail/2000/INBOX/ 2>/dev/null || true
