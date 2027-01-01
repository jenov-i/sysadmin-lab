#!/bin/bash
# 02 — Déploie la configuration sshd, la bannière et le journal rsyslog dédié.
set -uo pipefail
PROJET=/root/projet
CONF=$PROJET/configs

echo "=== Fichiers déployés ==="
install -m 644 "$CONF/issue.net" /etc/issue.net
install -m 644 "$CONF/10-lab-ssh.conf" /etc/ssh/sshd_config.d/10-lab-ssh.conf
install -d -m 750 -o root -g adm /var/log/ssh
install -m 644 "$CONF/rsyslog-10-ssh.conf" /etc/rsyslog.d/10-ssh.conf

if ! grep -q 'MATCH-LAB-ADMIN-01-08' /etc/ssh/sshd_config; then
  cp -a /etc/ssh/sshd_config /root/sshd_config.avant-01-08
  cat >> /etc/ssh/sshd_config <<'EOF'

# MATCH-LAB-ADMIN-01-08 — root par clé uniquement depuis la passerelle d'administration
Match Address 10.0.2.2
    PermitRootLogin prohibit-password
EOF
fi

echo
echo "-- /etc/issue.net --"
cat /etc/issue.net
echo
echo "-- directives actives du drop-in --"
grep -vE '^\s*(#|$)' /etc/ssh/sshd_config.d/10-lab-ssh.conf | sed 's/^/  /'
echo
echo "-- fin de /etc/ssh/sshd_config (bloc Match) --"
tail -n 6 /etc/ssh/sshd_config | sed 's/^/  /'
echo
echo "=== Validation ==="
if sshd -t; then
  echo "sshd -t  : OK"
else
  echo "sshd -t  : ÉCHEC — configuration non rechargée"
  exit 1
fi
if rsyslogd -N1 >/tmp/rsyslog-check.txt 2>&1; then
  echo "rsyslogd -N1 : OK"
else
  echo "rsyslogd -N1 : ÉCHEC"
  cat /tmp/rsyslog-check.txt
  exit 1
fi
echo
echo "=== Rechargement des services ==="
systemctl restart rsyslog
systemctl restart ssh
sleep 1
echo "ssh     : enabled=$(systemctl is-enabled ssh) active=$(systemctl is-active ssh)"
echo "rsyslog : enabled=$(systemctl is-enabled rsyslog) active=$(systemctl is-active rsyslog)"
ss -tlnp 2>/dev/null | grep -E ':22[[:space:]]' || true
echo
echo "=== Réglages effectifs (sshd -T) ==="
sshd -T 2>/dev/null | grep -E '^(port|loglevel|syslogfacility|banner|printmotd|pubkeyauthentication|passwordauthentication|kbdinteractiveauthentication|permitemptypasswords|permitrootlogin|allowusers|maxauthtries|logingracetime|clientaliveinterval|clientalivecountmax|x11forwarding|allowtcpforwarding|allowagentforwarding) ' | sed 's/^/  /'
echo
echo "=== Contexte ops depuis 127.0.0.1 ==="
sshd -T -C user=ops,addr=127.0.0.1,host=localhost 2>&1 | grep -E '^(permitrootlogin|passwordauthentication|pubkeyauthentication|banner|loglevel|maxauthtries) ' | sed 's/^/  /'
echo
echo "=== Contexte root depuis 127.0.0.1 ==="
sshd -T -C user=root,addr=127.0.0.1,host=localhost 2>&1 | grep -E '^(permitrootlogin|passwordauthentication|pubkeyauthentication|banner|loglevel) ' | sed 's/^/  /'
echo
echo "=== Contexte root depuis 10.0.2.2 (passerelle d'administration) ==="
sshd -T -C user=root,addr=10.0.2.2,host=admin.lab 2>&1 | grep -E '^(permitrootlogin|passwordauthentication|pubkeyauthentication|banner|loglevel) ' | sed 's/^/  /'
echo
echo "terminé : $(date --iso-8601=seconds)"
