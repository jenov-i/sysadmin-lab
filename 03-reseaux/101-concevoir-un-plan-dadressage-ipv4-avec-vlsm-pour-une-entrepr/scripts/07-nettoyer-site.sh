#!/bin/bash
# Retire toute la configuration de validation VLSM de la VM : interfaces
# dummy vlsm-*, routes 10.120.* restantes et copie de travail /tmp/vlsm.
# Les interfaces et routes préexistantes (wg0, veth-site, etc.) ne sont pas touchées.
set -u
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

echo "== Nettoyage VLSM — $(hostname) =="
n=0
for iface in $(ip -o link show | awk -F': ' '{print $2}' | cut -d@ -f1 | grep '^vlsm-' || true); do
  ip link del "$iface"
  echo "interface supprimée : $iface"
  n=$((n + 1))
done
r=0
for p in $(ip -4 route show | awk '$1 ~ /^10\.120\./ {print $1}'); do
  if ip route del "$p" 2>/dev/null; then
    echo "route supprimée : $p"
    r=$((r + 1))
  fi
done
echo "Bilan : $n interface(s) et $r route(s) supprimées"
reste_i=$(ip -o link show | grep -c 'vlsm-' || true)
reste_r=$(ip -4 route show | grep -c '^10\.120\.' || true)
echo "Contrôle : $reste_i interface(s) vlsm-* restante(s), $reste_r route(s) 10.120.* restante(s)"
rm -rf /tmp/vlsm
if [ -e /tmp/vlsm ]; then
  echo "KO : /tmp/vlsm existe encore"
  exit 1
fi
echo "/tmp/vlsm supprimé"
if [ "$reste_i" -eq 0 ] && [ "$reste_r" -eq 0 ]; then
  echo "OK : configuration de validation retirée, état d'origine retrouvé"
else
  echo "KO : il reste des éléments vlsm"
  exit 1
fi
