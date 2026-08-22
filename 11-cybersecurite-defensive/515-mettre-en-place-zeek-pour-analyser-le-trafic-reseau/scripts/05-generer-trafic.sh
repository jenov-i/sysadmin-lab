#!/bin/bash
# 05-generer-trafic.sh — campagne de test depuis lab-linux-01 vers lab-linux-02.
# Trafic légitime, puis signaux couverts par les détections Zeek maison.
set -uo pipefail

SSH_OPTS=(-i "$HOME/.ssh/id_ed25519"
          -o StrictHostKeyChecking=no
          -o UserKnownHostsFile=/dev/null
          -o ConnectTimeout=8
          -o LogLevel=ERROR)
SRV=192.168.99.12
CLI=192.168.99.11
ZEEK=/opt/zeek

run() { local ip="$1"; shift; ssh "${SSH_OPTS[@]}" "test@$ip" "$@"; }

echo "==== campagne Zeek $(date -Is) ===="
echo "source : lab-linux-01 ($CLI) → cible surveillée : lab-linux-02 ($SRV)"

echo
echo "== 0. journaux Zeek remis à zéro =="
run "$SRV" "sudo $ZEEK/bin/zeekctl restart >/dev/null 2>&1; sleep 3; sudo $ZEEK/bin/zeekctl status | tail -1"

echo
echo "== 1. trafic légitime (aucune notice attendue) =="
run "$CLI" "for u in / /index.html; do curl -s -o /dev/null -w \"GET \$u → HTTP %{http_code}\\n\" http://$SRV\$u; done; echo -n 'DNS www.lab.test → '; dig +short @$SRV www.lab.test | head -1"
sleep 6

echo
echo "== 2. signaux suspects =="
echo "-- 2a. lecture de /.env --"
run "$CLI" "curl -s -o /dev/null -w 'GET /.env → HTTP %{http_code}\n' http://$SRV/.env"
echo "-- 2b. scanner Nikto (User-Agent) --"
run "$CLI" "curl -s -o /dev/null -w 'GET / avec UA Nikto → HTTP %{http_code}\n' -A 'Nikto/2.5.0' http://$SRV/"
echo "-- 2c. dépôt Git exposé --"
run "$CLI" "curl -s -o /dev/null -w 'GET /.git/config → HTTP %{http_code}\n' http://$SRV/.git/config"
echo "-- 2d. requête DNS d'exfiltration --"
run "$CLI" "echo -n 'DNS exfil.lab.test → '; dig +short @$SRV exfil.lab.test | head -1"
echo "-- 2e. six connexions SSH en échec en moins de 10 s --"
run "$CLI" "for i in 1 2 3 4 5 6; do ssh -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o PreferredAuthentications=publickey -o ConnectTimeout=2 test@$SRV true 2>/dev/null || true; done; echo '  6 tentatives SSH terminées'"

sleep 5

echo
echo "== 3. notices produites =="
NOTICES="$ZEEK/bin/zeek-cut ts note msg sub < $ZEEK/logs/current/notice.log | head -30"
run "$SRV" "sudo bash -c '$NOTICES' 2>/dev/null || echo 'aucune notice'"

echo
echo "== 4. comptage des journaux =="
COMPTE="wc -l $ZEEK/logs/current/conn.log $ZEEK/logs/current/http.log $ZEEK/logs/current/dns.log $ZEEK/logs/current/ssh.log $ZEEK/logs/current/notice.log"
run "$SRV" "sudo bash -c '$COMPTE'"
