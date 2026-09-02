# Concevoir un plan d’adressage IPv4 avec VLSM pour une entreprise de 4 sites

## Objectif

Concevoir le plan d’adressage IPv4 VLSM du **Groupe Meridian**, une entreprise
fictive de 4 sites (Paris, Lyon, Bordeaux, Lille) répartie dans l’espace privé
`10.120.0.0/16` : 19 zones LAN dimensionnées au plus juste, 4 liens WAN en `/30`
et 4 loopbacks `/32` dans une réserve de transit commune. Le plan est produit par
un outil reproductible (`scripts/vlsm.py`) qui refuse les plans invalides, puis
**réellement déployé et vérifié sur les 4 VM Linux** `lab-linux-01` à
`lab-linux-04` : chaque VM porte son bloc sur des interfaces `dummy`, des
routes résumées entre sites, et la connectivité croisée est prouvée par ping
avec test de panne et retour à la normale.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | VMware Workstation 17, réseau `vmnet8` `192.168.99.0/24` |
| VM de validation | `lab-linux-01` `.11` (PAR), `lab-linux-02` `.12` (LYO), `lab-linux-03` `.13` (BOD), `lab-linux-04` `.14` (LIL) |
| Systèmes | Ubuntu 22.04.5 LTS — noyau `5.15.0-208-generic` sur `.11–.13`, `5.15.0-203-generic` sur `.14` |
| Outils | Python 3 (bibliothèque standard), `iproute2`, `iputils-ping`, Bash ; aucun `jq` ni `ipcalc` requis |
| Espace d’adressage | `10.120.0.0/16` — blocs sites contigus `10.120.0.0/21` à `10.120.14.0/23`, réserve de transit `10.120.16.0/24` |
| Volume | 4 sites · 19 zones LAN · 4 liens WAN `/30` · 4 loopbacks `/32` · 27 sous-réseaux |
| Transport réel | Underlay d’administration `192.168.99.0/24` (`ens33`) ; `ip_forward=1`, `rp_filter=2` (loose) sur les 4 VM |
| Prérequis conservés | `ens33`, `wg0` (`10.10.0.x/24`), `veth-site`, netplan, `realmd`/`SSSD` et services existants inchangés |
| Accès | SSH par clé `ed25519`, compte `test`, `sudo` non interactif ; dépôt/exécution par `bin/vmexec.py`, captures par `bin/vmshot.py` |

## Architecture

![Architecture VLSM du Groupe Meridian sur 4 sites](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg).

```
                     Réserve de transit 10.120.16.0/24
     PAR 10.120.0.0/21 ──/30── LYO 10.120.8.0/22
       │  (6 zones)      │      (5 zones)
       │                 └──/30── BOD 10.120.12.0/23
       ├──/30── BOD              (4 zones)
       └──/30── LIL 10.120.14.0/23 (4 zones)
```

- **PAR (Siège Paris, `lab-linux-01`)** — bloc `10.120.0.0/21` (2048 adr.),
  6 zones : Utilisateurs `/22`, Voix `/23`, Wi-Fi `/24`, Serveurs `/25`,
  Administration `/26`, DMZ `/27`.
- **LYO (Agence Lyon, `lab-linux-02`)** — bloc `10.120.8.0/22` (1024 adr.),
  5 zones : Utilisateurs `/23`, Voix `/25`, Wi-Fi `/25`, Serveurs locaux `/26`,
  Administration `/27`.
- **BOD (Agence Bordeaux, `lab-linux-03`)** — bloc `10.120.12.0/23` (512 adr.),
  4 zones : Utilisateurs `/24`, Voix `/25`, Wi-Fi `/26`, Administration `/28`.
- **LIL (Agence Lille, `lab-linux-04`)** — bloc `10.120.14.0/23` (512 adr.),
  4 zones : Utilisateurs `/25`, Voix `/26`, Wi-Fi `/26`, Administration `/28`.
- **WAN `/30`** : PAR‑LYO `10.120.16.0/30`, PAR‑BOD `10.120.16.4/30`,
  PAR‑LIL `10.120.16.8/30`, LYO‑BOD `10.120.16.12/30`.
- **Loopbacks `/32`** : PAR `.16`, LYO `.17`, BOD `.18`, LIL `.19`.

Chaque zone est matérialisée sur sa VM par une interface `dummy` portant
l’adresse de passerelle (`vlsm-<site>-<zone>`), chaque lien WAN par une
interface `dummy` portant l’extrémité locale du `/30` (`vlsm-<site>-w-<pair>`),
et le loopback par `vlsm-<site>-lo`. Les routes vers les autres sites sont
résumées par bloc, complétées par les `/32` des loopbacks distants et des
extrémités WAN distantes, le tout **via l’IP de gestion du site pair sur
`ens33`**.

## Étapes clés

1. **Expression du besoin** — [`configs/besoins-vlsm.json`](configs/besoins-vlsm.json) :
   pour chaque site, zones, besoins en hôtes et usages ; 4 liens WAN et leurs
   extrémités.
