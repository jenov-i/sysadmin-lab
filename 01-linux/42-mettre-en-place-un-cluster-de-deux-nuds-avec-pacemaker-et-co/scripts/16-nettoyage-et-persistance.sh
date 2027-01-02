#!/bin/bash
# 16 — Nettoyage des fichiers temporaires (dont le mot de passe hacluster)
# et vérifications finales de persistance du cluster.
set -uo pipefail

echo "=== Nettoyage et verification finale ==="
echo "date : $(date --iso-8601=seconds) — hôte : $(hostname)"
echo
echo "-- suppression des fichiers temporaires --"
rm -f /root/.42-hacluster-pass /tmp/hacluster-pass.txt /tmp/vmshot-*.sh /tmp/vmshot-*.log /tmp/vmshot-*.pid /tmp/a11.sh
if [ -e /root/.42-hacluster-pass ]; then
  echo "  /root/.42-hacluster-pass : TOUJOURS PRESENT"
else
  echo "  /root/.42-hacluster-pass : supprime"
fi
echo "  fichiers /tmp/vmshot* : $(ls /tmp/vmshot* 2>/dev/null | wc -l)"
echo
echo "-- services au demarrage --"
for s in corosync pacemaker pcsd; do
  printf '  %-10s enabled=%s active=%s\n' "$s" "$(systemctl is-enabled "$s" 2>&1)" "$(systemctl is-active "$s" 2>&1)"
done
echo
echo "-- validation de la configuration --"
crm_verify -L 2>&1 | sed 's/^/  /' || true
echo "  corosync-cfgtool -s :"
corosync-cfgtool -s 2>&1 | sed 's/^/    /'
echo
echo "-- permissions des clés de cluster --"
stat -c '  %a %U:%G %n' /etc/corosync/authkey /etc/corosync/corosync.conf 2>&1
echo
echo "-- état final du cluster --"
pcs status 2>&1
echo
echo "-- service web via la VIP --"
echo "  curl / : $(curl -sS --max-time 5 http://192.168.99.100/ 2>&1 || echo échec)"
echo "  curl /health : $(curl -sS --max-time 5 http://192.168.99.100/health 2>&1 || echo échec)"
echo
echo "terminé : $(date --iso-8601=seconds)"
