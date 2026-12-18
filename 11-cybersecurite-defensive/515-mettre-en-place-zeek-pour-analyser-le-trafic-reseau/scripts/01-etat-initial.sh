#!/bin/bash
# 01-etat-initial.sh — constat avant toute installation (exécuté sur les 3 VM).
set -u

echo "==== état initial Zeek $(date -Is) ===="
echo "hôte     : $(hostname)"
. /etc/os-release
echo "système  : $PRETTY_NAME"
echo "noyau    : $(uname -r)"
echo "adresses : $(ip -br a show ens33 2>/dev/null | awk '{print $1, $3}')"
echo "cpu/ram  : $(nproc) vCPU · $(free -m | awk 'NR==2{print $2}') Mo RAM"
echo "disque   : $(df -h / | awk 'NR==2{print $4" libres / "$2}')"

echo
echo "== paquets =="
for p in zeek zeekctl suricata apache2 nginx openssh-server dnsmasq; do
  v=$(dpkg-query -W -f='${Version}' "$p" 2>/dev/null)
  printf '  %-14s %s\n' "$p" "${v:-absent}"
done

echo
echo "== binaires et dépôts =="
for b in zeek zeekctl zeek-cut; do
  printf '  %-10s %s\n' "$b" "$(command -v "$b" || echo absent)"
done
ls /opt/zeek 2>/dev/null | head -5 || echo "  /opt/zeek absent"
grep -R 'security:/zeek' /etc/apt/sources.list /etc/apt/sources.list.d 2>/dev/null || echo "  dépôt Zeek non configuré"

echo
echo "== services en écoute =="
sudo ss -tlnp 2>/dev/null | grep -E ':(22|53|80|443|4784|8080) ' | awk '{print "  " $4, $6}' | sort -u | head -8
echo "  service zeek : $(systemctl is-active zeek 2>/dev/null || echo absent)"
echo "  service suricata : $(systemctl is-active suricata 2>/dev/null || echo absent)"
echo "  service apache2 : $(systemctl is-active apache2 2>/dev/null || echo absent)"
echo "  port UDP 53 : $(sudo ss -ulnp 2>/dev/null | grep -c ':53 ') processus"