2. **Moteur VLSM reproductible** — [`scripts/vlsm.py`](scripts/vlsm.py) :
   dimensionnement de chaque zone à la puissance de deux supérieure, tri
   décroissant, blocs sites alignés sur une puissance de deux, réserve de
   transit `/30` puis `/32`, contrôles bloquants (chevauchements, capacité,
   marge, alignement, `/30` WAN). 10 autotests et 9 contrôles passent ; exports
   [`configs/plan-adressage.json`](configs/plan-adressage.json),
   [`.csv`](configs/plan-adressage.csv) et [`.md`](configs/plan-adressage.md).
3. **Préparation des VM** — [`scripts/00-preparer-vms.sh`](scripts/00-preparer-vms.sh)
   dépose `vlsm.py`, les besoins et le plan dans `/tmp/vlsm/` sur les 4 VM et
   compare l’empreinte SHA‑256 du plan (`9eb42b2e…`).
4. **Inventaire** — [`scripts/01-inventaire.sh`](scripts/01-inventaire.sh) sur
   les 4 VM : adresses, `ip_forward=1`, `rp_filter=2`, aucune interface
   `vlsm-*` ni route `10.120.*` préexistante.
5. **Reproduction et refus** — [`scripts/02-reproduire-plan.sh`](scripts/02-reproduire-plan.sh)
   régénère le plan sur `lab-linux-01` à partir des besoins : fichier JSON
   identique bit à bit ; [`scripts/03-refuser-plan-invalide.sh`](scripts/03-refuser-plan-invalide.sh)
   vérifie qu’un plan valide est accepté (code 0) et que 3 plans invalides sont
   refusés (codes 1).
6. **Déploiement par site** — [`scripts/04-deployer-site.sh`](scripts/04-deployer-site.sh)
   crée les interfaces `dummy` des zones, des liens WAN et du loopback, puis
   installe les routes résumées et `/32` via l’IP de gestion des sites distants.
7. **Vérification croisée** — [`scripts/05-verifier-site.sh`](scripts/05-verifier-site.sh)
   contrôle le chemin choisi (`ip route get`), ping toutes les passerelles de
   zones, tous les loopbacks et les extrémités WAN des sites distants, avec une
   preuve brute de ping.
8. **Panne et retour** — [`scripts/06-tester-panne.sh`](scripts/06-tester-panne.sh)
   retire la route `10.120.8.0/22` sur PAR, constate 100 % de perte vers LYO,
   puis la remet et retrouve 0 % de perte.
9. **Nettoyage** — [`scripts/07-nettoyer-site.sh`](scripts/07-nettoyer-site.sh)
   supprime toutes les interfaces `vlsm-*`, les routes `10.120.*` et `/tmp/vlsm`.
   Captures et schéma sont produits à partir de l’état réel des VM.

## Résultat prouvé

| Capture | Ce qu’elle montre |
|---|---|
| ![plan VLSM](screenshots/01-plan-vlsm.png) | Synthèse du plan (4 sites, 19 zones, 2862 hôtes demandés / 3578 disponibles, 80,0 %, 93,4 % d’espace libre) et les 9 contrôles OK avec l’empreinte `5cef690e…` |
| ![tableau d’adressage](screenshots/02-tableau-adressage.png) | Tableau complet : 19 zones LAN avec réseau, masque, plage, passerelle, besoin/capacité, puis les 4 liens WAN `/30` et les 4 loopbacks `/32` |
| ![déploiement PAR](screenshots/03-deploiement-par.png) | `lab-linux-01` : interfaces `vlsm-par-*` (6 zones, 3 WAN, loopback) et routes `10.120.*` réellement présentes dans la table |
| ![déploiement LYO](screenshots/04-deploiement-lyo.png) | `lab-linux-02` : 5 zones, 2 WAN, loopback et routes vers PAR/BOD/LIL |
| ![déploiement BOD](screenshots/05-deploiement-bod.png) | `lab-linux-03` : 4 zones, 2 WAN, loopback et routes vers PAR/LYO/LIL |
| ![déploiement LIL](screenshots/06-deploiement-lil.png) | `lab-linux-04` : 4 zones, 1 WAN, loopback et routes vers PAR/LYO/BOD |
| ![matrice de pings](screenshots/07-matrice-pings.png) | Vérification sur PAR : chemins `via 192.168.99.12/.13/.14`, 19/19 passerelles de zones, 4/4 loopbacks, 3/3 liens WAN, 26/26 pings réussis et ping brut PAR → LYO à 0 % de perte |
| ![panne et retour](screenshots/08-panne-et-retour.png) | Route présente et 0 % de perte, route supprimée → chemin résiduel `.2` et 100 % de perte, route restaurée → 0 % de perte |
| ![refus plan invalide](screenshots/09-refus-plan-invalide.png) | Plan valide accepté (code 0) ; zone sous-dimensionnée, chevauchement et lien WAN en `/29` refusés (codes 1) |

