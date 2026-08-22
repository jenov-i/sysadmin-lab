#!/bin/bash
# 06-verifier-journaux.sh — lecture des journaux Zeek sur lab-linux-02.
set -u

ZEEK=/opt/zeek
LOGS=$ZEEK/logs/current
CUT="$ZEEK/bin/zeek-cut"

echo "==== vérification des journaux Zeek $(date -Is) ===="

echo
echo "== notices (lab-detection.zeek) =="
$CUT -d ts note msg sub < "$LOGS/notice.log" 2>/dev/null | grep '^.*LAB::' || echo "aucune notice LAB"
echo
echo "-- notices LAB par type --"
$CUT note < "$LOGS/notice.log" 2>/dev/null | grep '^LAB::' | sort | uniq -c
echo "-- total LAB : $($CUT note < "$LOGS/notice.log" 2>/dev/null | grep -c '^LAB::') (hors notices système CaptureLoss) --"

echo
echo "== requêtes HTTP depuis 192.168.99.11 =="
$CUT -d ts id.orig_h method host uri user_agent < "$LOGS/http.log" \
  | grep '^2026.*192\.168\.99\.11' | cut -c1-150

echo
echo "== requêtes DNS depuis 192.168.99.11 =="
$CUT -d ts id.orig_h query qtype_name rcode_name < "$LOGS/dns.log" \
  | grep '192\.168\.99\.11' | grep 'lab\.test' | head -10

echo
echo "== sessions SSH vers 192.168.99.12:22 =="
echo "-- ssh.log (champs d'authentification) --"
$CUT id.orig_h id.resp_h auth_success auth_attempts < "$LOGS/ssh.log" \
  | grep '^192\.168\.99\.11' | sort | uniq -c
echo "-- conn.log (6 connexions attendues depuis .11) --"
$CUT id.orig_h id.resp_h id.resp_p proto conn_state history < "$LOGS/conn.log" \
  | grep '^192\.168\.99\.11' | grep $'\t22\t' | sort | uniq -c

echo
echo "== connexions de .11 vers .12 par port (conn.log) =="
$CUT id.orig_h id.resp_h id.resp_p < "$LOGS/conn.log" \
  | grep '^192\.168\.99\.11' | awk -F'\t' '{print $3}' | sort -n | uniq -c \
  | awk '{printf "  port %-4s %s connexion(s)\n", $2, $1}'

echo
echo "== journaux produits =="
ls -lh "$LOGS"/*.log | awk '{printf "  %-6s %s\n", $5, $9}'
