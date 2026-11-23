#!/bin/bash
# 04 — correction : on remplace le code par la version qui exige un jeton de
# session et vérifie l'origine. Les soldes restent ceux de l'attaque, pour
# pouvoir vérifier que la même attaque ne passe plus.
set -euo pipefail

SRC=/root/projet
CJ=/tmp/cookies-fix.txt
DIFF=/tmp/correction.diff

echo "=== Soldes au moment de la correction ==="
python3 - <<'PY'
import json
e = json.load(open("/var/lib/banque/etat.json"))
print("  " + ", ".join(f"{n} {s:.2f} €" for n, s in e["soldes"].items()))
PY

echo
echo "=== Ce qui change dans le code ==="
diff -u "$SRC/configs/banque/application.py" \
        "$SRC/configs/banque/application-corrigee.py" > "$DIFF" || true
echo "  lignes ajoutées : $(grep -cE '^\+[^+]' "$DIFF") · retirées : $(grep -cE '^-[^-]' "$DIFF")"
echo "  contrôles introduits :"
grep -E '^\+' "$DIFF" | grep -v '^+++' \
  | grep -iE 'csrf|origine|hmac|samesite|403' \
  | sed -e 's/^+//' -e 's/^ */    /' | sed -n '1,14p'

echo
echo "=== Déploiement et redémarrage ==="
install -m 755 "$SRC/configs/banque/application-corrigee.py" /opt/banque/application.py
systemctl restart banque
sleep 1
systemctl --no-pager --lines=0 status banque | grep -E "Active:|Main PID"

echo
echo "=== Le formulaire porte maintenant un jeton ==="
rm -f "$CJ"
curl -sS -c "$CJ" -o /dev/null \
  'http://127.0.0.1:8080/connexion?utilisateur=alice&motdepasse=lab'
curl -sS -b "$CJ" http://127.0.0.1:8080/compte \
  | grep -oE 'name="csrf" value="[^"]{12}' | sed 's/^/  /' || true
echo "  (jeton propre à la session, créé à la volée pour les sessions existantes)"
