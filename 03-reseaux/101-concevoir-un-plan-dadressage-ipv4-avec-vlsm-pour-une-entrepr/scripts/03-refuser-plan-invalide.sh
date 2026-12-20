#!/bin/bash
# Soumet trois plans volontairement invalides au vérificateur : il doit les
# refuser (code retour 1) alors que le plan de référence passe (code 0).
set -u
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /tmp/vlsm || exit 1

echo "== Refus de plans VLSM invalides — $(hostname) =="
echo
echo "-- Plan de référence valide --"
python3 vlsm.py verifier --plan plan-adressage.json 2>&1 | tail -1
rc0=${PIPESTATUS[0]}
echo "code retour : $rc0 (attendu 0)"
echo
echo "-- Cas 1 : PAR/Utilisateurs passe à 1200 hôtes pour un /22 (capacité 1022) --"
python3 - <<'EOF'
import json
p = json.load(open('plan-adressage.json'))
p['sites'][0]['zones'][0]['besoin_hotes'] = 1200
json.dump(p, open('/tmp/vlsm/invalide-capacite.json', 'w'), ensure_ascii=False)
EOF
python3 vlsm.py verifier --plan /tmp/vlsm/invalide-capacite.json 2>&1
rc1=$?
echo "code retour : $rc1 (attendu 1)"
echo
echo "-- Cas 2 : la zone Voix de Lyon réutilise le /23 de Utilisateurs --"
python3 - <<'EOF'
import json
p = json.load(open('plan-adressage.json'))
p['sites'][1]['zones'][1]['reseau'] = '10.120.8.0/23'
json.dump(p, open('/tmp/vlsm/invalide-chevauchement.json', 'w'), ensure_ascii=False)
EOF
python3 vlsm.py verifier --plan /tmp/vlsm/invalide-chevauchement.json 2>&1
rc2=$?
echo "code retour : $rc2 (attendu 1)"
echo
echo "-- Cas 3 : lien WAN PAR-LYO en /29 au lieu de /30 --"
python3 - <<'EOF'
import json
p = json.load(open('plan-adressage.json'))
p['liens_wan'][0]['reseau'] = '10.120.16.0/29'
json.dump(p, open('/tmp/vlsm/invalide-wan.json', 'w'), ensure_ascii=False)
EOF
python3 vlsm.py verifier --plan /tmp/vlsm/invalide-wan.json 2>&1
rc3=$?
echo "code retour : $rc3 (attendu 1)"
echo
if [ "$rc0" -eq 0 ] && [ "$rc1" -eq 1 ] && [ "$rc2" -eq 1 ] && [ "$rc3" -eq 1 ]; then
  echo "OK : plan valide accepté, 3 plans invalides refusés (codes 0/1/1/1)"
else
  echo "KO : comportement inattendu ($rc0/$rc1/$rc2/$rc3)"
  exit 1
fi
