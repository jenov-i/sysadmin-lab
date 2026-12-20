#!/bin/bash
# Affiche sur la console le tableau complet du plan d'adressage VLSM :
# 19 zones LAN, 4 liens WAN /30 et 4 loopbacks /32.
# Prérequis : /tmp/vlsm/ préparé par scripts/00-preparer-vms.sh.
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
echo
echo
python3 /tmp/vlsm/vlsm.py afficher --plan /tmp/vlsm/plan-adressage.json --vue tableau
