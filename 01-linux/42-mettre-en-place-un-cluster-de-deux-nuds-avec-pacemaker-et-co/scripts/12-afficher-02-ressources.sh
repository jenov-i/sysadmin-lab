#!/bin/bash
# Capture 02 — ressources du groupe WebCluster et service derrière la VIP.
echo "01-42 - Ressources WebCluster et service derriere la VIP"
echo "date : $(date '+%Y-%m-%d %H:%M:%S') - hote : $(hostname)"
echo "-- groupe ordonne WebCluster --"
pcs status resources | sed 's/^/  /'
echo "-- attributs des ressources --"
pcs config show | grep -A7 -E 'Resource: VIP' | grep -E 'Resource:|Attributes:|Operations:' | head -3 | sed 's/^/  /'
pcs config show | grep -A11 -E 'Resource: Web' | grep -E 'Resource:|Attributes:|Operations:' | head -3 | sed 's/^/  /'
echo "-- interface portant la VIP 192.168.99.100 --"
ip -br -4 addr show | sed 's/^/  /'
echo "-- processus nginx --"
pgrep -a nginx | sed 's/^/  /'
echo "-- reponse HTTP de la VIP --"
echo "  GET /       : $(curl -sS --max-time 5 http://192.168.99.100/)"
echo "  GET /health : $(curl -sS --max-time 5 http://192.168.99.100/health)"
echo "  3 essais    : $(for i in 1 2 3; do curl -sS -o /dev/null -w '%{http_code} ' --max-time 5 http://192.168.99.100/; done)"
echo "-- ecoute sur :80 --"
ss -tlnp 2>/dev/null | grep -E ':80\b' | awk '{print "  "$1" "$4" "$6}' | head -2
