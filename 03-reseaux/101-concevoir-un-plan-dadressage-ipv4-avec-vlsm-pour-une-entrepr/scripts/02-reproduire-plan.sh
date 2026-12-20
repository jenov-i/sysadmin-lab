#!/bin/bash
# Rejoue sur la VM la génération complète du plan VLSM à partir du besoin
# et compare l'empreinte SHA-256 du plan régénéré avec celle du plan publié.
set -u
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /tmp/vlsm || exit 1

echo "== Reproduction du plan VLSM — $(hostname) ($(hostname -I | awk '{print $1}')) =="
echo
echo "-- 1. Autotests de l'outil (calcul, alignement, refus) --"
python3 vlsm.py autotest
echo
echo "-- 2. Génération à partir de besoins-vlsm.json --"
rm -rf /tmp/vlsm/reproduit
python3 vlsm.py generer --entree besoins-vlsm.json --sortie-dir /tmp/vlsm/reproduit
echo
echo "-- 3. Contrôle du plan régénéré --"
python3 vlsm.py verifier --plan /tmp/vlsm/reproduit/plan-adressage.json | tail -1
echo
echo "-- 4. Comparaison avec le plan de référence --"
ref=$(sha256sum plan-adressage.json | awk '{print $1}')
new=$(sha256sum /tmp/vlsm/reproduit/plan-adressage.json | awk '{print $1}')
echo "référence : $ref"
echo "régénéré  : $new"
if [ "$ref" = "$new" ]; then
  echo "OK : plan identique, empreinte SHA-256 concordante"
else
  echo "KO : le plan régénéré diffère du plan de référence"
  exit 1
fi
