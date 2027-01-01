#!/bin/bash
# Capture 02 — configuration sshd appliquée et valeurs effectives.
set -uo pipefail

echo
echo "02 - Configuration sshd appliquee (drop-in + Match)"
if sshd -t; then echo "sshd -t : OK"; else echo "sshd -t : ECHEC"; fi
echo
echo "-- valeurs effectives (sshd -T) --"
sshd -T 2>/dev/null | grep -E '^(port|loglevel|syslogfacility|banner|permitrootlogin|passwordauthentication|kbdinteractiveauthentication|pubkeyauthentication|allowusers|maxauthtries|logingracetime|clientaliveinterval|clientalivecountmax|x11forwarding|allowtcpforwarding) ' | sed 's/^/  /'
echo
echo "-- Match Address 10.0.2.2 : root par cle --"
sshd -T -C user=root,addr=10.0.2.2,host=admin.lab 2>/dev/null | grep -E '^(permitrootlogin|passwordauthentication) ' | sed 's/^/  /'
echo "-- root depuis 127.0.0.1 --"
sshd -T -C user=root,addr=127.0.0.1,host=localhost 2>/dev/null | grep -E '^(permitrootlogin) ' | sed 's/^/  /'
