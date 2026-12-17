#!/bin/bash
# 04-tester-regles.sh — génère du trafic légitime puis du trafic suspect depuis
# lab-linux-01 vers le serveur surveillé lab-linux-02, et relève les alertes.
# À exécuter depuis le poste d'administration.
set -uo pipefail

SSH_OPTS=(-i "$HOME/.ssh/id_ed25519"
          -o StrictHostKeyChecking=no
          -o UserKnownHostsFile=/dev/null
          -o ConnectTimeout=8
          -o LogLevel=ERROR)
SRV=192.168.99.12
CLI=192.168.99.11

run() { local ip="$1"; shift; ssh "${SSH_OPTS[@]}" "test@$ip" "$@"; }
eve_lignes() { run "$SRV" "sudo wc -l < /var/log/suricata/eve.json"; }

echo "==== test des règles personnalisées $(date -Is) ===="
echo "source : lab-linux-01 ($CLI) → cible surveillée : lab-linux-02 ($SRV)"

echo
echo "== 0. remise à zéro des journaux (archivés dans avant-test/) =="
run "$SRV" "sudo systemctl stop suricata; sudo mkdir -p /var/log/suricata/avant-test; sudo mv /var/log/suricata/eve.json /var/log/suricata/fast.log /var/log/suricata/stats.log /var/log/suricata/log.pcap* /var/log/suricata/avant-test/ 2>/dev/null; sudo systemctl start suricata; sleep 3; echo \"suricata : \$(systemctl is-active suricata)\"; sudo ls -1 /var/log/suricata/avant-test/ | wc -l | sed 's/^/fichiers archivés : /'"

N0=$(eve_lignes)
echo "lignes eve.json au départ : $N0"

echo
echo "== 1. trafic légitime (doit rester silencieux) =="
run "$CLI" "for u in / /index.html; do curl -s -o /dev/null -w \"GET \$u → HTTP %{http_code}\n\" http://$SRV\$u; done"
sleep 6
N1=$(eve_lignes)

echo
echo "== 2. trafic suspect =="
echo "-- 2a. ping ICMP vers le serveur surveillé --"
run "$CLI" "ping -c 3 -i 0.3 -W 2 $SRV | tail -2"
echo "-- 2b. lecture de /.env --"
run "$CLI" "curl -s -o /dev/null -w 'GET /.env → HTTP %{http_code}\n' http://$SRV/.env"
echo "-- 2c. scanner Nikto (User-Agent) --"
run "$CLI" "curl -s -o /dev/null -w 'GET / avec UA Nikto → HTTP %{http_code}\n' -A 'Nikto/2.5.0' http://$SRV/"
echo "-- 2d. dépôt Git exposé --"
run "$CLI" "curl -s -o /dev/null -w 'GET /.git/config → HTTP %{http_code}\n' http://$SRV/.git/config"
echo "-- 2e. 7 tentatives de connexion SSH en moins de 10 s --"
run "$CLI" "for i in \$(seq 1 7); do timeout 1 bash -c '</dev/tcp/$SRV/22' 2>/dev/null || true; done; echo '7 SYN vers 192.168.99.12:22 envoyés'"
sleep 8
N2=$(eve_lignes)

echo
echo "== 3. alertes produites par le trafic légitime =="
run "$SRV" "sudo sed -n '$((N0+1)),${N1}p' /var/log/suricata/eve.json | jq -c 'select(.event_type==\"alert\") | {signature: .alert.signature, sid: .alert.signature_id}' | wc -l" \
  | sed 's/^/  alertes : /'
echo "  (les requêtes HTTP légitimes ne déclenchent aucune règle)"

echo
echo "== 4. alertes produites par le trafic suspect =="
run "$SRV" "sudo sed -n '$((N1+1)),${N2}p' /var/log/suricata/eve.json | jq -r 'select(.event_type==\"alert\") | \"\\(.timestamp[11:19])  sid=\\(.alert.signature_id)  \\(.src_ip) → \\(.dest_ip):\\(.dest_port)  \\(.alert.signature)\"'"
echo
echo "-- comptage par règle --"
run "$SRV" "sudo sed -n '$((N1+1)),${N2}p' /var/log/suricata/eve.json | jq -r 'select(.event_type==\"alert\") | \"\\(.alert.signature_id) \\(.alert.signature)\"' | sort | uniq -c"

echo
echo "== 5. fast.log (extrait) =="
run "$SRV" "sudo tail -8 /var/log/suricata/fast.log"
