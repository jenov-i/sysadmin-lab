#!/bin/bash
# Déploie le plan VLSM calculé sur la VM qui joue le rôle du site :
# une interface dummy par zone (adresse de passerelle), l'extrémité locale
# de chaque lien WAN /30, le loopback /32, puis les routes vers les blocs
# des autres sites, leurs loopbacks et les extrémités WAN distantes.
# Le réseau d'administration 192.168.99.0/24 sert d'underlay entre les VM.
set -euo pipefail
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

python3 - <<'PY'
import json
import subprocess
import sys

PLAN = json.load(open('/tmp/vlsm/plan-adressage.json'))


def run(cmd, check=True):
    r = subprocess.run(cmd, capture_output=True, text=True)
    if check and r.returncode != 0:
        sys.exit(f"échec : {' '.join(cmd)}\n{r.stderr.strip()}")
    return r.stdout.strip()


# Identifier le site et l'interface d'administration depuis les adresses réelles.
adresses = []
for ligne in run(['ip', '-o', '-4', 'addr', 'show']).splitlines():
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

print(f"== Déploiement VLSM — {site['vm']} · {code} ({site['nom']}) · "
      f"{ip_locale} via {underlay} ==")

print("\n-- 1. Nettoyage préalable des interfaces vlsm-* et routes 10.120.* --")
for ligne in run(['ip', '-o', 'link', 'show']).splitlines():
    nom = ligne.split(': ')[1].split('@')[0]
    if nom.startswith('vlsm-'):
        run(['ip', 'link', 'del', nom])
        print(f"  supprimée : {nom}")
for ligne in run(['ip', '-4', 'route', 'show']).splitlines():
    prefixe = ligne.split()[0]
    if prefixe.startswith('10.120.'):
        run(['ip', 'route', 'del', prefixe], check=False)
        print(f"  route supprimée : {prefixe}")

print("\n-- 2. Passerelles de zones (une interface dummy par sous-réseau) --")
n_zones = 0
for z in site['zones']:
    dev = z['interface']
    run(['ip', 'link', 'add', dev, 'type', 'dummy'])
    run(['ip', 'addr', 'add', f"{z['passerelle']}/{z['prefixe']}", 'dev', dev])
    run(['ip', 'link', 'set', dev, 'up'])
    n_zones += 1
    print(f"  {dev:<16} {z['passerelle'] + '/' + str(z['prefixe']):<18} "
          f"{z['zone']} ({z['reseau']})")

print("\n-- 3. Liens WAN /30 (extrémité locale de chaque lien du site) --")
wan_peer_routes = []
for lien in PLAN['liens_wan']:
    if code == lien['site_a']:
        pair, local, peer = lien['site_b'], lien['extremite_a'], lien['extremite_b']
    elif code == lien['site_b']:
        pair, local, peer = lien['site_a'], lien['extremite_b'], lien['extremite_a']
    else:
        continue
    dev = f"vlsm-{code.lower()}-w-{pair.lower()}"
    run(['ip', 'link', 'add', dev, 'type', 'dummy'])
    run(['ip', 'addr', 'add', f"{local}/30", 'dev', dev])
    run(['ip', 'link', 'set', dev, 'up'])
    wan_peer_routes.append((pair, peer, lien['nom']))
    print(f"  {dev:<16} {local + '/30':<18} {lien['nom']} ↔ {pair} ({peer})")

lb = next(x for x in PLAN['loopbacks'] if x['site'] == code)
lb_ip = lb['reseau'].split('/')[0]
dev_lo = f"vlsm-{code.lower()}-lo"
run(['ip', 'link', 'add', dev_lo, 'type', 'dummy'])
run(['ip', 'addr', 'add', f"{lb_ip}/32", 'dev', dev_lo])
run(['ip', 'link', 'set', dev_lo, 'up'])
print(f"\n-- 4. Loopback /32 (Router-ID) --\n  {dev_lo:<16} {lb_ip + '/32'}")

n_routes = 0
print("\n-- 5. Routes résumées vers les blocs des sites distants --")
for autre in PLAN['sites']:
    if autre['code'] == code:
        continue
    run(['ip', 'route', 'replace', autre['bloc'],
         'via', autre['ip_gestion'], 'dev', underlay])
    n_routes += 1
    print(f"  {autre['bloc']:<17} via {autre['ip_gestion']:<13} "
          f"({autre['code']} — {autre['nom']})")

print("\n-- 6. Routes /32 vers les loopbacks distants --")
for x in PLAN['loopbacks']:
    if x['site'] == code:
        continue
    cible = sites_par_code[x['site']]
    run(['ip', 'route', 'replace', x['reseau'],
         'via', cible['ip_gestion'], 'dev', underlay])
    n_routes += 1
    print(f"  {x['reseau']:<18} via {cible['ip_gestion']:<13} ({x['site']})")

print("\n-- 7. Routes /32 vers les extrémités WAN distantes (au-delà du /30) --")
for pair, peer_ip, nom in wan_peer_routes:
    cible = sites_par_code[pair]
    run(['ip', 'route', 'replace', f"{peer_ip}/32",
         'via', cible['ip_gestion'], 'dev', underlay])
    n_routes += 1
    print(f"  {peer_ip + '/32':<18} via {cible['ip_gestion']:<13} ({nom})")

print(f"\nBilan {code} : {n_zones} zones, {len(wan_peer_routes)} lien(s) WAN, "
      f"1 loopback, {n_routes} routes distantes")
PY
