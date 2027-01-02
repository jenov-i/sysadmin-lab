#!/bin/bash
# 02 — Installe Pacemaker, Corosync, pcs, les agents de ressources et nginx.
set -euo pipefail

echo "=== Installation des paquets cluster ==="
echo "date : $(date --iso-8601=seconds) — hôte : $(hostname) ($(hostname -I | xargs))"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq pacemaker corosync pcs resource-agents nginx
echo
echo "-- versions installées --"
for p in pacemaker corosync pcs resource-agents nginx; do
  printf '%-16s %s\n' "$p" "$(dpkg-query -W -f='${Version}' "$p")"
done
echo
echo "-- agents de ressources clés --"
for a in IPaddr2 systemd nginx; do
  found="$(find /usr/lib/ocf/resource.d /usr/lib/resource-agents -name "$a" -o -name "$a.in" 2>/dev/null | head -3 || true)"
  printf '  %-8s %s\n' "$a" "${found:-absent}"
done
echo
echo "-- état des services --"
for s in corosync pacemaker pcsd nginx; do
  printf '%-10s enabled=%-10s active=%s\n' "$s" \
    "$(systemctl is-enabled "$s" 2>&1)" "$(systemctl is-active "$s" 2>&1)"
done
echo
echo "-- nginx est arrêté et désactivé : il sera piloté par le cluster --"
systemctl disable --now nginx >/dev/null 2>&1 || true
printf 'nginx      enabled=%-10s active=%s\n' \
  "$(systemctl is-enabled nginx 2>&1)" "$(systemctl is-active nginx 2>&1)"
echo
echo "-- comptes créés par les paquets --"
getent passwd hacluster || true
getent group haclient || true
echo
echo "terminé : $(date --iso-8601=seconds)"
