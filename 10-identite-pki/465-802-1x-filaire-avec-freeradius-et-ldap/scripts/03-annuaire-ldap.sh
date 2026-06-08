#!/bin/bash
# 03 — annuaire LDAP : une OU, le compte alice, et un bind de contrôle.
set -euo pipefail
ADMIN="cn=admin,dc=lab,dc=local"
MDP_ADMIN="admin-lab"

echo "=== Base de l'annuaire ==="
ldapsearch -LLL -x -H ldap://127.0.0.1 -D "$ADMIN" -w "$MDP_ADMIN" \
    -b "dc=lab,dc=local" -s base namingContexts 2>/dev/null \
    | grep -E '^dn:|^namingContexts:' | sed 's/^/  /'

echo
echo "=== Création de ou=people et du compte alice ==="
if ldapsearch -LLL -x -H ldap://127.0.0.1 -D "$ADMIN" -w "$MDP_ADMIN" \
        -b "uid=alice,ou=people,dc=lab,dc=local" dn 2>/dev/null | grep -q '^dn:'; then
    echo "  le compte existe déjà"
else
    ldapadd -x -H ldap://127.0.0.1 -D "$ADMIN" -w "$MDP_ADMIN" \
        -f /root/projet/configs/ldap-base.ldif | sed 's/^/  /'
    ldappasswd -x -H ldap://127.0.0.1 -D "$ADMIN" -w "$MDP_ADMIN" \
        -s lab2026 "uid=alice,ou=people,dc=lab,dc=local"
    echo "  mot de passe d'alice défini"
fi

echo
echo "=== Le compte tel que le voit l'annuaire ==="
ldapsearch -LLL -x -H ldap://127.0.0.1 -D "$ADMIN" -w "$MDP_ADMIN" \
    -b "uid=alice,ou=people,dc=lab,dc=local" '(objectClass=inetOrgPerson)' \
    uid cn uidNumber 2>/dev/null | grep -E '^uid:|^cn:|^uidNumber:' | sed 's/^/  /'

echo
echo "=== Bind avec le mot de passe d'alice ==="
ldapwhoami -x -H ldap://127.0.0.1 \
    -D "uid=alice,ou=people,dc=lab,dc=local" -w lab2026 2>&1 | sed 's/^/  /'

echo
echo "=== Bind avec un mauvais mot de passe ==="
if ldapwhoami -x -H ldap://127.0.0.1 \
        -D "uid=alice,ou=people,dc=lab,dc=local" -w faux 2>&1 | sed 's/^/  /'; then
    echo "  inattendu : le bind a réussi"
else
    echo "  refusé, comme prévu"
fi
