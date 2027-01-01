#!/bin/bash
# 07-journal-detection.sh — transforme le journal d'audit figé en journal de détection lisible.
# Usage : 07-journal-detection.sh [/var/log/audit/scenario-518.log] [complet|resume] [cle]
# À exécuter en root sur lab-linux-04.
set -uo pipefail
LOG="${1:-/var/log/audit/scenario-518.log}"
MODE="${2:-complet}"
CLE="${3:-}"

python3 - "$LOG" "$MODE" "$CLE" <<'PY'
import sys, re, hashlib, collections
from datetime import datetime, timezone

log_path, mode, cle = sys.argv[1], sys.argv[2], sys.argv[3]

KEYS = {
    'priv_suid_exec':  'Exécution SUID root (sudo, binaire dérobé, descendance)',
    'priv_cred_change':'Changement d’identité (setuid/setresuid/setreuid)',
    'priv_cap_change': 'Changement de capacités processus (capset)',
    'sudoers_mod':     'Modification des règles sudoers',
    'identity_mod':    'Création/modification de compte (passwd/shadow/group)',
    'cron_mod':        'Dépôt ou modification de tâche cron',
    'kernel_module':   'Tentative de chargement de module noyau',
    'audit_tamper':    'Altération des règles ou de la configuration d’audit',
    'xattr_mod':       'Attribut étendu / capacité fichier (setcap)',
    'perm_mod':        'Changement de permissions ou de propriétaire',
}
SYSCALLS = {
    59:'execve', 82:'rename', 87:'unlink', 90:'chmod', 91:'fchmod', 92:'chown',
    93:'fchown', 94:'lchown', 105:'setuid', 106:'setgid', 113:'setreuid',
    114:'setregid', 117:'setresuid', 119:'setresgid', 122:'setfsuid',
    123:'setfsgid', 126:'capset', 175:'init_module', 176:'delete_module',
    188:'setxattr', 189:'lsetxattr', 190:'fsetxattr', 197:'removexattr',
    198:'lremovexattr', 199:'fremovexattr', 257:'openat', 260:'fchownat',
    263:'unlinkat', 268:'fchmodat', 313:'finit_module', 316:'renameat2',
}

def unq(v):
    return v.strip('"') if v is not None else ''

def fmt_time(eid):
    try:
        epoch = float(eid.split(':')[0])
    except ValueError:
        return '??:??:??'
    return datetime.fromtimestamp(epoch, tz=timezone.utc).strftime('%H:%M:%S')

paths = collections.defaultdict(list)
keyed = []
total_syscall = 0

with open(log_path, 'r', errors='replace') as fh:
    for line in fh:
        m = re.match(r'type=(\w+) msg=audit\(([^)]+)\): (.*)', line.rstrip('\n'))
        if not m:
            continue
        typ, eid, rest = m.groups()
        d = dict(re.findall(r'(\w+)=("[^"]*"|\S+)', rest))
        if typ == 'PATH':
            name = unq(d.get('name'))
            if name:
                paths[eid].append(name)
        elif typ == 'SYSCALL':
            total_syscall += 1
            key = unq(d.get('key'))
            if key in KEYS:
                keyed.append({
                    'eid': eid, 'key': key,
                    'auid': unq(d.get('auid')), 'uid': unq(d.get('uid')),
                    'euid': unq(d.get('euid')), 'comm': unq(d.get('comm')),
                    'exe': unq(d.get('exe')), 'syscall': unq(d.get('syscall')),
                    'success': unq(d.get('success')), 'exit': unq(d.get('exit')),
                    'ts': fmt_time(eid),
                    'epoch': float(eid.split(':')[0]) if ':' in eid else 0.0,
                })

for ev in keyed:
    ev['paths'] = paths.get(ev['eid'], [])

attaque = [e for e in keyed if e['auid'] == '1001']
autres  = [e for e in keyed if e['auid'] != '1001']

with open(log_path, 'rb') as fh:
    sha = hashlib.sha256(fh.read()).hexdigest()

def nom_syscall(v):
    return SYSCALLS.get(int(v), v) if v.isdigit() else v

def ligne_detail(e, avec_cle=True):
    sc = nom_syscall(e['syscall'])
    p = [x for x in e['paths'] if x and x != '(null)']
    if p:
        chemin = p[0] if sc == 'execve' else p[-1]
        if len(chemin) > 38:
            chemin = '…' + chemin[-37:]
        suffixe = f" path={chemin}"
    else:
        suffixe = ''
    stat = 'ok' if e['success'] == 'yes' else 'échec'
    pref = f"{e['key']:<16} " if avec_cle else ''
    return (f"{e['ts']} {pref}{sc:<12} comm={e['comm']:<13} "
            f"uid={e['uid']}→euid={e['euid']} {stat:<5} exit={e['exit']}{suffixe}")

