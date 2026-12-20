#!/bin/bash
# Inventaire initial d'une VM avant tout déploiement VLSM.
# Montre l'état réel : interfaces, adresses, routes et absence de vlsm-*.
set -u

echo "== Inventaire VLSM — $(hostname) =="
echo "Date          : $(date -Is)"
echo "Noyau         : $(uname -r)"
echo "Adresses      : $(ip -4 -o addr show scope global | awk '{print $2" "$4}' | tr '\n' ' ')"
echo "ip_forward    : $(cat /proc/sys/net/ipv4/ip_forward)"
echo "rp_filter all : $(cat /proc/sys/net/ipv4/conf/all/rp_filter)"
echo
echo "-- Interfaces existantes (hors vlsm-*) --"
ip -br link | grep -v '^vlsm-' || true
echo
echo "-- Adresses IPv4 globales existantes --"
ip -4 -br addr | grep -v '^vlsm-' || true
echo
echo "-- Routes existantes vers 10.120.0.0/16 --"
if ip route show | grep -q '^10\.120\.'; then
  ip route show | grep '^10\.120\.'
else
  echo "(aucune)"
fi
echo
echo "-- Interfaces vlsm-* déjà présentes --"
n=$(ip -o link show | grep -c 'vlsm-' || true)
echo "$n"
