#!/bin/bash
# Appelé par FreeRADIUS après un Access-Accept : ouvre le port de la MAC.
set -euo pipefail

# hostapd transmet la MAC avec des tirets (32-B4-18-...), nftables attend
# la notation deux-points en minuscules (32:b4:18:...).
mac=$(printf '%s' "${1:-}" | tr 'A-F' 'a-f' | tr '-' ':')
if ! [[ $mac =~ ^([0-9a-f]{2}:){5}[0-9a-f]{2}$ ]]; then
    echo "MAC invalide : ${1:-}" >&2
    exit 1
fi

nft add element bridge filtre autorises "{ $mac }"
printf '%s  %s\n' "$(date -Is)" "$mac" >> /var/log/dot1x/ports-ouverts.log
logger -t dot1x "Access-Accept : port ouvert pour $mac"