comptes = {k: sum(1 for e in attaque if e['key'] == k) for k in KEYS}

if cle:
    cibles = [e for e in attaque if e['key'] == cle]
    print(f"=== Journal de détection 11-518 · clé {cle} (auid=1001) ===")
    print(f"Journal : {log_path} · sha256 {sha[:24]}…")
    print(f"Événements {cle} attribués à stagiaire : {len(cibles)} · autres auid : "
          f"{sum(1 for e in autres if e['key'] == cle)}")
    print("-" * 92)
    for e in sorted(cibles, key=lambda x: (x['epoch'], x['eid'])):
        print(ligne_detail(e, avec_cle=False))
    sys.exit(0 if cibles else 1)

if mode == 'resume':
    print("=== 11-518 - Journal de detection (resume, auid=1001) ===")
    print(f"Journal : {log_path} | sha256 {sha[:16]}...")
    print(f"Evenements cles : {len(attaque)} attribues a stagiaire | {len(autres)} administration")
    print()
    print(f"{'Cle':<18} {'N':>3}  Principaux processus (auid=1001)")
    print("-" * 88)
    for key in KEYS:
        a = [e for e in attaque if e['key'] == key]
        comms = collections.Counter(e['comm'] for e in a).most_common(3)
        detail = ', '.join(f"{c} x{n}" for c, n in comms) if comms else '-'
        print(f"{key:<18} {len(a):>3}  {detail}")
    print()
    ok = sum(1 for k in KEYS if comptes[k] > 0)
    print(f"Verdict : {ok}/{len(KEYS)} scenarios detectes")
    for key in KEYS:
        etat = 'DETECTE' if comptes[key] else 'ABSENT'
        print(f"  [{etat:<7}] {key:<18} {comptes[key]:>3} evenement(s)")
    sys.exit(0 if ok == len(KEYS) else 1)

print("=== Journal de détection · projet 11-518 (auditd) ===")
print(f"Journal source : {log_path}")
print(f"SHA-256        : {sha}")
print(f"Taille         : {len(keyed)} événements audit clés (sur {total_syscall} enregistrements SYSCALL)")
print(f"Attribution    : {len(attaque)} événements auid=1001 (stagiaire) · {len(autres)} autres (auid 1000, administration)")
print()
print(f"{'Clé':<18} {'Total':>5} {'Auid 1001':>9} {'Auid 1000':>9}  Comportements observés (auid 1001)")
print("-" * 98)
for key, libelle in KEYS.items():
    a = [e for e in attaque if e['key'] == key]
    o = [e for e in autres if e['key'] == key]
    comms = collections.Counter(e['comm'] for e in a).most_common(3)
    detail = ', '.join(f"{c}×{n}" for c, n in comms) if comms else '—'
    print(f"{key:<18} {len(a)+len(o):>5} {len(a):>9} {len(o):>9}  {detail:<38} {libelle}")
print()
print("=== Verdict par scénario attendu (auid=1001) ===")
ok = 0
for key, libelle in KEYS.items():
    n = comptes[key]
    if n:
        ok += 1
        print(f"  [DÉTECTÉ] {key:<18} {n:>3} événement(s) · {libelle}")
    else:
        print(f"  [ABSENT ] {key:<18}   0 événement(s) · {libelle}")
print(f"  => {ok}/{len(KEYS)} scénarios détectés")
print()

if attaque:
    t0 = min(e['epoch'] for e in attaque)
    t1 = max(e['epoch'] for e in attaque)
    print("Plage temporelle de la chaîne simulée : " +
          datetime.fromtimestamp(t0, tz=timezone.utc).strftime('%Y-%m-%d %H:%M:%S UTC') +
          " → " + datetime.fromtimestamp(t1, tz=timezone.utc).strftime('%H:%M:%S UTC'))
    print()

print("=== Détail chronologique des événements auid=1001 ===")
for e in sorted(attaque, key=lambda x: (x['epoch'], x['eid'])):
    print("  " + ligne_detail(e, avec_cle=True))
print()
print("Lecture : chaque ligne est un événement SYSCALL réel produit par une règle de")
print("55-soc-privileges.rules ; 'échec' signale une tentative tracée même refusée.")
sys.exit(0 if ok == len(KEYS) else 1)
PY
