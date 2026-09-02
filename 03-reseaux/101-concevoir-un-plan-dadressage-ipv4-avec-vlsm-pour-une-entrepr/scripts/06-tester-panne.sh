#!/bin/bash
# Test de panne ciblé sur PAR : la route résumée vers le bloc de Lyon
# (10.120.8.0/22 via 192.168.99.12) est retirée, le ping vers la passerelle
# de LYO/Utilisateurs doit échouer à 100 %, puis la route est remise en place.
set -u
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

eval "$(python3 - <<'PY'
import json
p = json.load(open('/tmp/vlsm/plan-adressage.json'))
par = next(s for s in p['sites'] if s['code'] == 'PAR')
lyo = next(s for s in p['sites'] if s['code'] == 'LYO')
src = next(z for z in par['zones'] if z['zone'] == 'Utilisateurs')['passerelle']
dst = next(z for z in lyo['zones'] if z['zone'] == 'Utilisateurs')['passerelle']
print(f"SRC={src}")
print(f"DST={dst}")
print(f"RESEAU={lyo['bloc']}")
print(f"GW={lyo['ip_gestion']}")
PY
)"
DEV=$(ip -4 route get "$GW" | sed -n 's/.* dev \([^ ]*\).*/\1/p' | head -1)

echo "== Test de panne de route — PAR → LYO ($RESEAU via $GW) =="
echo "Source $SRC (PAR/Utilisateurs) → cible $DST (LYO/Utilisateurs), interface $DEV"
echo
echo "-- 1. Route présente dans la table --"
ip -4 route get "$DST" from "$SRC" | sed 's/ uid .*//' | head -1
ping -n -c 2 -W 1 -q -I "$SRC" "$DST"
rc_avant=$?
echo
echo "-- 2. Panne : ip route del $RESEAU via $GW --"
ip route del "$RESEAU" via "$GW" dev "$DEV"
if ip route show | grep -Fq "$RESEAU "; then
  echo "KO : la route est toujours présente"
else
  echo "route absente de la table de routage"
fi
echo "chemin résiduel : $(ip -4 route get "$DST" from "$SRC" 2>&1 | sed 's/ uid .*//' | head -1)"
ping -n -c 2 -W 1 -q -I "$SRC" "$DST"
rc_panne=$?
if [ "$rc_panne" -eq 0 ]; then
  echo "KO : le ping passe encore pendant la panne"
else
  echo "→ échec attendu : route absente, 100 % de perte"
fi
echo
echo "-- 3. Retour : ip route add $RESEAU via $GW --"
ip route add "$RESEAU" via "$GW" dev "$DEV"
ip -4 route get "$DST" from "$SRC" | sed 's/ uid .*//' | head -1
ping -n -c 2 -W 1 -q -I "$SRC" "$DST"
rc_apres=$?
echo
if [ "$rc_avant" -eq 0 ] && [ "$rc_panne" -ne 0 ] && [ "$rc_apres" -eq 0 ]; then
  echo "OK : succès avant → 100 % de perte sans la route → succès après restauration"
else
  echo "KO : comportement inattendu (avant=$rc_avant panne=$rc_panne après=$rc_apres)"
  exit 1
fi
