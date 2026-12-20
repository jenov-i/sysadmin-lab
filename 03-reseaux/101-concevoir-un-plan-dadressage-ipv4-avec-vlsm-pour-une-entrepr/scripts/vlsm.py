#!/usr/bin/env python3
"""Plan d'adressage IPv4 VLSM pour une entreprise multi-sites.

Le besoin est décrit dans `configs/besoins-vlsm.json` : un espace privé, des
sites avec leurs zones (nombre d'hôtes nécessaires) et des liens WAN. L'outil
dimensionne chaque zone, découpe un bloc par site, puis alloue les liens WAN
en /30 et les loopbacks en /32 dans une réserve de transit. Il vérifie ensuite
le plan avec le module `ipaddress` (indépendant du calcul d'allocation) :

  python3 scripts/vlsm.py generer --entree configs/besoins-vlsm.json --sortie-dir configs
  python3 scripts/vlsm.py verifier --plan configs/plan-adressage.json
  python3 scripts/vlsm.py afficher --plan configs/plan-adressage.json --vue tableau
  python3 scripts/vlsm.py autotest

Le fichier `plan-adressage.json` est la source unique : les scripts de
déploiement et de vérification déploient exactement les adresses calculées ici.
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import ipaddress
import json
import sys
import textwrap
from pathlib import Path

ABREGES = {
    "Utilisateurs": "lan",
    "Voix": "vox",
    "Wi-Fi": "wifi",
    "Serveurs": "srv",
    "Serveurs locaux": "srv",
    "Administration": "adm",
    "DMZ": "dmz",
}

MASQUES = {
    p: str(ipaddress.IPv4Network(f"0.0.0.0/{p}").netmask) for p in range(8, 33)
}


class ErreurPlan(Exception):
    """Erreur de saisie ou plan invalide."""


def prefixe_pour_besoin(besoin: int) -> tuple[int, int, int]:
    """Plus petit sous-réseau standard (2 hôtes minimum) couvrant `besoin`."""
    if isinstance(besoin, bool) or not isinstance(besoin, int) or besoin < 1:
        raise ErreurPlan(f"besoin d'hôtes invalide : {besoin!r}")
    for prefixe in range(30, 7, -1):
        capacite = (1 << (32 - prefixe)) - 2
        if capacite >= besoin:
            return prefixe, 1 << (32 - prefixe), capacite
    raise ErreurPlan(f"besoin {besoin} trop grand pour un /8")


def taille_bloc_site(somme: int) -> tuple[int, int]:
    """Bloc site : plus petite puissance de deux couvrant la somme des zones."""
    if somme < 1:
        raise ErreurPlan("un site doit demander au moins une adresse")
    taille = 1 << (somme - 1).bit_length()
    return taille, 32 - (taille.bit_length() - 1)


def placer(curseur: int, taille: int, debut: int, fin: int, libelle: str) -> tuple[int, int]:
    """Alloue `taille` adresses alignées sur `taille` dans [debut, fin]."""
    adresse = ((curseur + taille - 1) // taille) * taille
    if adresse < debut or adresse + taille - 1 > fin:
        raise ErreurPlan(f"espace insuffisant pour {libelle} ({taille} adresses)")
    return adresse, adresse + taille


def decrire_reseau(reseau: ipaddress.IPv4Network) -> dict:
    if reseau.prefixlen == 32:
        premiere = derniere = diffusion = reseau.network_address
        capacite = 1
    else:
        premiere = reseau.network_address + 1
        derniere = reseau.broadcast_address - 1
        diffusion = reseau.broadcast_address
        capacite = reseau.num_addresses - 2
    return {
        "reseau": str(reseau),
        "prefixe": reseau.prefixlen,
        "masque": str(reseau.netmask),
        "wildcard": str(reseau.hostmask),
        "adresse_reseau": str(reseau.network_address),
        "premiere_utilisable": str(premiere),
        "derniere_utilisable": str(derniere),
        "diffusion": str(diffusion),
        "passerelle": str(premiere),
        "capacite": capacite,
    }


def generer_plan(entree: dict) -> dict:
    """Calcule le plan complet à partir du besoin et le contrôle."""
    for cle in ("entreprise", "espace", "reserve_transit", "sites", "liens_wan"):
        if cle not in entree:
            raise ErreurPlan(f"clé manquante dans le besoin : {cle}")
    racine = ipaddress.ip_network(entree["espace"], strict=True)
    transit = ipaddress.ip_network(entree["reserve_transit"], strict=True)
    if racine.version != 4 or transit.version != 4:
        raise ErreurPlan("seul IPv4 est géré par ce plan")
    if not transit.subnet_of(racine):
        raise ErreurPlan(f"{transit} n'est pas dans {racine}")

    sites = entree["sites"]
    if not sites:
        raise ErreurPlan("aucun site dans le besoin")
    codes = [s.get("code") for s in sites]
    if len(set(codes)) != len(codes) or any(not c for c in codes):
        raise ErreurPlan("codes de site absents ou dupliqués")

    # 1. Dimensionner les zones et le bloc nécessaire à chaque site.
    prepares = []
    for site in sites:
        zones = site.get("zones") or []
        if not zones:
            raise ErreurPlan(f"site {site['code']} sans zone")
        noms = [z.get("zone") for z in zones]
        if len(set(noms)) != len(noms) or any(not n for n in noms):
            raise ErreurPlan(f"zones absentes ou dupliquées sur {site['code']}")
        zones_dim = []
        somme = 0
        for zone in zones:
            prefixe, taille, capacite = prefixe_pour_besoin(zone["besoin_hotes"])
            zones_dim.append({"zone": zone["zone"], "besoin": zone["besoin_hotes"],
                              "usage": zone.get("usage", ""), "prefixe": prefixe,
                              "taille": taille, "capacite": capacite})
            somme += taille
        taille_bloc, prefixe_bloc = taille_bloc_site(somme)
        prepares.append({"site": site, "zones": zones_dim, "somme": somme,
                         "taille_bloc": taille_bloc, "prefixe_bloc": prefixe_bloc})

    # 2. Répartir les blocs de sites, du plus grand au plus petit (VLSM).
    curseur = int(racine.network_address)
    fin_racine = int(racine.broadcast_address)
    blocs = {}
    for p in sorted(prepares, key=lambda x: (-x["taille_bloc"], x["site"]["code"])):
        adresse, suivant = placer(curseur, p["taille_bloc"], int(racine.network_address),
                                  fin_racine, f"bloc du site {p['site']['code']}")
        bloc = ipaddress.ip_network((adresse, p["prefixe_bloc"]))
        if bloc.overlaps(transit):
            raise ErreurPlan(f"le bloc du site {p['site']['code']} chevauche la réserve {transit}")
        blocs[p["site"]["code"]] = (bloc, adresse, suivant)
        curseur = suivant

    # 3. Découper chaque bloc site entre ses zones, de la plus grande à la plus petite.
    sites_sortie = []
    for p in prepares:
        site = p["site"]
        bloc, debut_bloc, fin_bloc = blocs[site["code"]]
        curseur_site = debut_bloc
        zones_sortie = []
        for z in sorted(p["zones"], key=lambda x: (-x["taille"], x["zone"])):
            adresse, suivant = placer(curseur_site, z["taille"], debut_bloc,
                                      int(bloc.broadcast_address),
                                      f"zone {z['zone']} de {site['code']}")
            reseau = ipaddress.ip_network((adresse, z["prefixe"]))
            if not reseau.subnet_of(bloc):
                raise ErreurPlan(f"{reseau} déborde du bloc {bloc} ({site['code']})")
            desc = decrire_reseau(reseau)
            abr = ABREGES.get(z["zone"], z["zone"].lower().replace(" ", "")[:4])
            zones_sortie.append({
                "zone": z["zone"],
                "besoin_hotes": z["besoin"],
                "usage": z["usage"],
                **desc,
                "marge": z["capacite"] - z["besoin"],
                "utilisation_pct": round(z["besoin"] * 100.0 / z["capacite"], 1),
                "interface": f"vlsm-{site['code'].lower()}-{abr}",
            })
            curseur_site = suivant
        sites_sortie.append({
            "code": site["code"],
            "nom": site.get("nom", site["code"]),
            "vm": site.get("vm", ""),
            "ip_gestion": site.get("ip_gestion", ""),
            "bloc": str(bloc),
            "prefixe_bloc": bloc.prefixlen,
            "masque_bloc": str(bloc.netmask),
            "adresses_bloc": bloc.num_addresses,
            "besoin_total": sum(z["besoin_hotes"] for z in zones_sortie),
            "capacite_totale": sum(z["capacite"] for z in zones_sortie),
            "sous_reseaux": len(zones_sortie),
            "zones": zones_sortie,
        })

    # 4. Réserve de transit : liens WAN en /30 puis loopbacks /32.
    curseur = int(transit.network_address)
    fin_transit = int(transit.broadcast_address)
    liens_sortie = []
    for lien in entree["liens_wan"]:
        for cle in ("nom", "a", "b"):
            if cle not in lien:
                raise ErreurPlan(f"lien WAN incomplet : {lien!r}")
        if lien["a"] not in blocs or lien["b"] not in blocs:
            raise ErreurPlan(f"lien WAN {lien['nom']} référence un site inconnu")
        adresse, suivant = placer(curseur, 4, int(transit.network_address),
                                  fin_transit, f"lien WAN {lien['nom']}")
        reseau = ipaddress.ip_network((adresse, 30))
        desc = decrire_reseau(reseau)
        liens_sortie.append({
            "nom": lien["nom"],
            "site_a": lien["a"],
            "site_b": lien["b"],
            "usage": lien.get("usage", ""),
            **desc,
            "extremite_a": desc["premiere_utilisable"],
            "extremite_b": desc["derniere_utilisable"],
            "marge": 0,
            "utilisation_pct": 100.0,
        })
        curseur = suivant

    loopbacks = []
    for site in sites:
        adresse, suivant = placer(curseur, 1, int(transit.network_address),
                                  fin_transit, f"loopback {site['code']}")
        reseau = ipaddress.ip_network((adresse, 32))
        desc = decrire_reseau(reseau)
        loopbacks.append({
            "site": site["code"],
            "nom": f"Loopback {site['code']}",
            "usage": "Adresse de boucle / Router-ID",
            **desc,
            "marge": 0,
            "utilisation_pct": 100.0,
        })
        curseur = suivant

    plan = {
        "entreprise": entree["entreprise"],
        "objet": entree.get("objet", ""),
        "espace": str(racine),
        "reserve_transit": str(transit),
        "sites": sites_sortie,
        "liens_wan": liens_sortie,
        "loopbacks": loopbacks,
    }
    plan["controles"] = verifier_plan(plan)
    plan["synthese"] = synthese(plan)
    return plan


def _reseau(entree: dict) -> ipaddress.IPv4Network:
    return ipaddress.ip_network(entree, strict=True)


def verifier_plan(plan: dict) -> list[dict]:
    """Recalcule et contrôle tout le plan ; lève ErreurPlan au premier échec."""
    controles: list[dict] = []

    def noter(nom: str, ok: bool, detail: str) -> None:
        if not ok:
            raise ErreurPlan(f"contrôle échoué — {nom} : {detail}")
        controles.append({"controle": nom, "ok": True, "detail": detail})

    racine = _reseau(plan["espace"])
    transit = _reseau(plan["reserve_transit"])
    noter("Espace racine", transit.subnet_of(racine),
          f"réserve transit {transit} dans {racine}")

    sites = plan["sites"]
    blocs: list[ipaddress.IPv4Network] = []
    zones_total = 0
    besoin_total = 0
    capacite_totale = 0
    marge_min = None
    for site in sites:
        bloc = _reseau(site["bloc"])
        if not bloc.subnet_of(racine):
            raise ErreurPlan(f"bloc {bloc} hors de {racine}")
        if bloc.overlaps(transit):
            raise ErreurPlan(f"bloc {bloc} chevauche la réserve {transit}")
        if bloc.prefixlen != site["prefixe_bloc"]:
            raise ErreurPlan(f"préfixe de bloc incohérent pour {site['code']}")
        if site["adresses_bloc"] != bloc.num_addresses:
            raise ErreurPlan(f"taille de bloc incohérente pour {site['code']}")
        for autre in blocs:
            if bloc.overlaps(autre):
                raise ErreurPlan(f"blocs qui se chevauchent : {bloc} et {autre}")
        blocs.append(bloc)

        zones_reseaux: list[ipaddress.IPv4Network] = []
        besoin_site = capacite_site = 0
        for zone in site["zones"]:
            zones_total += 1
            reseau = _reseau(zone["reseau"])
            if not reseau.subnet_of(bloc):
                raise ErreurPlan(f"zone {zone['zone']} ({reseau}) hors du bloc {bloc}")
            for autre in zones_reseaux:
                if reseau.overlaps(autre):
                    raise ErreurPlan(f"zones qui se chevauchent : {reseau} et {autre}")
            zones_reseaux.append(reseau)
            attendu = decrire_reseau(reseau)
            for cle, valeur in attendu.items():
                if zone.get(cle) != valeur:
                    raise ErreurPlan(
                        f"{site['code']}/{zone['zone']} : {cle}={zone.get(cle)!r}, attendu {valeur!r}")
            if zone["capacite"] < zone["besoin_hotes"]:
                raise ErreurPlan(
                    f"{site['code']}/{zone['zone']} : capacité {zone['capacite']} "
                    f"< besoin {zone['besoin_hotes']}")
            if isinstance(zone["besoin_hotes"], bool) or not isinstance(zone["besoin_hotes"], int) \
               or zone["besoin_hotes"] < 1:
                raise ErreurPlan(f"{site['code']}/{zone['zone']} : besoin invalide")
            if zone["marge"] != zone["capacite"] - zone["besoin_hotes"]:
                raise ErreurPlan(f"{site['code']}/{zone['zone']} : marge incohérente")
            if zone["passerelle"] != attendu["premiere_utilisable"]:
                raise ErreurPlan(f"{site['code']}/{zone['zone']} : passerelle hors plage")
            besoin_site += zone["besoin_hotes"]
            capacite_site += zone["capacite"]
            if marge_min is None or zone["marge"] < marge_min[0]:
                marge_min = (zone["marge"], f"{site['code']} {zone['zone']} "
                                           f"{zone['besoin_hotes']}/{zone['capacite']}")
        if besoin_site != site["besoin_total"] or capacite_site != site["capacite_totale"]:
            raise ErreurPlan(f"totaux incohérents pour {site['code']}")
        if len(site["zones"]) != site["sous_reseaux"]:
            raise ErreurPlan(f"nombre de zones incohérent pour {site['code']}")
        besoin_total += besoin_site
        capacite_totale += capacite_site

    noter("Blocs sites", len(blocs) == len(sites) and len(blocs) > 0,
          f"{len(blocs)} blocs disjoints : " + " · ".join(str(b) for b in blocs))
    noter("Zones LAN", zones_total > 0,
          f"{zones_total} zones dans leur bloc site, {besoin_total} hôtes demandés "
          f"/ {capacite_totale} disponibles")
    if marge_min is not None:
        noter("Marge minimale", marge_min[0] >= 0,
              f"{marge_min[0]} adresse(s) ({marge_min[1]})")

    # Transit : liens WAN puis loopbacks.
    transit_reseaux: list[ipaddress.IPv4Network] = []
    for lien in plan["liens_wan"]:
        reseau = _reseau(lien["reseau"])
        if reseau.prefixlen != 30:
            raise ErreurPlan(f"lien WAN {lien['nom']} n'est pas en /30")
        if not reseau.subnet_of(transit):
            raise ErreurPlan(f"lien WAN {lien['nom']} hors réserve transit")
        attendu = decrire_reseau(reseau)
        for cle, valeur in attendu.items():
            if lien.get(cle) != valeur:
                raise ErreurPlan(f"lien WAN {lien['nom']} : {cle} incohérent")
        if lien["extremite_a"] != attendu["premiere_utilisable"] or \
           lien["extremite_b"] != attendu["derniere_utilisable"]:
            raise ErreurPlan(f"extrémités incohérentes pour {lien['nom']}")
        for autre in transit_reseaux:
            if reseau.overlaps(autre):
                raise ErreurPlan(f"transit qui se chevauche : {reseau} et {autre}")
        transit_reseaux.append(reseau)

    for lb in plan["loopbacks"]:
        reseau = _reseau(lb["reseau"])
        if reseau.prefixlen != 32:
            raise ErreurPlan(f"loopback {lb['site']} n'est pas en /32")
        if not reseau.subnet_of(transit):
            raise ErreurPlan(f"loopback {lb['site']} hors réserve transit")
        attendu = decrire_reseau(reseau)
        for cle, valeur in attendu.items():
            if lb.get(cle) != valeur:
                raise ErreurPlan(f"loopback {lb['site']} : {cle} incohérent")
        for autre in transit_reseaux:
            if reseau.overlaps(autre):
                raise ErreurPlan(f"transit qui se chevauche : {reseau} et {autre}")
        transit_reseaux.append(reseau)

    noter("Liens WAN", len(plan["liens_wan"]) > 0,
          f"{len(plan['liens_wan'])} liens /30 dans {transit} : "
          + " · ".join(l["reseau"] for l in plan["liens_wan"]))
    noter("Loopbacks", len(plan["loopbacks"]) == len(sites),
          f"{len(plan['loopbacks'])} /32 uniques dans {transit} : "
          + " · ".join(l["reseau"] for l in plan["loopbacks"]))

    # Aucun chevauchement entre les sous-réseaux feuilles (zones, WAN, loopbacks).
    feuilles: list[ipaddress.IPv4Network] = []
    for site in sites:
        feuilles.extend(_reseau(z["reseau"]) for z in site["zones"])
    feuilles.extend(_reseau(l["reseau"]) for l in plan["liens_wan"])
    feuilles.extend(_reseau(l["reseau"]) for l in plan["loopbacks"])
    for i, a in enumerate(feuilles):
        for b in feuilles[i + 1:]:
            if a.overlaps(b):
                raise ErreurPlan(f"chevauchement entre {a} et {b}")
    noter("Chevauchements", True,
          f"0 conflit sur {len(feuilles)} sous-réseaux "
          f"({zones_total} zones + {len(plan['liens_wan'])} WAN + {len(plan['loopbacks'])} loopbacks)")

    adresses_sites = sum(b.num_addresses for b in blocs)
    libres = racine.num_addresses - adresses_sites - transit.num_addresses
    if libres < 0:
        raise ErreurPlan("allocations supérieures à l'espace racine")
    noter("Capacité", besoin_total <= capacite_totale,
          f"{besoin_total} hôtes demandés / {capacite_totale} disponibles "
          f"({besoin_total * 100.0 / capacite_totale:.1f} %)")
    noter("Espace libre", True,
          f"{libres} adresses hors blocs sites ({adresses_sites}) et réserve transit "
          f"({transit.num_addresses}) — {libres * 100.0 / racine.num_addresses:.1f} % de {racine}")
    return controles


def synthese(plan: dict) -> dict:
    racine = _reseau(plan["espace"])
    transit = _reseau(plan["reserve_transit"])
    adresses_sites = sum(_reseau(s["bloc"]).num_addresses for s in plan["sites"])
    besoin = sum(s["besoin_total"] for s in plan["sites"])
    capacite = sum(s["capacite_totale"] for s in plan["sites"])
    return {
        "sites": len(plan["sites"]),
        "zones_lan": sum(s["sous_reseaux"] for s in plan["sites"]),
        "liens_wan": len(plan["liens_wan"]),
        "loopbacks": len(plan["loopbacks"]),
        "besoin_hotes": besoin,
        "capacite_hotes": capacite,
        "utilisation_capacite_pct": round(besoin * 100.0 / capacite, 1),
        "adresses_blocs_sites": adresses_sites,
        "adresses_reserve_transit": transit.num_addresses,
        "adresses_libres": racine.num_addresses - adresses_sites - transit.num_addresses,
    }


def empreinte(plan: dict) -> str:
    canon = json.dumps(plan, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(canon.encode("utf-8")).hexdigest()


def texte_synthese(plan: dict) -> str:
    lignes = [f"Plan VLSM — {plan['entreprise']} · {len(plan['sites'])} sites · "
              f"racine {plan['espace']}"]
    lignes.append(f"{'Site':<5}{'Nom':<18}{'Bloc':<17}{'Adresses':>9}"
                  f"{'Besoin':>8}{'Capacité':>10}{'Zones':>7}")
    for s in plan["sites"]:
        lignes.append(f"{s['code']:<5}{s['nom']:<18}{s['bloc']:<17}"
                      f"{s['adresses_bloc']:>9}{s['besoin_total']:>8}"
                      f"{s['capacite_totale']:>10}{s['sous_reseaux']:>7}")
    syn = plan["synthese"]
    lignes.append(f"{'TOTAL':<40}{syn['adresses_blocs_sites']:>9}"
                  f"{syn['besoin_hotes']:>8}{syn['capacite_hotes']:>10}{syn['zones_lan']:>7}")
    lignes.append(f"Transit {plan['reserve_transit']} : {syn['liens_wan']} liens WAN /30 + "
                  f"{syn['loopbacks']} loopbacks /32")
    lignes.append(f"Espace libre : {syn['adresses_libres']} adresses "
                  f"({syn['adresses_libres'] * 100.0 / _reseau(plan['espace']).num_addresses:.1f} % du /16)")
    lignes.append(f"Contrôles : {len(plan['controles'])}/{len(plan['controles'])} OK · "
                  f"0 chevauchement · capacité {syn['besoin_hotes']}/{syn['capacite_hotes']} "
                  f"({syn['utilisation_capacite_pct']:.1f} %)")
    lignes.append(f"Empreinte plan : {empreinte(plan)}")
    return "\n".join(lignes)


def _enrouler(tete: str, suite: str, largeur: int = 96) -> list[str]:
    """Découpe une ligne trop longue pour la console (98 colonnes)."""
    morceaux = textwrap.wrap(f"{tete} {suite}", width=largeur, break_long_words=False)
    retrait = " " * (len(tete) + 1)
    return morceaux[:1] + [retrait + m for m in morceaux[1:]]


def texte_tableau(plan: dict) -> str:
    lignes = [f"Plan VLSM — {plan['entreprise']} · {plan['synthese']['zones_lan']} zones LAN · "
              f"{len(plan['liens_wan'])} liens WAN · {len(plan['loopbacks'])} loopbacks"]
    blocs = " · ".join(f"{s['code']} {s['bloc']}" for s in plan["sites"])
    lignes.append(f"Blocs sites : {blocs}")
    lignes.append(f"{'Site':<4} {'Zone':<16} {'Réseau':<18} {'Préf':<5} "
                  f"{'Besoin':>7} {'Capacité':>9} {'Passerelle':<17} {'Util.':>6}")
    for s in plan["sites"]:
        for z in s["zones"]:
            lignes.append(f"{s['code']:<4} {z['zone']:<16} {z['reseau']:<18} "
                          f"{'/' + str(z['prefixe']):<5} {z['besoin_hotes']:>7} "
                          f"{z['capacite']:>9} {z['passerelle']:<17} "
                          f"{z['utilisation_pct']:>5.1f}%")
    lignes.append("")
    lignes.append("Liens WAN (/30) et loopbacks (/32) — réserve "
                  f"{plan['reserve_transit']}")
    for l in plan["liens_wan"]:
        lignes.append(f"{l['nom']:<8} {l['reseau']:<18} /30  "
                      f"{l['site_a']}={l['extremite_a']:<13} "
                      f"{l['site_b']}={l['extremite_b']}")
    groupes = [plan["loopbacks"][i:i + 2] for i in range(0, len(plan["loopbacks"]), 2)]
    for i, groupe in enumerate(groupes):
        tete = "Loopbacks        " if i == 0 else " " * 17
        lignes.append(tete + " · ".join(f"{x['site']} {x['reseau']}" for x in groupe))
    return "\n".join(lignes)


def texte_verification(plan: dict) -> str:
    lignes = [f"Vérification du plan VLSM — {plan['entreprise']} · {plan['espace']}"]
    for c in plan["controles"]:
        tete = f"[{'OK' if c['ok'] else 'KO'}] {c['controle']} :"
        lignes.extend(_enrouler(tete, c["detail"]))
    valides = sum(1 for c in plan["controles"] if c["ok"])
    lignes.append(f"Résultat : {valides}/{len(plan['controles'])} contrôles réussis · "
                  f"empreinte {empreinte(plan)[:16]}…")
    return "\n".join(lignes)


def ecrire_csv(plan: dict, chemin: Path) -> None:
    colonnes = ["type", "site", "site_nom", "zone", "besoin_hotes", "reseau", "prefixe",
                "masque", "wildcard", "adresse_reseau", "premiere_utilisable",
                "derniere_utilisable", "diffusion", "passerelle", "capacite", "marge",
                "utilisation_pct", "extremite_a", "extremite_b", "usage"]
    with chemin.open("w", newline="", encoding="utf-8") as flux:
        writer = csv.DictWriter(flux, fieldnames=colonnes)
        writer.writeheader()
        for s in plan["sites"]:
            for z in s["zones"]:
                writer.writerow({
                    "type": "zone_lan", "site": s["code"], "site_nom": s["nom"],
                    "zone": z["zone"], "besoin_hotes": z["besoin_hotes"],
                    "reseau": z["reseau"], "prefixe": z["prefixe"], "masque": z["masque"],
                    "wildcard": z["wildcard"], "adresse_reseau": z["adresse_reseau"],
                    "premiere_utilisable": z["premiere_utilisable"],
                    "derniere_utilisable": z["derniere_utilisable"],
                    "diffusion": z["diffusion"], "passerelle": z["passerelle"],
                    "capacite": z["capacite"], "marge": z["marge"],
                    "utilisation_pct": z["utilisation_pct"], "extremite_a": "",
                    "extremite_b": "", "usage": z["usage"],
                })
        noms = {s["code"]: s["nom"] for s in plan["sites"]}
        for l in plan["liens_wan"]:
            writer.writerow({
                "type": "lien_wan", "site": l["nom"],
                "site_nom": f"{noms[l['site_a']]} ↔ {noms[l['site_b']]}",
                "zone": "WAN", "besoin_hotes": 2, "reseau": l["reseau"],
                "prefixe": l["prefixe"], "masque": l["masque"], "wildcard": l["wildcard"],
                "adresse_reseau": l["adresse_reseau"],
                "premiere_utilisable": l["premiere_utilisable"],
                "derniere_utilisable": l["derniere_utilisable"],
                "diffusion": l["diffusion"], "passerelle": l["passerelle"],
                "capacite": l["capacite"], "marge": l["marge"],
                "utilisation_pct": l["utilisation_pct"],
                "extremite_a": l["extremite_a"], "extremite_b": l["extremite_b"],
                "usage": l["usage"],
            })
        for lb in plan["loopbacks"]:
            writer.writerow({
                "type": "loopback", "site": lb["site"], "site_nom": noms[lb["site"]],
                "zone": "Loopback", "besoin_hotes": 1, "reseau": lb["reseau"],
                "prefixe": lb["prefixe"], "masque": lb["masque"], "wildcard": lb["wildcard"],
                "adresse_reseau": lb["adresse_reseau"],
                "premiere_utilisable": lb["premiere_utilisable"],
                "derniere_utilisable": lb["derniere_utilisable"],
                "diffusion": lb["diffusion"], "passerelle": lb["passerelle"],
                "capacite": lb["capacite"], "marge": 0, "utilisation_pct": 100.0,
                "extremite_a": "", "extremite_b": "", "usage": lb["usage"],
            })


def ecrire_markdown(plan: dict, chemin: Path) -> None:
    syn = plan["synthese"]
    lignes = [
        f"# Plan d’adressage IPv4 VLSM — {plan['entreprise']}",
        "",
        f"Espace privé **{plan['espace']}** · {syn['sites']} sites · "
        f"{syn['zones_lan']} zones LAN · {syn['liens_wan']} liens WAN · "
        f"{syn['loopbacks']} loopbacks. Réserve de transit : **{plan['reserve_transit']}**.",
        "",
        "## Synthèse",
        "",
        "| Site | Nom | Bloc site | Adresses | Besoin | Capacité | Zones |",
        "|---|---|---|---:|---:|---:|---:|",
    ]
    for s in plan["sites"]:
        lignes.append(f"| {s['code']} | {s['nom']} | {s['bloc']} | {s['adresses_bloc']} | "
                      f"{s['besoin_total']} | {s['capacite_totale']} | {s['sous_reseaux']} |")
    lignes += [
        f"| **Total** | | | **{syn['adresses_blocs_sites']}** | **{syn['besoin_hotes']}** | "
        f"**{syn['capacite_hotes']}** | **{syn['zones_lan']}** |",
        "",
        f"Capacité utile : {syn['besoin_hotes']} hôtes demandés pour "
        f"{syn['capacite_hotes']} disponibles ({syn['utilisation_capacite_pct']:.1f} %). "
        f"Espace libre hors blocs sites et réserve de transit : {syn['adresses_libres']} adresses.",
        "",
    ]
    for s in plan["sites"]:
        lignes += [
            f"## {s['nom']} ({s['code']}) — bloc {s['bloc']}",
            "",
            f"VM de validation : `{s['vm']}` ({s['ip_gestion']}). "
            f"Besoin site : {s['besoin_total']} hôtes, capacité : {s['capacite_totale']}.",
            "",
            "| Zone | Besoin | Sous-réseau | Masque | Plage utilisable | Passerelle | Capacité | Util. | Usage |",
            "|---|---:|---|---|---|---|---:|---:|---|",
        ]
        for z in s["zones"]:
            lignes.append(
                f"| {z['zone']} | {z['besoin_hotes']} | {z['reseau']} | {z['masque']} | "
                f"{z['premiere_utilisable']} – {z['derniere_utilisable']} | {z['passerelle']} | "
                f"{z['capacite']} | {z['utilisation_pct']:.1f} % | {z['usage']} |")
        lignes.append("")
    lignes += [
        f"## Liens WAN — réserve {plan['reserve_transit']}",
        "",
        "| Lien | Sous-réseau | Masque | Extrémité A | Extrémité B | Capacité | Usage |",
        "|---|---|---|---|---|---:|---|",
    ]
    for l in plan["liens_wan"]:
        lignes.append(
            f"| {l['nom']} | {l['reseau']} | {l['masque']} | {l['site_a']} = {l['extremite_a']} | "
            f"{l['site_b']} = {l['extremite_b']} | {l['capacite']} | {l['usage']} |")
    lignes += [
        "",
        "## Loopbacks (Router-ID)",
        "",
        "| Site | Adresse | Rôle |",
        "|---|---|---|",
    ]
    for lb in plan["loopbacks"]:
        lignes.append(f"| {lb['site']} | {lb['reseau']} | {lb['usage']} |")
    lignes += ["", "## Contrôles de cohérence", ""]
    for c in plan["controles"]:
        lignes.append(f"- **{c['controle']}** : {c['detail']}")
    lignes += ["", f"Empreinte SHA-256 du plan JSON : `{empreinte(plan)}`.", ""]
    chemin.write_text("\n".join(lignes), encoding="utf-8")


def ecrire_sorties(plan: dict, dossier: Path) -> dict[str, Path]:
    dossier.mkdir(parents=True, exist_ok=True)
    fichiers = {
        "json": dossier / "plan-adressage.json",
        "csv": dossier / "plan-adressage.csv",
        "md": dossier / "plan-adressage.md",
    }
    fichiers["json"].write_text(json.dumps(plan, ensure_ascii=False, indent=2) + "\n",
                                 encoding="utf-8")
    ecrire_csv(plan, fichiers["csv"])
    ecrire_markdown(plan, fichiers["md"])
    return fichiers


def autotests() -> list[tuple[str, bool, str]]:
    resultats: list[tuple[str, bool, str]] = []

    def tester(nom: str, condition: bool, detail: str = "") -> None:
        resultats.append((nom, bool(condition), detail))

    cas = [(900, 22, 1022), (280, 23, 510), (120, 25, 126), (40, 26, 62),
           (20, 27, 30), (14, 28, 14), (15, 27, 30), (2, 30, 2), (1, 30, 2),
           (70000, 15, 131070)]
    ok = all(prefixe_pour_besoin(b) == (p, 1 << (32 - p), c) for b, p, c in cas)
    tester("dimensionnement des zones (10 cas)", ok, "900→/22 … 70000→/15")

    ok = True
    for mauvais in (0, -1, "900", None, True):
        try:
            prefixe_pour_besoin(mauvais)  # type: ignore[arg-type]
            ok = False
        except ErreurPlan:
            pass
    tester("refus des besoins invalides", ok, "0, -1, texte, vide, booléen")

    tailles = [(2016, 21), (864, 22), (464, 23), (272, 23), (1024, 22), (1023, 22)]
    ok = all(taille_bloc_site(s)[1] == att for s, att in tailles)
    tester("arrondi des blocs sites à une puissance de deux", ok, "2016→/21, 864→/22, 464→/23")

    modele = {
        "entreprise": "Test", "espace": "10.0.0.0/16", "reserve_transit": "10.0.16.0/24",
        "sites": [
            {"code": "A", "nom": "Site A", "vm": "vm-a", "ip_gestion": "192.0.2.1",
             "zones": [{"zone": "Utilisateurs", "besoin_hotes": 100, "usage": "test"},
                       {"zone": "Administration", "besoin_hotes": 12, "usage": "test"}]},
            {"code": "B", "nom": "Site B", "vm": "vm-b", "ip_gestion": "192.0.2.2",
             "zones": [{"zone": "Utilisateurs", "besoin_hotes": 40, "usage": "test"}]},
        ],
        "liens_wan": [{"nom": "A-B", "a": "A", "b": "B", "usage": "test"}],
    }
    plan = generer_plan(modele)
    tester("génération d’un plan minimal", plan["sites"][0]["bloc"] == "10.0.0.0/24"
           and plan["sites"][1]["bloc"] == "10.0.1.0/26",
           f"{plan['sites'][0]['bloc']} et {plan['sites'][1]['bloc']}")
    tester("alignement VLSM des zones",
           [z["reseau"] for z in plan["sites"][0]["zones"]] == ["10.0.0.0/25", "10.0.0.128/28"],
           "ordre décroissant, blocs alignés")
    tester("transit : /30 WAN puis /32 loopbacks",
           plan["liens_wan"][0]["reseau"] == "10.0.16.0/30"
           and [l["reseau"] for l in plan["loopbacks"]] == ["10.0.16.4/32", "10.0.16.5/32"],
           "10.0.16.0/30 · 10.0.16.4/32 · 10.0.16.5/32")

    # Plan falsifié : capacité insuffisante et chevauchement doivent être rejetés.
    import copy
    falsifie = copy.deepcopy(plan)
    falsifie["sites"][0]["zones"][0]["capacite"] = 50
    try:
        verifier_plan(falsifie)
        rejete_capacite = False
    except ErreurPlan:
        rejete_capacite = True
    tester("refus d’une zone sous-dimensionnée", rejete_capacite)

    falsifie = copy.deepcopy(plan)
    falsifie["sites"][1]["zones"][0]["reseau"] = "10.0.0.0/25"
    falsifie["sites"][1]["zones"][0].update(decrire_reseau(ipaddress.ip_network("10.0.0.0/25")))
    try:
        verifier_plan(falsifie)
        rejete_chevauchement = False
    except ErreurPlan:
        rejete_chevauchement = True
    tester("refus d’un chevauchement de sous-réseaux", rejete_chevauchement)

    trop_grand = copy.deepcopy(modele)
    trop_grand["sites"][0]["zones"][0]["besoin_hotes"] = 60000
    trop_grand["sites"][1]["zones"][0]["besoin_hotes"] = 60000
    try:
        generer_plan(trop_grand)
        rejete_espace = False
    except ErreurPlan:
        rejete_espace = True
    tester("refus d’un besoin supérieur à l’espace", rejete_espace)

    falsifie = copy.deepcopy(plan)
    falsifie["sites"][0]["zones"][0]["passerelle"] = "10.0.0.254"
    try:
        verifier_plan(falsifie)
        rejete_passerelle = False
    except ErreurPlan:
        rejete_passerelle = True
    tester("refus d’une passerelle hors plage", rejete_passerelle)

    return resultats


def commande_generer(options: argparse.Namespace) -> int:
    entree = json.loads(Path(options.entree).read_text(encoding="utf-8"))
    plan = generer_plan(entree)
    fichiers = ecrire_sorties(plan, Path(options.sortie_dir))
    print(texte_synthese(plan))
    print()
    print(f"Écrit : {fichiers['json']} · {fichiers['csv']} · {fichiers['md']}")
    return 0


def commande_verifier(options: argparse.Namespace) -> int:
    plan = json.loads(Path(options.plan).read_text(encoding="utf-8"))
    try:
        controles = verifier_plan(plan)
    except ErreurPlan as exc:
        print(f"KO : {exc}", file=sys.stderr)
        return 1
    plan["controles"] = controles
    print(texte_verification(plan))
    return 0


def commande_afficher(options: argparse.Namespace) -> int:
    plan = json.loads(Path(options.plan).read_text(encoding="utf-8"))
    if options.vue == "tableau":
        print(texte_tableau(plan))
    elif options.vue == "verification":
        print(texte_verification(plan))
    else:
        print(texte_synthese(plan))
    return 0


def commande_autotest(_: argparse.Namespace) -> int:
    resultats = autotests()
    for nom, ok, detail in resultats:
        print(f"[{'OK' if ok else 'KO'}] {nom}" + (f" — {detail}" if detail else ""))
    reussis = sum(1 for _, ok, _ in resultats if ok)
    print(f"\nRésultat : {reussis}/{len(resultats)} tests réussis")
    return 0 if reussis == len(resultats) else 1


def main(argv: list[str] | None = None) -> int:
    analyseur = argparse.ArgumentParser(description=__doc__)
    sous = analyseur.add_subparsers(dest="commande", required=True)
    gen = sous.add_parser("generer", help="génère le plan JSON, CSV et Markdown")
    gen.add_argument("--entree", default="configs/besoins-vlsm.json")
    gen.add_argument("--sortie-dir", default="configs")
    gen.set_defaults(fonction=commande_generer)

    ver = sous.add_parser("verifier", help="recalcule et contrôle un plan JSON")
    ver.add_argument("--plan", default="configs/plan-adressage.json")
    ver.set_defaults(fonction=commande_verifier)

    aff = sous.add_parser("afficher", help="affiche le plan en texte pour la console")
    aff.add_argument("--plan", default="configs/plan-adressage.json")
    aff.add_argument("--vue", choices=["synthese", "tableau", "verification"],
                     default="synthese")
    aff.set_defaults(fonction=commande_afficher)

    auto = sous.add_parser("autotest", help="lance les tests unitaires et négatifs")
    auto.set_defaults(fonction=commande_autotest)

    options = analyseur.parse_args(argv)
    try:
        return options.fonction(options)
    except (ErreurPlan, OSError, json.JSONDecodeError, KeyError) as exc:
        print(f"Erreur : {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
