#!/bin/bash
# Interroge pfSense en SSH et imprime un rapport horodaté sur la sortie standard.
# Variables : PFSENSE_HOST (127.0.0.1), PFSENSE_SSH_PORT (2222),
#             PFSENSE_SSH_USER (admin), PFSENSE_SSH_KNOWN_HOSTS (optionnel).
# L'authentification par mot de passe peut passer par SSH_ASKPASS (voir README).
set -euo pipefail

HOTE="${PFSENSE_HOST:-127.0.0.1}"
PORT="${PFSENSE_SSH_PORT:-2222}"
UTILISATEUR="${PFSENSE_SSH_USER:-admin}"

SSH_OPTS=(
  -o ConnectTimeout=8
  -o StrictHostKeyChecking=no
  -o PreferredAuthentications=password
  -o PubkeyAuthentication=no
  -p "$PORT"
)
if [ -n "${PFSENSE_SSH_KNOWN_HOSTS:-}" ]; then
  SSH_OPTS+=(-o "UserKnownHostsFile=$PFSENSE_SSH_KNOWN_HOSTS")
fi

section() {
  printf '\n===== %s — %s =====\n' "$(date -Iseconds)" "$1"
}

run() {
  local titre="$1"; shift
  section "$titre"
  ssh "${SSH_OPTS[@]}" "$UTILISATEUR@$HOTE" "$@" < /dev/null
}

run "Système pfSense" 'cat /etc/version; cat /etc/version.buildtime 2>/dev/null; uname -a; hostname'
run "Interfaces WAN, LAN et DMZ" 'ifconfig vtnet0; ifconfig vtnet1; ifconfig vtnet2'
run "Table de routage IPv4" 'netstat -rn -f inet'
run "Règles de filtrage actives (pfctl -sr)" 'pfctl -sr'
run "Traduction d’adresses (pfctl -sn)" 'pfctl -sn'
run "État du moteur pf (pfctl -si)" 'pfctl -si | sed -n "1,12p"'
run "Passerelle WAN QEMU et Internet" 'ping -c 2 -t 4 10.0.2.2; ping -c 3 -t 5 1.1.1.1'
