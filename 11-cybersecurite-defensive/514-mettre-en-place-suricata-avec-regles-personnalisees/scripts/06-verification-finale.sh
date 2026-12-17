#!/bin/bash
# 06-verification-finale.sh — état consolidé du capteur Suricata, sur lab-linux-02.
set -u

echo "==== vérification finale $(date -Is) ===="
echo "== service et version =="
systemctl is-active suricata
suricata -V 2>&1
dpkg-query -W -f='${Package} ${Version}\n' suricata jq

echo
echo "== règles chargées =="
grep -c '^alert ' /etc/suricata/rules/local.rules
suricata -T -c /etc/suricata/suricata.yaml 2>&1 | tail -2

echo
echo "== configuration active (extraits) =="
grep -n 'HOME_NET: "\[192' /etc/suricata/suricata.yaml
grep -n 'interface: ens33' /etc/suricata/suricata.yaml | head -2
grep -n 'local.rules' /etc/suricata/suricata.yaml
grep -n -A2 '^\s*-\s*pcap-log:' /etc/suricata/suricata.yaml

echo
echo "== capture en cours =="
ps -eo pid,cmd | grep '[s]uricata' | cut -c1-100
ls -lh /var/log/suricata/fast.log /var/log/suricata/eve.json /var/log/suricata/log.pcap* 2>/dev/null

echo
echo "== paquets vus par la sonde (dernier relevé stats) =="
jq -c 'select(.event_type=="stats") | {ts: .timestamp, kernel_packets: .stats.capture.kernel_packets, kernel_drops: .stats.capture.kernel_drops, decoder_pkts: .stats.decoder.pkts, alerts: .stats.detect.alert}' /var/log/suricata/eve.json | tail -2

echo
echo "== trafic de test dans le pcap (ping + SYN vers 22) =="
PCAP=$(ls -t /var/log/suricata/log.pcap* 2>/dev/null | head -1)
if command -v tcpdump >/dev/null && [ -n "$PCAP" ]; then
  tcpdump -nr "$PCAP" 'src host 192.168.99.11 and (icmp or (tcp port 22 and tcp[tcpflags] & tcp-syn != 0))' 2>/dev/null | head -10
else
  echo "tcpdump absent ou pcap introuvable"
fi
