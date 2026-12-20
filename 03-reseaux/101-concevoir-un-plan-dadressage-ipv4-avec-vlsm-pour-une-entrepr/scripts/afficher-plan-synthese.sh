#!/bin/bash
# Affiche sur la console la synthèse du plan VLSM puis ses contrôles.
# Prérequis : /tmp/vlsm/ préparé par scripts/00-preparer-vms.sh.
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
echo
echo
python3 /tmp/vlsm/vlsm.py afficher --plan /tmp/vlsm/plan-adressage.json --vue synthese
echo
python3 /tmp/vlsm/vlsm.py afficher --plan /tmp/vlsm/plan-adressage.json --vue verification
