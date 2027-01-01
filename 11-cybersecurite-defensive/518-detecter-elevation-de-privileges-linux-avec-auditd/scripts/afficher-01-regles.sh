#!/bin/bash
# Capture 01 — règles auditd chargées (vue console).
set -uo pipefail
printf '\033[?25l'
echo
echo
echo '=== 11-518 · Regles auditd chargees (lab-linux-04, 2027-01-01) ==='
python3 - <<'PY'
import subprocess, re
lines = [l for l in subprocess.check_output(['auditctl', '-l'], text=True).splitlines() if l.strip()]
print(f"Regles actives : {len(lines)}  |  cles surveillees : 11")
st = subprocess.check_output(['auditctl', '-s'], text=True)
vals = dict(re.findall(r'^(\w+)\s+(\S+)', st, re.M))
print(f"auditd : enabled={vals.get('enabled')} pid={vals.get('pid')} backlog_limit={vals.get('backlog_limit')} lost={vals.get('lost')}")
print()
print("-- Cles et regles (auditctl -l) --")
for l in lines:
    m = re.search(r'(?:key=|-k )(\S+)', l)
    key = m.group(1) if m else '?'
    if l.startswith('-w '):
        w = re.match(r'-w (\S+) -p (\S+)', l)
        print(f"  {key:<17} watch {w.group(1):<28} perms={w.group(2)}")
    else:
        sc = re.search(r'-S (\S+)', l)
        s = sc.group(1) if sc else '?'
        if len(s) > 32:
            s = s[:29] + '...'
        flags = []
        if 'uid!=euid' in l:
            flags.append('uid!=euid')
        if 'euid=0' in l:
            flags.append('euid=0')
        if 'success=1' in l:
            flags.append('success=1')
        print(f"  {key:<17} syscall {s:<32} {' '.join(flags)}")
PY
