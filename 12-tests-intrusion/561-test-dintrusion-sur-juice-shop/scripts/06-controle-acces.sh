#!/bin/bash
# 06 — contrôle d’accès horizontal : un utilisateur lit et modifie le panier d’un autre.
set -uo pipefail
B=http://127.0.0.1:3000
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

creer() { # $1 = lettre, $2 = email
    jq -n --arg e "$2" --arg p 'Audit2026!' \
        '{email:$e,password:$p,passwordRepeat:$p,securityQuestion:{id:1},securityAnswer:"x"}' \
        > "$TMP/u$1.json"
    curl -s -o /dev/null -w "  création $2 : HTTP %{http_code}\n" \
        -H 'Content-Type: application/json' --data @"$TMP/u$1.json" "$B/api/Users"
}

echo "=== Comptes de test ==="
SUF=$(date +%s)
creer c "audit.c.$SUF@lab.local"
creer d "audit.d.$SUF@lab.local"

for u in c d; do
    jq -n --arg e "audit.$u.$SUF@lab.local" --arg p 'Audit2026!' '{email:$e,password:$p}' > "$TMP/l$u.json"
    curl -s -H 'Content-Type: application/json' --data @"$TMP/l$u.json" \
        "$B/rest/user/login" > "$TMP/r$u.json"
done

TC=$(jq -r '.authentication.token' "$TMP/rc.json")
TD=$(jq -r '.authentication.token' "$TMP/rd.json")
BC=$(jq -r '.authentication.bid' "$TMP/rc.json")
BD=$(jq -r '.authentication.bid' "$TMP/rd.json")

echo
echo "=== Identités ==="
printf '  auditeur c : panier %s\n' "$BC"
printf '  auditeur d : panier %s\n' "$BD"

echo
echo "=== D remplit son panier ==="
curl -s -o /dev/null -w '  ajout article : HTTP %{http_code}\n' \
    -H "Authorization: Bearer $TD" -H 'Content-Type: application/json' \
    -d "{\"ProductId\":4,\"BasketId\":$BD,\"quantity\":2}" "$B/api/BasketItems"

echo
echo "=== C lit le panier de D (jeton de C, identifiant de D) ==="
curl -s -H "Authorization: Bearer $TC" "$B/rest/basket/$BD" > "$TMP/panier.json"
jq -r '"  HTTP 200 · panier \(.data.id) · propriétaire UserId \(.data.UserId)", (.data.Products[] | "  article : \(.name) × \(.BasketItem.quantity)")' \
    "$TMP/panier.json"

echo
echo "=== C modifie l’article de D ==="
ITEM=$(jq -r '.data.Products[0].BasketItem.id' "$TMP/panier.json")
code=$(curl -s -o "$TMP/maj.json" -w '%{http_code}' -X PUT \
    -H "Authorization: Bearer $TC" -H 'Content-Type: application/json' \
    -d '{"quantity":3}' "$B/api/BasketItems/$ITEM")
printf '  PUT /api/BasketItems/%s · HTTP %s · quantité demandée 3\n' "$ITEM" "$code"
jq -r '"  réponse : quantité \(.data.quantity) · panier \(.data.BasketId)"' "$TMP/maj.json"
printf '  relecture par C : %s article(s) à %s\n' \
    "$(curl -s -H "Authorization: Bearer $TC" "$B/rest/basket/$BD" | jq '.data.Products | length')" \
    "$(curl -s -H "Authorization: Bearer $TC" "$B/rest/basket/$BD" | jq -r '.data.Products[0].BasketItem.quantity')"

echo
echo "Conclusion : aucune vérification de propriété sur /rest/basket/:id ni /api/BasketItems/:id."
