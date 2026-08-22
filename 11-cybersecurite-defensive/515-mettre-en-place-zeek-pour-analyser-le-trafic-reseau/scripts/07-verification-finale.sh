#!/bin/bash
# 07-verification-finale.sh — état consolidé du capteur Zeek sur lab-linux-02.
set -u

ZEEK=/opt/zeek
LOGS=$ZEEK/logs/current

echo "==== vérification finale Zeek $(date -Is) ===="
echo "hôte : $(hostname) · $(. /etc/os-release; echo "$PRETTY_NAME")"
echo "adresse : $(ip -br a show ens33 | awk '{print $1, $3}')"

echo
echo "== version et paquet =="
$ZEEK/bin/zeek --version
dpkg-query -W -f='${Package} ${Version}\n' zeek
echo "source : $(cat /etc/apt/sources.list.d/security:zeek.list)"

echo
echo "== service et processus =="
echo "unité zeek.service : $(systemctl is-active zeek) / $(systemctl is-enabled zeek)"
$ZEEK/bin/zeekctl status
ps -eo pid,etime,cmd | grep '[/]opt/zeek/bin/zeek ' | cut -c1-115

echo
echo "== configuration active =="
grep -E '^\[|^type=|^interface=' $ZEEK/etc/node.cfg
grep -v '^#' $ZEEK/etc/networks.cfg | grep -v '^$'
tail -3 $ZEEK/share/zeek/site/local.zeek
echo "script de détection : $(grep -c '^event ' $ZEEK/share/zeek/site/lab-detection.zeek) gestionnaires d'événements, $(grep -c '^\s*[A-Za-z_]*,$' $ZEEK/share/zeek/site/lab-detection.zeek) types de notice exportés"

echo
echo "== contrôle de syntaxe =="
for f in $ZEEK/share/zeek/site/lab-detection.zeek $ZEEK/share/zeek/site/local.zeek; do
  sortie=$($ZEEK/bin/zeek -b "$f" 2>&1) || true
  if printf '%s' "$sortie" | grep -q 'fatal error'; then
    echo "  ÉCHEC : $f"; printf '%s\n' "$sortie"
  else
    echo "  OK : $(basename "$f")"
  fi
done

echo
echo "== notices et journaux =="
echo "notices LAB : $($ZEEK/bin/zeek-cut note < "$LOGS/notice.log" | grep -c '^LAB::') (sur $($ZEEK/bin/zeek-cut note < "$LOGS/notice.log" | grep -vc '^note$') notices au total)"
$ZEEK/bin/zeek-cut note < "$LOGS/notice.log" | grep '^LAB::' | sort | uniq -c
echo "journaux : $(ls "$LOGS"/*.log | wc -l) fichiers"
ls -lh "$LOGS"/conn.log "$LOGS"/http.log "$LOGS"/dns.log "$LOGS"/ssh.log "$LOGS"/notice.log | awk '{printf "  %-6s %s\n", $5, $9}'
echo "dropped packets (stats.log) : $($ZEEK/bin/zeek-cut ts pkts_dropped < "$LOGS/stats.log" 2>/dev/null | tail -1 | awk '{print $2}')"
