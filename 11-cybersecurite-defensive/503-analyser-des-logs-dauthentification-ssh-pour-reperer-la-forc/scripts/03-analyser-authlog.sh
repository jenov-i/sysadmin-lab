#!/bin/bash
# 03-analyser-authlog.sh — analyse /var/log/auth.log et repère les forces brutes SSH.
# Usage : 03-analyser-authlog.sh [journal] [--resume] [--json fichier]
#                               [--seuil 10] [--fenetre 60] [--top 10]
# À exécuter sur lab-linux-04 (ou sur toute copie du journal).
set -uo pipefail

python3 - "$@" <<'PY'
import sys, re, json, hashlib
from datetime import datetime, timezone

MOIS = {'Jan':1,'Feb':2,'Mar':3,'Apr':4,'May':5,'Jun':6,
        'Jul':7,'Aug':8,'Sep':9,'Oct':10,'Nov':11,'Dec':12}

def parse_args(argv):
    opts = {'journal': None, 'resume': False, 'json': None,
            'seuil': 10, 'fenetre': 60, 'top': 10}
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == '--resume':
            opts['resume'] = True
        elif a in ('--json', '--seuil', '--fenetre', '--top'):
            if i + 1 >= len(argv):
                print(f"option {a} : valeur manquante", file=sys.stderr)
                sys.exit(2)
            val = argv[i + 1]
            i += 1
            if a == '--json':
                opts['json'] = val
            else:
                opts[a[2:]] = int(val)
        elif a.startswith('-'):
            print(f"option inconnue : {a}", file=sys.stderr)
            sys.exit(2)
        else:
            opts['journal'] = a
        i += 1
    if opts['journal'] is None:
        opts['journal'] = '/var/log/auth.log'
    return opts

O = parse_args(sys.argv[1:])
JOURNAL = O['journal']

try:
    with open(JOURNAL, 'rb') as fh:
        brut = fh.read()
except OSError as exc:
    print(f"ERREUR : journal illisible ({JOURNAL}) : {exc}", file=sys.stderr)
    sys.exit(2)

sha256 = hashlib.sha256(brut).hexdigest()
texte = brut.decode('utf-8', errors='replace')
lignes = texte.splitlines()

RE_LIGNE = re.compile(
    r'^(?P<mois>[A-Z][a-z]{2})\s+(?P<jour>\d{1,2}) '
    r'(?P<heure>\d{2}):(?P<min>\d{2}):(?P<sec>\d{2}) (?P<hote>\S+) '
    r'(?P<prog>[^:\[]+)(?:\[(?P<pid>\d+)\])?: (?P<msg>.*)$')
RE_ECHEC_INV = re.compile(
    r'^Failed password for invalid user (?P<user>\S+) from (?P<ip>\S+) '
    r'port (?P<port>\d+) ssh2')
RE_ECHEC = re.compile(
    r'^Failed password for (?P<user>\S+) from (?P<ip>\S+) '
    r'port (?P<port>\d+) ssh2')
RE_INV = re.compile(r'^Invalid user (?P<user>\S+) from (?P<ip>\S+) port (?P<port>\d+)')
RE_SUCCES = re.compile(
    r'^Accepted (?P<meth>\S+) for (?P<user>\S+) from (?P<ip>\S+) '
    r'port (?P<port>\d+) ssh2')

annee = datetime.now().year
echecs, succes, invalides, marqueurs = [], [], [], 0
periode = [None, None]

def horodater(m, chaine_brute):
    global annee
    an = annee
    try:
        dt = datetime(int(an), MOIS[m.group('mois')], int(m.group('jour')),
                      int(m.group('heure')), int(m.group('min')),
                      int(m.group('sec')), tzinfo=timezone.utc)
    except (KeyError, ValueError):
        return None
    # Un journal de décembre lu en janvier appartient à l'année précédente.
    maintenant = datetime.now(timezone.utc)
    if dt > maintenant.replace(year=maintenant.year + 1):
        dt = dt.replace(year=an - 1)
    elif (dt - maintenant).total_seconds() > 86400 * 180:
        dt = dt.replace(year=an - 1)
    return dt

