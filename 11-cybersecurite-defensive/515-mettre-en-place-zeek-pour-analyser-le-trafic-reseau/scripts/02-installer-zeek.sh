#!/bin/bash
# 02-installer-zeek.sh — Zeek depuis le dépôt officiel openSUSE OBS (Ubuntu 22.04).
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive
REPO="https://download.opensuse.org/repositories/security:/zeek/xUbuntu_22.04"

echo "== Dépôt officiel Zeek =="
apt-get update -qq
apt-get install -y -qq curl gnupg ca-certificates

echo "deb $REPO/ /" > /etc/apt/sources.list.d/security:zeek.list
curl -fsSL "$REPO/Release.key" | gpg --dearmor --yes -o /etc/apt/trusted.gpg.d/security_zeek.gpg
chmod 0644 /etc/apt/trusted.gpg.d/security_zeek.gpg
apt-get update -qq
echo "  version proposée : $(apt-cache policy zeek | awk '/Candidate:/{print $2}')"

echo
echo "== Installation (le verrou dpkg peut être tenu par unattended-upgrades) =="
for essai in $(seq 1 15); do
  if apt-get install -y -qq zeek; then
    break
  fi
  if [ "$essai" = 15 ]; then
    echo "échec après 15 essais : verrou dpkg toujours tenu"
    exit 1
  fi
  echo "verrou dpkg, nouvel essai dans 20 s ($essai/15)"
  sleep 20
done

echo
echo "== Version et emplacement =="
/opt/zeek/bin/zeek --version
dpkg-query -W -f='${Package} ${Version}\n' zeek
ls -ld /opt/zeek /opt/zeek/bin /opt/zeek/etc /opt/zeek/logs 2>/dev/null

echo
echo "== Service livré par le paquet =="
systemctl list-unit-files | grep -i zeek || true
systemctl is-active zeek 2>/dev/null || true
systemctl status zeek --no-pager --lines=6 2>/dev/null | sed -n '1,10p' || true

echo
echo "== Configuration par défaut =="
sed -n '1,40p' /opt/zeek/etc/node.cfg 2>/dev/null || echo "node.cfg absent"
echo "--- networks.cfg ---"
grep -v '^#' /opt/zeek/etc/networks.cfg 2>/dev/null | grep -v '^$' | head -5 || true
echo "--- site/local.zeek ---"
tail -5 /opt/zeek/share/zeek/site/local.zeek 2>/dev/null || true
