#!/bin/bash
# Affiche sur la console les interfaces vlsm-* et les routes 10.120.*
# réellement configurées sur la VM (le script s'adapte aux 4 sites).
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
echo
echo
ip_locale=$(hostname -I | awk '{print $1}')
case "$ip_locale" in
  192.168.99.11) site="PAR — Siège Paris" ;;
  192.168.99.12) site="LYO — Agence Lyon" ;;
  192.168.99.13) site="BOD — Agence Bordeaux" ;;
  192.168.99.14) site="LIL — Agence Lille" ;;
  *) site="site inconnu" ;;
esac
echo "== Site $site — $(hostname) ($ip_locale) =="
echo "-- Interfaces vlsm-* (adresses réellement posées) --"
ip -4 -br addr show | grep '^vlsm-'
echo
echo "-- Routes 10.120.0.0/16 (connectées et distantes) --"
ip -4 route show | grep '^10\.120\.'
