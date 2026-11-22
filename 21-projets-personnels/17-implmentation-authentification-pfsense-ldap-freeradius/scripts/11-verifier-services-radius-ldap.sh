#!/usr/bin/env bash
# 11-verifier-services-radius-ldap.sh — contrôle l'état des services et les ports.
# À exécuter sur ldap-srv puis sur radius-srv (ou depuis une machine d'admin).
set -euo pipefail

echo "=== Services systemd ==="
for SERVICE in slapd freeradius; do
  if systemctl list-unit-files "${SERVICE}.service" >/dev/null 2>&1; then
    printf '%-12s : %s\n' "${SERVICE}" "$(systemctl is-active "${SERVICE}.service" || true)"
  fi
done

echo "=== Ports en écoute (389 LDAP, 1812/1813 RADIUS) ==="
if command -v ss >/dev/null 2>&1; then
  ss -lunpt 2>/dev/null | grep -E ':(389|1812|1813)\b' || echo "Aucun port LDAP/RADIUS trouvé."
else
  echo "ss absent : installer iproute2."
fi

echo "=== Test LDAP local (base dn) ==="
LDAP_BASE_DN="${LDAP_BASE_DN:-dc=test,dc=local}"
if command -v ldapsearch >/dev/null 2>&1; then
  ldapsearch -x -LLL -H ldap://127.0.0.1 -s base -b "${LDAP_BASE_DN}" dn objectClass 2>/dev/null \
    || echo "ldapsearch a échoué (slapd arrêté ou base absente)."
else
  echo "ldapsearch absent : installer ldap-utils."
fi