for num, ligne in enumerate(lignes, 1):
    m = RE_LIGNE.match(ligne)
    if not m:
        continue
    dt = horodater(m, ligne)
    if dt is None:
        continue
    if periode[0] is None or dt < periode[0]:
        periode[0] = dt
    if periode[1] is None or dt > periode[1]:
        periode[1] = dt
    msg = m.group('msg')
    if 'MARQUEUR-DEBUT-503' in msg:
        marqueurs += 1
        continue
    me = RE_ECHEC_INV.match(msg)
    if me:
        echecs.append({'ts': dt, 'ip': me.group('ip'), 'user': me.group('user'),
                       'invalid': True, 'ligne': num})
        continue
    me = RE_ECHEC.match(msg)
    if me:
        echecs.append({'ts': dt, 'ip': me.group('ip'), 'user': me.group('user'),
                       'invalid': False, 'ligne': num})
        continue
    mi = RE_INV.match(msg)
    if mi:
        invalides.append({'ts': dt, 'ip': mi.group('ip'), 'user': mi.group('user')})
        continue
    ms = RE_SUCCES.match(msg)
    if ms:
        succes.append({'ts': dt, 'ip': ms.group('ip'), 'user': ms.group('user'),
                       'methode': ms.group('meth'), 'ligne': num})
        continue

from collections import defaultdict, Counter

ips = sorted({e['ip'] for e in echecs} | {s['ip'] for s in succes} |
             {i['ip'] for i in invalides})

def pic_fenetre(times, fenetre):
    times = sorted(times)
    best = (0, None, None)
    j = 0
    for i in range(len(times)):
        if j < i:
            j = i
        while j < len(times) and (times[j] - times[i]).total_seconds() <= fenetre:
            j += 1
        if j - i > best[0]:
            best = (j - i, times[i], times[j - 1])
    return best

resultats = []
for ip in ips:
    ef = [e for e in echecs if e['ip'] == ip]
    su = [s for s in succes if s['ip'] == ip]
    iv = [i for i in invalides if i['ip'] == ip]
    pic, pic_debut, pic_fin = pic_fenetre([e['ts'] for e in ef], O['fenetre'])
    comptes = Counter(e['user'] for e in ef)
    premier_echec = min((e['ts'] for e in ef), default=None)
    succ_apres = [s for s in su if premier_echec and s['ts'] >= premier_echec]
    bruteforce = pic >= O['seuil'] and len(ef) > 0
    compromis = bool(succ_apres)
    verdet = ('COMPROMISSION PROBABLE' if compromis else
              'FORCE BRUTE' if bruteforce else
              'ACTIVITE NORMALE' if su else 'A SURVEILLER' if ef else 'NORMAL')
    resultats.append({
        'ip': ip, 'nb_echecs': len(ef), 'nb_succes': len(su),
        'nb_invalides': len(iv), 'comptes': dict(comptes.most_common()),
        'pic': pic, 'pic_debut': pic_debut.isoformat() if pic_debut else None,
        'pic_fin': pic_fin.isoformat() if pic_fin else None,
        'premier_echec': premier_echec.isoformat() if premier_echec else None,
        'dernier_echec': max((e['ts'] for e in ef), default=None).isoformat() if ef else None,
        'bruteforce': bruteforce, 'compromission': compromis,
        'succes_apres_echecs': [
            {'user': s['user'], 'methode': s['methode'], 'ts': s['ts'].isoformat()}
            for s in succ_apres],
        'verdict': verdet,
    })

