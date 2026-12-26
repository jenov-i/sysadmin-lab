#!/bin/bash
# Capture 01 — outils Sigma et télémétrie installés sur lab-linux-04.
printf '\033[?25l'
echo
echo "=== 11-512 · Outils Sigma et collecte de journaux (lab-linux-04) ==="
echo "  hote : $(hostname) · $(uname -sr)"
echo "  OS   : $(lsb_release -ds 2>/dev/null)"
echo
echo "-- Chaine Sigma (Python 3.12 via uv) --"
/home/test/sigma-venv/bin/sigma version 2>&1 | head -1 | sed 's/^/  sigma-cli : /'
echo "  python    : $(/home/test/sigma-venv/bin/python --version 2>&1)"
/home/test/.local/bin/uv pip list --python /home/test/sigma-venv/bin/python 2>/dev/null \
  | grep -iE '^(sigma|pysigma)' | sort \
  | python3 -c 'import sys
for l in sys.stdin:
    p=l.split()
    if len(p)>=2: print("  %-30s %s" % (p[0], p[1]))'
echo
echo "-- Journaux et telemetrie reels --"
echo "  auditd   : $(dpkg-query -W -f='${Version}' auditd 2>/dev/null) · $(systemctl is-active auditd)"
for k in soc_sudoers soc_cron soc_sshkeys soc_audit soc_exec; do
  printf '  audit %-10s : %s regle(s)\n' "$k" "$(auditctl -l | grep -c "$k")"
done
echo "  sshd     : $(systemctl is-active ssh) · rsyslog : $(systemctl is-active rsyslog)"
echo
echo "-- Regles Sigma et preuves --"
echo "  regles YAML : $(find /opt/512-sigma/rules -maxdepth 1 -name '*.yml' | wc -l) dans /opt/512-sigma/rules"
ls -1 /opt/512-sigma/rules | head -3 | sed 's/^/    /'
echo "    ..."
echo "  preuves JSONL : $(ls /var/tmp/512/preuves/events/*.jsonl | wc -l) fichiers"
echo "  conversions   : $(ls /opt/512-sigma/conversions | tr '\n' ' ')"
