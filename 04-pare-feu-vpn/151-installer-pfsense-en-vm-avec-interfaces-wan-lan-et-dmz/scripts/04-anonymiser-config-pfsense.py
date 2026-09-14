#!/usr/bin/env python3
"""Extrait d'une configuration pfSense les seuls champs publiables.

Lit le fichier /conf/config.xml sur l'entrée standard et écrit un XML réduit :
système (identité, DNS, fuseau, SSH), interfaces WAN/LAN/DMZ, NAT sortant et
règles de filtrage. Aucun compte, mot de passe, certificat ni clé n'est recopié.

  ssh admin@... cat /conf/config.xml | python3 03-anonymiser-config-pfsense.py
"""
import sys
import xml.etree.ElementTree as ET


def texte(parent, balise, defaut=""):
    if parent is None:
        return defaut
    noeud = parent.find(balise)
    return (noeud.text or "").strip() if noeud is not None else defaut


def present(parent, balise):
    return parent is not None and parent.find(balise) is not None


def main() -> int:
    racine = ET.fromstring(sys.stdin.buffer.read())
    sortie = ET.Element("pfsense-extrait", {"source": "/conf/config.xml", "anonymise": "oui"})
    ET.SubElement(sortie, "version").text = texte(racine, "version")

    system = racine.find("system")
    sys_out = ET.SubElement(sortie, "system")
    ET.SubElement(sys_out, "hostname").text = texte(system, "hostname")
    ET.SubElement(sys_out, "domain").text = texte(system, "domain")
    ET.SubElement(sys_out, "timezone").text = texte(system, "timezone")
    ET.SubElement(sys_out, "timeservers").text = texte(system, "timeservers")
    ET.SubElement(sys_out, "dnsallowoverride").text = "oui" if present(system, "dnsallowoverride") else "non"
    ET.SubElement(sys_out, "ssh").text = texte(system, "ssh") or ("present" if present(system, "ssh") else "absent")
    for serveur in system.findall("dnsserver") if system is not None else []:
        ET.SubElement(sys_out, "dnsserver").text = (serveur.text or "").strip()

    interfaces = racine.find("interfaces")
    if_out = ET.SubElement(sortie, "interfaces")
    for nom in ("wan", "lan", "opt1"):
        bloc = interfaces.find(nom) if interfaces is not None else None
        if bloc is None:
            continue
        attrs = {
            "nom": nom,
            "descr": texte(bloc, "descr"),
            "if": texte(bloc, "if"),
            "enable": "oui" if present(bloc, "enable") else "non",
        }
        ip = texte(bloc, "ipaddr")
        if ip:
            attrs["ipaddr"] = ip
            attrs["subnet"] = texte(bloc, "subnet")
        if not ip or ip == "dhcp":
            attrs["ipaddr"] = ip or "dhcp"
        if present(bloc, "blockpriv"):
            attrs["blockpriv"] = "oui"
        if present(bloc, "blockbogons"):
            attrs["blockbogons"] = "oui"
        ET.SubElement(if_out, "interface", attrs)

    nat = racine.find("nat")
    nat_out = ET.SubElement(sortie, "nat")
    outbound = nat.find("outbound") if nat is not None else None
    ET.SubElement(nat_out, "outbound", {"mode": (outbound.attrib.get("mode", "automatic") if outbound is not None else "automatic")})

    filtre = racine.find("filter")
    if_out = ET.SubElement(sortie, "filter")
    for regle in filtre.findall("rule") if filtre is not None else []:
        attrs = {}
        for cle in ("type", "interface", "ipprotocol", "protocol", "descr"):
            if regle.find(cle) is not None:
                attrs[cle] = texte(regle, cle)
        if attrs:
            regle_out = ET.SubElement(if_out, "rule", attrs)
            for cote in ("source", "destination"):
                bloc = regle.find(cote)
                if bloc is None:
                    continue
                cote_out = ET.SubElement(regle_out, cote)
                for enfant in bloc:
                    ET.SubElement(cote_out, enfant.tag).text = (enfant.text or "").strip()
                    for cle, valeur in enfant.attrib.items():
                        cote_out[-1].set(cle, valeur)

    ET.indent(sortie, space="  ")
    print('<?xml version="1.0" encoding="UTF-8"?>')
    print(ET.tostring(sortie, encoding="unicode"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
