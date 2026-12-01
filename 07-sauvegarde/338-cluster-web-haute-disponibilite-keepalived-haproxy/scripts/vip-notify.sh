#!/bin/bash
# vip-notify.sh — journalise les changements d'état du cluster.
#
# Appelé par Keepalived (notify_master / notify_backup / notify_fault).
# Écrit une ligne horodatée dans /var/log/vip-events.log avec l'état, la
# présence de l'adresse virtuelle et l'état de HAProxy.

set -euo pipefail

ETAT="${1:-INCONNU}"
VIP="192.168.99.100"
JOURNAL="/var/log/vip-events.log"

if ip -brief addr show ens33 | grep -qw "$VIP"; then
    PORTE="oui"
else
    PORTE="non"
fi

if pgrep -x haproxy >/dev/null; then
    HAPROXY="actif"
else
    HAPROXY="arrete"
fi

printf '%s  %-9s  hote=%-12s vip_portee=%s  haproxy=%s\n' \
    "$(date -Iseconds)" "$ETAT" "$(hostname -s)" "$PORTE" "$HAPROXY" >> "$JOURNAL"

logger -t cluster-vip "etat=${ETAT} vip_portee=${PORTE} haproxy=${HAPROXY}"
