#!/bin/bash
# 04 — reconnaissance HTTP : versions, en-têtes, chemins exposés.
set -uo pipefail
BASE=http://127.0.0.1:3000

echo "=== Empreinte du service ==="
nmap -sV --version-light -Pn -p 3000 127.0.0.1 2>/dev/null \
    | sed -n '/^PORT/,/^Nmap done/p' | sed 's/^/  /'

echo
echo "=== En-têtes de la page d’accueil ==="
curl -sI "$BASE/" | tr -d '\r' | sed -n '1,8p' | sed 's/^/  /'

echo
echo "=== En-têtes de sécurité ==="
for h in content-security-policy strict-transport-security \
         x-content-type-options x-frame-options referrer-policy; do
    if curl -sI "$BASE/" | tr -d '\r' | grep -qi "^$h:"; then
        printf '  %-28s présent\n' "$h"
    else
        printf '  %-28s absent\n' "$h"
    fi
done

echo
echo "=== robots.txt ==="
curl -s "$BASE/robots.txt" | sed 's/^/  /'

echo
echo "=== Répertoire /ftp/ ==="
curl -s "$BASE/ftp/" | grep -oE 'href="[^"]+"' | sed 's/^/  /' | head -12

echo
echo "=== Version applicative annoncée ==="
curl -s -w '  HTTP %{http_code}\n' "$BASE/rest/admin/application-version" \
    | sed 's/^/  /'
