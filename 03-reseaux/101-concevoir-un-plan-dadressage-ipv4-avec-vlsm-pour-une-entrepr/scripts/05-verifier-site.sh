#!/bin/bash
# Vérifie le site déployé : chemins choisis (ip route get), pings croisés
# vers toutes les passerelles de zones et tous les loopbacks, extrémités WAN
# du site, puis une preuve brute ping vers un site distant.
set -u
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

python3 - <<'PY'
import json
import re
import subprocess
import sys

PLAN = json.load(open('/tmp/vlsm/plan-adressage.json'))


def run(cmd):
    return subprocess.run(cmd, capture_output=True, text=True)


def ping_ok(src, dst):
    r = subprocess.run(['ping', '-n', '-c', '1', '-W', '1', '-q', '-I', src, dst],
                       capture_output=True, text=True)
    return r.returncode == 0


# Identifier le site local et son interface d'administration.
adresses = []
for ligne in run(['ip', '-o', '-4', 'addr', 'show']).stdout.splitlines():
    champs = ligne.split()
    if len(champs) >= 4 and champs[2] == 'inet':
        adresses.append((champs[1], champs[3].split('/')[0]))
ip_par_site = {s['ip_gestion']: s for s in PLAN['sites']}
trouve = [(dev, ip) for dev, ip in adresses if ip in ip_par_site]
if not trouve:
    sys.exit(f"aucune adresse de site parmi {adresses}")
underlay, ip_locale = trouve[0]
site = ip_par_site[ip_locale]
code = site['code']
sites_par_code = {s['code']: s for s in PLAN['sites']}

src_zone = next(z for z in site['zones'] if z['zone'] == 'Utilisateurs')['passerelle']
lb_local = next(x for x in PLAN['loopbacks'] if x['site'] == code)
src_lb = lb_local['reseau'].split('/')[0]

# Liens WAN impliquant ce site : pair -> (nom, extrémité locale, extrémité distante)
liens_site = {}
for lien in PLAN['liens_wan']:
    if lien['site_a'] == code:
        pair, local, peer = lien['site_b'], lien['extremite_a'], lien['extremite_b']
    elif lien['site_b'] == code:
        pair, local, peer = lien['site_a'], lien['extremite_b'], lien['extremite_a']
    else:
        continue
    liens_site.setdefault(pair, []).append((lien['nom'], local, peer))

print(f"== Vérification VLSM — {code} ({site['nom']}, {site['vm']}, {ip_locale}) ==")

print("\n-- Chemins vers les sites distants (ip route get) --")
for cible in PLAN['sites']:
    if cible['code'] == code:
        continue
    dest = next(z for z in cible['zones'] if z['zone'] == 'Utilisateurs')['passerelle']
    sortie = run(['ip', '-4', 'route', 'get', dest, 'from', src_zone]).stdout.strip()
    m = re.search(r'via (\S+) dev (\S+)', sortie)
    via, dev = (m.group(1), m.group(2)) if m else ('?', '?')
    verdict = 'OK' if via == cible['ip_gestion'] else 'KO'
    print(f"vers {cible['bloc']:<17} via {via:<13} dev {dev:<6} ({cible['code']}) {verdict}")

print("\n-- Pings croisés (source zone {0} / loopback {1}) --".format(src_zone, src_lb))
print(f"{'Destination':<14}{'Zones LAN':<11}{'Loopback':<10}{'Lien WAN (/30)':<17}Bilan")

total_zones = total_zones_ok = 0
total_lb = total_lb_ok = 0
total_wan = total_wan_ok = 0
tout_ok = True
premiere_cible = None

for cible in PLAN['sites']:
    ccode = cible['code']
    z_ok = sum(1 for z in cible['zones'] if ping_ok(src_zone, z['passerelle']))
    z_tot = len(cible['zones'])
    lb_cible = next(x for x in PLAN['loopbacks'] if x['site'] == ccode)
    lb_ip = lb_cible['reseau'].split('/')[0]
    lb_ok = 1 if ping_ok(src_lb, lb_ip) else 0

    liens = liens_site.get(ccode, [])
    if liens:
        res_liens = [(nom, ping_ok(local, peer)) for nom, local, peer in liens]
        w_ok = sum(1 for _, ok in res_liens if ok)
        w_tot = len(res_liens)
        wan_txt = ", ".join(f"{nom} {int(ok)}/1" for nom, ok in res_liens)
    else:
        w_ok = w_tot = 0
        wan_txt = "—"

    total_zones += z_tot
    total_zones_ok += z_ok
    total_lb += 1
    total_lb_ok += lb_ok
    total_wan += w_tot
    total_wan_ok += w_ok
    ok_ligne = (z_ok == z_tot and lb_ok == 1 and w_ok == w_tot)
    tout_ok = tout_ok and ok_ligne
    label = f"{ccode} (local)" if ccode == code else ccode
    print(f"{label:<14}{str(z_ok) + '/' + str(z_tot):<11}"
          f"{str(lb_ok) + '/1':<10}{wan_txt:<17}{'OK' if ok_ligne else 'KO'}")
    if ccode != code and premiere_cible is None:
        premiere_cible = (cible, next(z for z in cible['zones']
                                     if z['zone'] == 'Utilisateurs'))

total_ok = total_zones_ok == total_zones and total_lb_ok == total_lb and total_wan_ok == total_wan
print(f"{'TOTAL':<14}{str(total_zones_ok) + '/' + str(total_zones):<11}"
      f"{str(total_lb_ok) + '/' + str(total_lb):<10}"
      f"{str(total_wan_ok) + '/' + str(total_wan):<17}{'OK' if total_ok else 'KO'}")
tests = total_zones + total_lb + total_wan
reussis = total_zones_ok + total_lb_ok + total_wan_ok
print(f"Bilan : {reussis}/{tests} pings réussis ({reussis * 100.0 / tests:.1f} %)")

if premiere_cible is not None:
    cible, zone = premiere_cible
    print(f"\n-- Preuve brute : ping {code} → {cible['code']} "
          f"{zone['passerelle']} ({zone['zone']}) depuis {src_zone} --")
    r = subprocess.run(['ping', '-n', '-c', '2', '-W', '1', '-I', src_zone, zone['passerelle']],
                       capture_output=True, text=True)
    for ligne in r.stdout.splitlines():
        if ligne.strip():
            print(ligne)

sys.exit(0 if tout_ok else 1)
PY
