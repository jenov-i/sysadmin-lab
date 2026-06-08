#!/bin/bash
# 02 — installation des paquets et préparation de slapd sans question.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

echo "slapd slapd/no_configuration boolean false" | debconf-set-selections
echo "slapd slapd/domain string lab.local" | debconf-set-selections
echo "slapd shared/organization string Lab" | debconf-set-selections
echo "slapd slapd/backend select MDB" | debconf-set-selections
echo "slapd slapd/password1 password admin-lab" | debconf-set-selections
echo "slapd slapd/password2 password admin-lab" | debconf-set-selections
echo "slapd slapd/root_password password admin-lab" | debconf-set-selections
echo "slapd slapd/root_password_again password admin-lab" | debconf-set-selections
echo "slapd slapd/purge_database boolean true" | debconf-set-selections
echo "slapd slapd/move_old_database boolean true" | debconf-set-selections

echo "=== Mise à jour des index ==="
apt-get update -qq

echo
echo "=== Installation ==="
apt-get install -y -qq \
    hostapd freeradius freeradius-ldap slapd ldap-utils \
    wpasupplicant nftables curl >/tmp/apt-dot1x.log 2>&1
echo "  paquets installés (détail : /tmp/apt-dot1x.log)"

echo
echo "=== Versions ==="
for p in hostapd freeradius slapd wpasupplicant nftables; do
    printf '  %-14s %s\n' "$p" "$(dpkg-query -W -f='${Version}' "$p" 2>/dev/null)"
done

echo
echo "=== Services après installation ==="
for u in slapd freeradius hostapd; do
    printf '  %-11s %s\n' "$u" "$(systemctl is-active "$u" 2>/dev/null)"
done