resultats.sort(key=lambda r: (-r['nb_echecs'], r['ip']))
alertes = []
for r in resultats:
    if r['bruteforce']:
        alertes.append(
            f"{r['ip']} : force brute — {r['nb_echecs']} échec(s), pic de "
            f"{r['pic']} en {O['fenetre']} s (seuil {O['seuil']})")
    if r['compromission']:
        for s in r['succes_apres_echecs']:
            alertes.append(
                f"{r['ip']} : compromission probable — succès '{s['user']}' "
                f"({s['methode']}) après {r['nb_echecs']} échec(s)")
verdict_global = ('COMPROMISSION PROBABLE'
                  if any(r['compromission'] for r in resultats)
                  else 'FORCE BRUTE DETECTEE'
                  if any(r['bruteforce'] for r in resultats)
                  else 'AUCUNE FORCE BRUTE DETECTEE')

comptes_total = Counter(e['user'] for e in echecs)
invalides_set = {i['user'] for i in invalides}
detail_comptes = []
for u, n in comptes_total.most_common():
    invalide = u in invalides_set or any(e['user'] == u and e['invalid'] for e in echecs)
    detail_comptes.append({'user': u, 'echecs': n, 'invalide': invalide})

def hhmmss(iso):
    if not iso:
        return '-'
    dt = datetime.fromisoformat(iso)
    return dt.strftime('%H:%M:%S')

def hhmm(iso):
    if not iso:
        return '-'
    return datetime.fromisoformat(iso).strftime('%H:%M')

JSON = {
    'projet': '11-503',
    'journal': JOURNAL,
    'sha256': sha256,
    'lignes': len(lignes),
    'periode': {
        'debut': periode[0].isoformat() if periode[0] else None,
        'fin': periode[1].isoformat() if periode[1] else None,
    },
    'seuils': {'seuil_echecs': O['seuil'], 'fenetre_s': O['fenetre']},
    'totaux': {
        'echecs': len(echecs), 'succes': len(succes),
        'comptes_cibles': len(comptes_total),
        'ips_sources': len(ips), 'marqueurs': marqueurs,
    },
    'ips': resultats,
    'comptes': detail_comptes,
    'alertes': alertes,
    'verdict': verdict_global,
}
if O['json']:
    try:
        with open(O['json'], 'w', encoding='utf-8') as fh:
            json.dump(JSON, fh, ensure_ascii=False, indent=2)
            fh.write('\n')
    except OSError as exc:
        print(f"ERREUR : écriture JSON impossible ({O['json']}) : {exc}", file=sys.stderr)
        sys.exit(2)

debut_txt = periode[0].strftime('%Y-%m-%d %H:%M:%S') if periode[0] else '?'
fin_txt = periode[1].strftime('%Y-%m-%d %H:%M:%S') if periode[1] else '?'

if O['resume']:
    print("=== 11-503 - Detection de force brute SSH (resume) ===")
    print(f"Journal : {JOURNAL} | {len(lignes)} lignes | sha256 {sha256[:16]}...")
    print(f"Periode : {debut_txt} -> {fin_txt}")
    print(f"Evenements : {len(echecs)} echec(s) | {len(succes)} succes | {len(ips)} IP source")
    print(f"Seuils : >= {O['seuil']} echec(s) en {O['fenetre']} s")
    print()
    print(f"{'IP source':<16} {'Echecs':>6} {'Comptes':>7} {'Pic':>4} {'Fenetre du pic':<19} {'Succes':>6}  Verdict")
    print("-" * 86)
    for r in resultats:
        fen = (f"{hhmmss(r['pic_debut'])}->{hhmmss(r['pic_fin'])}"
               if r['pic_debut'] else '-')
        print(f"{r['ip']:<16} {r['nb_echecs']:>6} {len(r['comptes']):>7} "
              f"{r['pic']:>4} {fen:<19} {r['nb_succes']:>6}  {r['verdict']}")
    print()
    print("-- Comptes les plus cibles --")
    for c in detail_comptes[:O['top']]:
        genre = 'inexistant' if c['invalide'] else 'existant'
        print(f"  {c['user']:<14} {c['echecs']:>3} echec(s)  ({genre})")
    print()
    print(f"Verdict global : {verdict_global}")
    for a in alertes:
        print(f"  [ALERTE] {a}")
    if not alertes:
        print("  Aucune alerte : aucun comportement de force brute au-dessus du seuil.")
    sys.exit(0)