Résultats mesurés sur les 4 VM :

| Site | VM | Vérification | Pings réussis |
|---|---|---|---|
| PAR | `lab-linux-01` | `logs/05-verification-lab-linux-01.log` | 26/26 (19 zones, 4 loopbacks, 3 WAN) |
| LYO | `lab-linux-02` | `logs/05-verification-lab-linux-02.log` | 25/25 |
| BOD | `lab-linux-03` | `logs/05-verification-lab-linux-03.log` | 25/25 |
| LIL | `lab-linux-04` | `logs/05-verification-lab-linux-04.log` | 24/24 |
| **Total** | | **100 pings croisés, 0 % de perte** | **100/100** |

Journaux bruts (horodatés, publiés tels quels) :

- [`logs/00-preparation-vms.txt`](logs/00-preparation-vms.txt) — dépôt de
  l’outil, des besoins et du plan sur les 4 VM + empreinte SHA‑256 identique.
- [`logs/01-inventaire-lab-linux-01.log`](logs/01-inventaire-lab-linux-01.log),
  [`.02`](logs/01-inventaire-lab-linux-02.log),
  [`.03`](logs/01-inventaire-lab-linux-03.log),
  [`.04`](logs/01-inventaire-lab-linux-04.log) — état initial.
- [`logs/02-reproduction-plan-lab-linux-01.log`](logs/02-reproduction-plan-lab-linux-01.log)
  — 10/10 autotests, régénération identique au plan de référence.
- [`logs/03-refus-plans-invalides-lab-linux-01.log`](logs/03-refus-plans-invalides-lab-linux-01.log)
  — 3 refus attendus.
- [`logs/04-deploiement-lab-linux-01.log`](logs/04-deploiement-lab-linux-01.log)
  à [`04-deploiement-lab-linux-04.log`](logs/04-deploiement-lab-linux-04.log)
  — interfaces et routes posées par site (10, 8, 7 et 6 interfaces ; 9, 8, 8 et
  7 routes).
- [`logs/05-verification-lab-linux-01.log`](logs/05-verification-lab-linux-01.log)
  à [`05-verification-lab-linux-04.log`](logs/05-verification-lab-linux-04.log)
  — chemins, pings croisés et preuve brute.
- [`logs/06-panne-et-retour-lab-linux-01.log`](logs/06-panne-et-retour-lab-linux-01.log)
  — panne ciblée PAR → LYO puis rétablissement.
- [`logs/07-nettoyage-lab-linux-01.log`](logs/07-nettoyage-lab-linux-01.log)
  à [`07-nettoyage-lab-linux-04.log`](logs/07-nettoyage-lab-linux-04.log) —
  retrait de 31 interfaces et 32 routes au total ; contrôle final à 0.

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| Sortie plus large que la console VMware (98 colonnes) et coupée en bas (36 lignes visibles) | Le tableau d’adressage et les vérifications dépassaient l’écran ; `ip route get` ajoutait une ligne `cache` | Colonnes resserrées (93 colonnes max), textes de vérification repliés à 96 colonnes, `ip route get` tronqué à une ligne, `ping -q` ; les scripts d’affichage commencent par deux lignes vides et les captures longues sont prises séparément |
| Les routes connectées des `dummy` WAN `/30` attiraient le trafic vers le pair sur le lien local | Une interface `dummy` portant `10.120.16.1/30` crée une route connectée `/30` plus spécifique que toute route résumée | Ajout des routes `/32` des extrémités WAN distantes via l’IP de gestion du site pair sur `ens33` : le préfixe le plus long force le passage par l’underlay |
| Le retour des pings à source `10.120.*` aurait pu être filtré | `rp_filter` strict (`1`) rejette une source qui n’est pas la route de retour de l’interface d’entrée | Inventaire préalable : `rp_filter=2` (loose) et `ip_forward=1` déjà présents sur les 4 VM ; aucune modification du noyau nécessaire |
| Pas de `jq` ni d’`ipcalc` sur les VM | Les postes n’ont que Python 3 et `iproute2` | `vlsm.py` et les scripts d’affichage en Python 3 standard uniquement, sans dépendance externe |
| Le déploiement devait être réversible sans toucher aux acquis | Les VM portent déjà `wg0`, `veth-site`, netplan et l’intégration AD | Nettoyage préalable ciblé sur `vlsm-*` et `10.120.*` uniquement dans le script 04, puis retrait complet dans le script 07 avec contrôle final à 0 et vérification de `wg0`/`veth-site` |

## Durée et publication

- Déroulé : expression du besoin, outil VLSM, préparation et inventaire des VM,
  reproduction et refus, déploiement, vérifications croisées, panne et retour,
  nettoyage, schéma, README et audit.
- Date de publication : 20 décembre 2026.
- Auteur : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- Suite possible : appliquer le plan dans un lab routé réel (pfSense/OPNsense ou
  routeurs virtuels), automatiser l’adressage par Ansible, ajouter DHCP/DNS par
  site et un plan IPv6 miroir.
