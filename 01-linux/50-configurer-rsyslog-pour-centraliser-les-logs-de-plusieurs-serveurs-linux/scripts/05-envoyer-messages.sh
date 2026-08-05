#!/bin/bash
# 05-envoyer-messages.sh — génère des journaux représentatifs sur un client.
set -u
H="$(hostname)"

echo "envoi depuis $H"
logger -p local0.notice -t sysadmin-lab "test-01 centralisation TLS depuis $H"
logger -p auth.warning  -t sshd         "test-02 alerte authentification depuis $H"
logger -p cron.info     -t cron         "test-03 tache planifiee depuis $H"
sleep 2

echo "--- derniers messages locaux ---"
journalctl -n 3 --no-pager -o short-iso | cut -c1-120

# Message UDP 514, au format syslog, pour simuler un équipement sans TLS.
if [ "$H" = "lab-linux-03" ]; then
  TS="$(date '+%b %d %H:%M:%S')"
  exec 3<>/dev/udp/192.168.99.12/514
  printf '<13>%s %s udp-test: message UDP 514 depuis %s\n' "$TS" "$H" "$H" >&3
  exec 3>&-
  echo "message UDP 514 envoyé depuis $H"
fi