print("=== 11-503 · Analyse des journaux d'authentification SSH ===")
print(f"Journal    : {JOURNAL}")
print(f"SHA-256    : {sha256}")
print(f"Lignes     : {len(lignes)}")
print(f"Période    : {debut_txt} → {fin_txt} (horodatage du journal)")
print(f"Événements : {len(echecs)} échec(s) de mot de passe, {len(succes)} succès, "
      f"{len(comptes_total)} compte(s) ciblé(s), {len(ips)} IP source")
print(f"Seuils     : force brute si ≥ {O['seuil']} échec(s) en {O['fenetre']} s "
      f"(marqueur de début : {marqueurs})")
print()
print("== Synthèse par IP source ==")
print(f"{'IP source':<16} {'Échecs':>6} {'Comptes':>7} {'Pic':>4} "
      f"{'Fenêtre du pic':<19} {'Succès':>6}  Verdict")
print("-" * 88)
for r in resultats:
    fen = (f"{hhmmss(r['pic_debut'])}→{hhmmss(r['pic_fin'])}"
           if r['pic_debut'] else '-')
    print(f"{r['ip']:<16} {r['nb_echecs']:>6} {len(r['comptes']):>7} "
          f"{r['pic']:>4} {fen:<19} {r['nb_succes']:>6}  {r['verdict']}")
print()
print("== Comptes les plus ciblés ==")
for c in detail_comptes[:O['top']]:
    genre = 'inexistant' if c['invalide'] else 'existant'
    print(f"  {c['user']:<16} {c['echecs']:>4} échec(s)  ({genre})")
print()
print("== Détail des IP suspectes ==")
suspectes = [r for r in resultats if r['bruteforce'] or r['compromission']]
if not suspectes:
    print("  Aucune IP au-dessus des seuils.")
for r in suspectes:
    print(f"- {r['ip']} · {r['verdict']}")
    print(f"    échecs          : {r['nb_echecs']} entre "
          f"{hhmmss(r['premier_echec'])} et {hhmmss(r['dernier_echec'])}")
    print(f"    pic             : {r['pic']} échec(s) en {O['fenetre']} s "
          f"({hhmmss(r['pic_debut'])} → {hhmmss(r['pic_fin'])})")
    top = ', '.join(f"{u}×{n}" for u, n in list(r['comptes'].items())[:8])
    print(f"    comptes ciblés  : {top}")
    if r['succes_apres_echecs']:
        for s in r['succes_apres_echecs']:
            print(f"    succès après échecs : {s['user']} par {s['methode']} "
                  f"à {hhmmss(s['ts'])}")
    else:
        print("    succès après échecs : aucun")
print()
print("== Alertes ==")
if alertes:
    for a in alertes:
        print(f"  [ALERTE] {a}")
else:
    print("  Aucune alerte : aucun comportement de force brute au-dessus du seuil.")
print()
print(f"VERDICT GLOBAL : {verdict_global}")
print()
print("== Recommandations de réponse ==")
print("  1. Bloquer l'IP source au pare-feu (iptables/nftables ou fail2ban) pendant la crise.")
print("  2. Désactiver l'authentification par mot de passe SSH (clés uniquement),")
print("     réduire MaxAuthTries et restreindre AllowUsers (voir configs/).")
print("  3. Si un succès suit des échecs : révoquer le mot de passe, vérifier les")
print("     commandes exécutées et durcir le compte compromis.")
sys.exit(0)
PY
