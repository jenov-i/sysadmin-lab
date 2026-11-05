# Labs réseau : OSPF, ACL et VPN IPSec

## Objectif

Consolider la commutation, le routage, le filtrage et les tunnels site-à-site par une série de travaux pratiques Cisco : VLAN, VTP, EtherChannel, routage inter-VLAN, STP, routage statique et dynamique (RIP, EIGRP, OSPF), ACL, NAT/PAT et WAN. Le portfolio mentionne aussi PNetLab, Packet Tracer et des tunnels IPSec site-à-site.

## Environnement

| Élément | Détail |
|---|---|
| Support | `CCNA LAB.pdf` — 114 pages de travaux pratiques Cisco |
| Outils | Cisco Packet Tracer et/ou PNetLab selon le portfolio |
| Adressage | Exemples VLAN : `192.168.10.0/27`, `192.168.20.0/26`, `192.168.30.0/27`, `192.168.40.0/28` |
| Thèmes | VLAN, VTP, EtherChannel (LACP/PAgP), IVR/ROAS, STP, routage statique/par défaut, RIP, EIGRP, OSPF, ACL, NAT/PAT, WAN, OSPFv3 |
| Contexte complémentaire | `Interconnexion de deux sites distants (VPN) sécurisés avec pfSense.pdf` (VPN IPsec, pfSense, AD) |

## Architecture

```
Switches d’accès (VLAN 10/20/30/40)
   │ trunks 802.1Q · EtherChannel LACP/PAgP · STP
   ▼
Commutation inter-VLAN (IVR / Router-on-a-stick)
   │
   ▼
Routeurs : routage statique / RIP / EIGRP / OSPF (aires)
   ├── ACL : filtrage des flux (implicit deny)
   ├── NAT/PAT : translation des adresses privées
   └── WAN / OSPFv3 : interconnexion et IPv6
Tunnel site-à-site IPsec : abordé via pfSense dans le document complémentaire
```

## Étapes clés

1. **VLAN et adressage** — découpage en VLAN par service (sales, marketing, finance, IT), plages IP et affectation des ports.
2. **VTP et trunks** — domaine VTP, liens trunk 802.1Q entre commutateurs.
3. **EtherChannel** — agrégation de liens LACP (802.3ad) ou PAgP entre commutateurs et trunk.
4. **Routage inter-VLAN** — IVR et Router-on-a-stick, passerelles par VLAN, tests de ping.
5. **STP** — élection du root bridge (priorité, adresse MAC) et convergence.
6. **Routage** — routage statique et par défaut, puis dynamique avec RIP, EIGRP et OSPF (voisinages, bases, tables).
7. **ACL et NAT** — ACL standard/étendue, ACL+NAT/PAT, tâches de translation et de filtrage.
8. **WAN et OSPFv3** — interconnexions WAN, scénarios multi-protocoles et OSPFv3 pour IPv6.

## Résultat prouvé

Le support de 114 pages déroule les tâches pas à pas avec les configurations Cisco attendues et des vérifications (tables de routage, voisinages OSPF, ACL, NAT). Le portfolio indique des topologies fonctionnelles documentées avec captures et vérifications de convergence. **Écarts signalés** : le PDF `CCNA LAB` couvre VLAN, STP, routage, ACL et NAT mais ne documente pas explicitement PNetLab ni les tunnels IPSec ; le document complémentaire pfSense traite du VPN IPsec entre deux sites. La fiche ne prétend pas que le PDF couvre ces points.

Traçabilité détaillée : [rapport/audit.md](rapport/audit.md) et
[logs/00-source.txt](logs/00-source.txt).

## Problèmes rencontrés

- **Élection STP** — priorité et adresse MAC du root bridge à contrôler.
- **Trunks/VLAN** — incohérence de VLAN natif ou de trunk, VLAN manquant.
- **OSPF** — aires, réseau annoncé et voisinages adjacents à vérifier.
- **ACL** — règle implicite de refus final et ordre des règles.
- **NAT** — ordre des translations et désignation inside/outside des interfaces.

## Durée et publication

Fiche publiée le **22 décembre 2026** dans `sysadmin-lab`, catégorie
*Projets personnels & académiques* (`21-projets-personnels`). Elle reprend le projet
« Labs réseau — OSPF, ACL & VPN IPSec » de la section « Hors lab » du portfolio. La durée d’exécution n’est pas documentée dans les sources ; aucune durée n’est donc avancée.
