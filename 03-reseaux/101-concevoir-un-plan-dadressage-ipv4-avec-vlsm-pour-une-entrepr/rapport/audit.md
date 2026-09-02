# Rapport d’audit — Concevoir un plan d’adressage IPv4 avec VLSM pour une entreprise de 4 sites

Projet `03-101` · parc VMware `lab-linux-01` à `lab-linux-04`
(192.168.99.11–.14) · 20 décembre 2026

## Fiche 1 — Contexte et besoin

Une entreprise de 4 sites, le **Groupe Meridian** (siège Paris, agences Lyon,
Bordeaux et Lille), doit disposer d’un plan d’adressage IPv4 unique dans
l’espace privé `10.120.0.0/16`. Chaque site héberge plusieurs zones séparées
(postes utilisateurs, téléphonie IP, Wi‑Fi, serveurs locaux, administration,
éventuellement DMZ) dont les tailles varient fortement ; un découpage naïf en
`/24` uniformes gaspillerait l’espace ou ne couvrirait pas les plus grandes
zones. Le besoin est de **dimensionner chaque zone au plus juste avec VLSM**,
d’attribuer à chaque site un bloc contigu et résumable, de prévoir les liens
WAN en `/30` et des loopbacks `/32` dans une réserve de transit commune, puis
de **prouver que ce plan est calculable, contrôlable et déployable** sur les
4 VM Linux du laboratoire sans perturber l’existant.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Entreprise | Groupe Meridian — 4 sites : PAR (Siège Paris), LYO (Agence Lyon), BOD (Agence Bordeaux), LIL (Agence Lille) |
| Espace d’adressage | `10.120.0.0/16` (65 536 adresses), privé RFC 1918 |
| Réserve de transit | `10.120.16.0/24` : 4 liens WAN `/30` + 4 loopbacks `/32` |
| Zones LAN | 19 : 6 à Paris, 5 à Lyon, 4 à Bordeaux, 4 à Lille |
| VMs de validation | `lab-linux-01` `.11` → PAR, `lab-linux-02` `.12` → LYO, `lab-linux-03` `.13` → BOD, `lab-linux-04` `.14` → LIL |
| Systèmes | Ubuntu 22.04.5 LTS — noyaux `5.15.0-208-generic` (`.11–.13`) et `5.15.0-203-generic` (`.14`) |
| Outils | Python 3 standard, `iproute2`, `iputils-ping`, Bash, `bash -n` |
| Transport réel | Underlay d’administration `192.168.99.0/24` sur `ens33` (VMware `vmnet8`) |
| Livrables | Tableau d’adressage (`configs/plan-adressage.*`), schéma (`schemas/architecture.*`), outil VLSM (`scripts/vlsm.py`), scripts 00 à 07 |
| Hors périmètre | Configuration DHCP/DNS par zone, routage dynamique (OSPF/BGP), vraie topologie routeur physique, IPv6 |
| Existant préservé | `ens33`, `wg0` (`10.10.0.x/24`), `veth-site`, netplan, `realmd`/`SSSD`, Bind9/dnsmasq |

## Fiche 3 — Prérequis vérifiés

Inventaire exécuté sur les 4 VM avant tout déploiement
(`logs/01-inventaire-lab-linux-0X.log`) :

1. Chaque VM répond en SSH par clé (`test`, `sudo` non interactif) et possède
   une adresse d’administration unique sur `ens33` : `.11`, `.12`, `.13`, `.14`
   en `/24`.
2. `ip_forward=1` sur les 4 VM ; `rp_filter=2` (mode loose) sur les 4 VM : une
   source `10.120.*` reçue par `ens33` n’est pas rejetée par le contrôle de
   route inverse, ce qui permet de tester le plan sans modifier le noyau.
3. Aucune interface `vlsm-*` n’existe et aucune route `10.120.0.0/16` n’est
   présente (compteur à `0`).
4. Les acquis des projets précédents sont visibles et restent en place :
   `ens33` (192.168.99.11–.14), `wg0` (`10.10.0.1/24` à `10.10.0.4/24`),
   `veth-site` (`10.10.1.1/24` à `10.10.4.1/24` selon les VM), `docker0` et
   réseau Docker sur `.11`.
5. `python3`, `ip` et `ping` sont disponibles ; `jq` et `ipcalc` ne le sont pas,
   d’où un outil et des scripts en Python 3 de bibliothèque standard.
6. Les horloges diffèrent légèrement de fuseau (`+01:00` sur `.11/.12`, UTC sur
   `.13/.14`), sans effet sur l’adressage ; les journaux bruts conservent ces
   horodatages réels.

## Fiche 4 — Architecture et flux

```
                         Réserve de transit 10.120.16.0/24
      ┌──────────────────────────────┐
      │  10.120.16.0/30  PAR-LYO     │  10.120.16.4/30  PAR-BOD
      │  10.120.16.8/30  PAR-LIL     │  10.120.16.12/30 LYO-BOD
      │  /32 router-id : .16 PAR · .17 LYO · .18 BOD · .19 LIL │
      └──────────────────────────────┘
   PAR ──/30── LYO          PAR ──/30── BOD
    │                         │
    └──/30── LIL              └── LYO ──/30── BOD
```

- **Plan logique** : chaque site reçoit un bloc contigu aligné sur une
  puissance de deux (`/21`, `/22`, `/23`, `/23`), résumable en une seule route.
  Dans chaque bloc, les zones sont placées par VLSM de la plus grande à la plus
  petite ; la passerelle de chaque zone est la première adresse utilisable
  (`.1` du sous-réseau).
- **Transit** : `10.120.16.0/24` est réservé aux interconnexions de site. Les
  liens point à point sont découpés en `/30` (2 adresses utiles), les
  identifiants de routeur en `/32` à partir de `.16`.
- **Déploiement de validation** : chaque VM porte son propre bloc et son
  extrémité locale des liens WAN sur des interfaces `dummy` (`vlsm-<site>-*`).
  Les routes vers les autres sites sont résumées par bloc, complétées par les
  `/32` des loopbacks distants et des extrémités WAN distantes, avec pour
  passerelle l’IP de gestion `192.168.99.x` du site pair sur `ens33`. Le trafic
  inter-sites réel circule donc sur l’underlay `192.168.99.0/24`, tandis que
  l’adressage `10.120.0.0/16` est bien celui du plan.

## Fiche 5 — Méthode de calcul VLSM

L’outil [`scripts/vlsm.py`](scripts/vlsm.py) implémente les règles suivantes :

1. **Dimensionnement d’une zone** : le plus petit préfixe dont la capacité
   utile (`2^n − 2`) couvre le besoin en hôtes. Exemples : 900 → `/22`
   (1022 hôtes), 280 → `/23` (510), 120 → `/25` (126), 20 → `/27` (30),
   10 → `/28` (14).
2. **Bloc site** : somme des tailles de sous-réseaux allouées aux zones, puis
   arrondi à la puissance de deux immédiatement supérieure. PAR : 2016 adresses
   → bloc de 2048 (`/21`) ; LYO : 864 → 1024 (`/22`) ; BOD : 464 → 512 (`/23`) ;
   LIL : 272 → 512 (`/23`).
3. **Placement VLSM** : zones triées par besoin décroissant, chaque
   sous-réseau étant aligné sur sa taille et placé dans le bloc du site ; les
   blocs sites sont placés consécutivement à partir de `10.120.0.0`, après
   vérification que `10.120.16.0/24` reste libre pour le transit.
4. **Transit** : liens WAN `/30` placés consécutivement à partir de
   `10.120.16.0`, puis loopbacks `/32` à partir de `10.120.16.16`.
5. **Contrôles bloquants** : espace racine, blocs sites disjoints, zones dans
   leur site, marge minimale, liens WAN en `/30`, loopbacks `/32`, absence de
   chevauchement sur les 27 sous-réseaux, capacité suffisante, espace libre
   cohérent. Le mot « chevauchement » de deux sous-réseaux, un besoin supérieur
   à la capacité, un besoin non numérique ou négatif, une passerelle hors plage
   ou un lien WAN qui n’est pas en `/30` entraînent un refus (code 1).
6. **Autotests et empreinte** : 10 cas d’autotest couvrent dimensionnement,
   refus, arrondi des blocs, plan minimal, alignement, transit, sous-dimension,
   chevauchement, capacité et passerelle. Une empreinte SHA‑256 du contenu
   normalisé du plan (`5cef690ef7fa9385a95558e60c2fbf80c5684ac5faf3406fb6f81e3cf383853d`)
   identifie le plan indépendamment de la mise en forme JSON.

## Fiche 6 — Plan d’adressage complet

### Synthèse

| Site | Nom | Bloc site | Adresses | Besoin | Capacité | Zones |
|---|---|---|---:|---:|---:|---:|
| PAR | Siège Paris | `10.120.0.0/21` | 2048 | 1560 | 2004 | 6 |
| LYO | Agence Lyon | `10.120.8.0/22` | 1024 | 690 | 854 | 5 |
| BOD | Agence Bordeaux | `10.120.12.0/23` | 512 | 402 | 456 | 4 |
| LIL | Agence Lille | `10.120.14.0/23` | 512 | 210 | 264 | 4 |
| **Total** | | | **4096** | **2862** | **3578** | **19** |

Capacité utile : **2862 hôtes demandés pour 3578 disponibles (80,0 %)**.
Espace libre : **61 184 adresses** hors blocs sites (4096) et réserve de
transit (256), soit **93,4 % de `10.120.0.0/16`** ; les blocs sites contiennent
en outre 480 adresses non consommées par les zones, disponibles pour extension.
La marge minimale est de 2 adresses (BOD Wi‑Fi, 60 hôtes pour 62).

### PAR — Siège Paris — `10.120.0.0/21` (`lab-linux-01`, 192.168.99.11)

| Zone | Besoin | Sous-réseau | Masque | Plage utilisable | Passerelle | Cap. | Util. |
|---|---:|---|---|---|---|---:|---:|
| Utilisateurs | 900 | `10.120.0.0/22` | 255.255.252.0 | 10.120.0.1 – 10.120.3.254 | 10.120.0.1 | 1022 | 88,1 % |
| Voix | 280 | `10.120.4.0/23` | 255.255.254.0 | 10.120.4.1 – 10.120.5.254 | 10.120.4.1 | 510 | 54,9 % |
| Wi‑Fi | 200 | `10.120.6.0/24` | 255.255.255.0 | 10.120.6.1 – 10.120.6.254 | 10.120.6.1 | 254 | 78,7 % |
| Serveurs | 120 | `10.120.7.0/25` | 255.255.255.128 | 10.120.7.1 – 10.120.7.126 | 10.120.7.1 | 126 | 95,2 % |
| Administration | 40 | `10.120.7.128/26` | 255.255.255.192 | 10.120.7.129 – 10.120.7.190 | 10.120.7.129 | 62 | 64,5 % |
| DMZ | 20 | `10.120.7.192/27` | 255.255.255.224 | 10.120.7.193 – 10.120.7.222 | 10.120.7.193 | 30 | 66,7 % |

### LYO — Agence Lyon — `10.120.8.0/22` (`lab-linux-02`, 192.168.99.12)

| Zone | Besoin | Sous-réseau | Masque | Plage utilisable | Passerelle | Cap. | Util. |
|---|---:|---|---|---|---|---:|---:|
| Utilisateurs | 400 | `10.120.8.0/23` | 255.255.254.0 | 10.120.8.1 – 10.120.9.254 | 10.120.8.1 | 510 | 78,4 % |
| Voix | 120 | `10.120.10.0/25` | 255.255.255.128 | 10.120.10.1 – 10.120.10.126 | 10.120.10.1 | 126 | 95,2 % |
| Wi‑Fi | 100 | `10.120.10.128/25` | 255.255.255.128 | 10.120.10.129 – 10.120.10.254 | 10.120.10.129 | 126 | 79,4 % |
| Serveurs locaux | 50 | `10.120.11.0/26` | 255.255.255.192 | 10.120.11.1 – 10.120.11.62 | 10.120.11.1 | 62 | 80,6 % |
| Administration | 20 | `10.120.11.64/27` | 255.255.255.224 | 10.120.11.65 – 10.120.11.94 | 10.120.11.65 | 30 | 66,7 % |

### BOD — Agence Bordeaux — `10.120.12.0/23` (`lab-linux-03`, 192.168.99.13)

| Zone | Besoin | Sous-réseau | Masque | Plage utilisable | Passerelle | Cap. | Util. |
|---|---:|---|---|---|---|---:|---:|
| Utilisateurs | 240 | `10.120.12.0/24` | 255.255.255.0 | 10.120.12.1 – 10.120.12.254 | 10.120.12.1 | 254 | 94,5 % |
| Voix | 90 | `10.120.13.0/25` | 255.255.255.128 | 10.120.13.1 – 10.120.13.126 | 10.120.13.1 | 126 | 71,4 % |
| Wi‑Fi | 60 | `10.120.13.128/26` | 255.255.255.192 | 10.120.13.129 – 10.120.13.190 | 10.120.13.129 | 62 | 96,8 % |
| Administration | 12 | `10.120.13.192/28` | 255.255.255.240 | 10.120.13.193 – 10.120.13.206 | 10.120.13.193 | 14 | 85,7 % |

### LIL — Agence Lille — `10.120.14.0/23` (`lab-linux-04`, 192.168.99.14)

| Zone | Besoin | Sous-réseau | Masque | Plage utilisable | Passerelle | Cap. | Util. |
|---|---:|---|---|---|---|---:|---:|
| Utilisateurs | 110 | `10.120.14.0/25` | 255.255.255.128 | 10.120.14.1 – 10.120.14.126 | 10.120.14.1 | 126 | 87,3 % |
| Voix | 50 | `10.120.14.128/26` | 255.255.255.192 | 10.120.14.129 – 10.120.14.190 | 10.120.14.129 | 62 | 80,6 % |
| Wi‑Fi | 40 | `10.120.14.192/26` | 255.255.255.192 | 10.120.14.193 – 10.120.14.254 | 10.120.14.193 | 62 | 64,5 % |
| Administration | 10 | `10.120.15.0/28` | 255.255.255.240 | 10.120.15.1 – 10.120.15.14 | 10.120.15.1 | 14 | 71,4 % |

### Réserve de transit `10.120.16.0/24`

| Lien / loopback | Réseau | Extrémité A | Extrémité B | Usage |
|---|---|---|---|---|
| PAR‑LYO | `10.120.16.0/30` | PAR `10.120.16.1` | LYO `10.120.16.2` | Lien principal siège ↔ Lyon |
| PAR‑BOD | `10.120.16.4/30` | PAR `10.120.16.5` | BOD `10.120.16.6` | Lien principal siège ↔ Bordeaux |
| PAR‑LIL | `10.120.16.8/30` | PAR `10.120.16.9` | LIL `10.120.16.10` | Lien principal siège ↔ Lille |
| LYO‑BOD | `10.120.16.12/30` | LYO `10.120.16.13` | BOD `10.120.16.14` | Lien de secours Lyon ↔ Bordeaux |
| Loopback PAR | `10.120.16.16/32` | PAR `10.120.16.16` | — | Router-ID |
| Loopback LYO | `10.120.16.17/32` | LYO `10.120.16.17` | — | Router-ID |
| Loopback BOD | `10.120.16.18/32` | BOD `10.120.16.18` | — | Router-ID |
| Loopback LIL | `10.120.16.19/32` | LIL `10.120.16.19` | — | Router-ID |

### Contrôles du plan (9/9 OK)

1. Espace racine : réserve de transit `10.120.16.0/24` dans `10.120.0.0/16`.
2. Blocs sites : 4 blocs disjoints (`/21`, `/22`, `/23`, `/23`).
3. Zones LAN : 19 zones dans leur bloc site, 2862 hôtes demandés / 3578
   disponibles.
4. Marge minimale : 2 adresses (BOD Wi‑Fi, 60/62).
5. Liens WAN : 4 liens `/30` dans `10.120.16.0/24`.
6. Loopbacks : 4 `/32` uniques dans `10.120.16.0/24`.
7. Chevauchements : 0 conflit sur 27 sous-réseaux.
8. Capacité : 2862 / 3578 (80,0 %).
9. Espace libre : 61 184 adresses (93,4 %).

Exports : [`configs/plan-adressage.json`](../configs/plan-adressage.json)
(sha256 `9eb42b2e2d08b578…`), [`.csv`](../configs/plan-adressage.csv),
[`.md`](../configs/plan-adressage.md). Le calcul est reproductible à partir des
seuls [`configs/besoins-vlsm.json`](../configs/besoins-vlsm.json) : la
régénération sur `lab-linux-01` produit un JSON identique bit à bit
(sha256 `9eb42b2e2d08b5783eaee3318c9ad4e1ad371e56e5fba2a91845d1f52338c82d`,
journal 02).

## Fiche 7 — Déploiement réel sur les 4 VM

Le script [`scripts/04-deployer-site.sh`](../scripts/04-deployer-site.sh)
identifie le site de la VM à partir de l’IP de gestion réelle sur `ens33`, lit
le plan dans `/tmp/vlsm/plan-adressage.json`, nettoie uniquement les interfaces
`vlsm-*` et routes `10.120.*` résiduelles, puis crée les interfaces `dummy`,
pose les adresses et active les liens. Résultats réels (journaux 04) :

| VM | Site | Interfaces créées | Routes distantes |
|---|---|---|---:|
| `lab-linux-01` | PAR | 6 zones (`vlsm-par-lan/vox/wifi/srv/adm/dmz`), 3 WAN (`vlsm-par-w-lyo/bod/lil`), loopback `vlsm-par-lo` = 10 | 9 |
| `lab-linux-02` | LYO | 5 zones (`vlsm-lyo-lan/vox/wifi/srv/adm`), 2 WAN (`vlsm-lyo-w-par/bod`), loopback `vlsm-lyo-lo` = 8 | 8 |
| `lab-linux-03` | BOD | 4 zones (`vlsm-bod-lan/vox/wifi/adm`), 2 WAN (`vlsm-bod-w-par/lyo`), loopback `vlsm-bod-lo` = 7 | 8 |
| `lab-linux-04` | LIL | 4 zones (`vlsm-lil-lan/vox/wifi/adm`), 1 WAN (`vlsm-lil-w-par`), loopback `vlsm-lil-lo` = 6 | 7 |
| **Total** | | **31 interfaces** | **32 routes** |

Exemple de routes installées sur PAR (journal 04) :

- résumés des blocs sites distants : `10.120.8.0/22 via 192.168.99.12`,
  `10.120.12.0/23 via 192.168.99.13`, `10.120.14.0/23 via 192.168.99.14` ;
- loopbacks distants : `10.120.16.17/32` et `.18/32`, `.19/32` via `.12`,
  `.13`, `.14` ;
- extrémités WAN distantes : `10.120.16.2/32 via 192.168.99.12`,
  `10.120.16.6/32 via 192.168.99.13`, `10.120.16.10/32 via 192.168.99.14`.

Chaque VM ne porte que son propre bloc et ses propres extrémités WAN ; aucune
route résumée vers son propre bloc n’est ajoutée (les sous-réseaux de son bloc
sont connectés sur ses `dummy`). Les routes `/32` des extrémités WAN distantes
sont volontairement plus spécifiques que la route connectée `/30` du `dummy`
local afin de forcer le trafic par `ens33` et l’IP de gestion du pair.

## Fiche 8 — Vérifications et résultats

### 8.1 Refus des plans invalides (journal 03)

| Cas | Plan | Résultat attendu | Observé |
|---|---|---|---|
| Référence | plan valide | code 0 | `9/9 contrôles réussis`, code 0 |
| Cas 1 | PAR/Utilisateurs 1200 hôtes pour un `/22` (capacité 1022) | refus | `KO : capacité 1022 < besoin 1200`, code 1 |
| Cas 2 | Voix de Lyon réutilise le `/23` de Utilisateurs | refus | `KO : zones qui se chevauchent : 10.120.8.0/23 et 10.120.8.0/23`, code 1 |
| Cas 3 | lien WAN PAR‑LYO en `/29` | refus | `KO : lien WAN PAR-LYO n'est pas en /30`, code 1 |

Bilan : plan valide accepté, 3 plans invalides refusés (codes 0/1/1/1).

### 8.2 Chemins et pings croisés (journaux 05, capture 07)

Chaque VM exécute `ip route get <cible> from <source zone>` pour chaque site
distant : le chemin sort par `ens33` et l’IP de gestion du site pair (PAR voit
LYO via `.12`, BOD via `.13`, LIL via `.14` ; LYO voit PAR via `.11`, BOD via
`.13`, LIL via `.14`, etc.). Les pings croisés utilisent la passerelle
Utilisateurs locale comme source pour les 19 passerelles de zones, le loopback
local pour les 4 loopbacks distants, et l’extrémité locale de chaque lien WAN
pour l’extrémité distante du pair.

| Site vérifié | Zones LAN | Loopbacks | Liens WAN | Pings réussis |
|---|---:|---:|---:|---:|
| PAR | 19/19 | 4/4 | 3/3 | 26/26 (100,0 %) |
| LYO | 19/19 | 4/4 | 2/2 | 25/25 (100,0 %) |
| BOD | 19/19 | 4/4 | 2/2 | 25/25 (100,0 %) |
| LIL | 19/19 | 4/4 | 1/1 | 24/24 (100,0 %) |
| **Total** | **76/76** | **16/16** | **8/8** | **100/100 (0 % de perte)** |

Exemple de preuve brute (PAR → LYO, source `10.120.0.1`) : 2 paquets
transmis, 2 reçus, 0 % de perte, TTL 64 ; même résultat à 0 % de perte pour le
ping brut de chaque autre site.

### 8.3 Panne ciblée et retour (journal 06, capture 08)

Sur PAR, la route résumée `10.120.8.0/22 via 192.168.99.12 dev ens33` est
retirée : `ip route get 10.120.8.1 from 10.120.0.1` bascule sur la route par
défaut (`via 192.168.99.2 dev ens33`) et le ping vers `10.120.8.1` donne
**100 % de perte** (0 reçu sur 2). La route est remise : le chemin reprend via
`192.168.99.12` et le ping revient à **0 % de perte** (2/2). Le script contrôle
successivement la présence de la route, son absence effective pendant la
panne, puis le retour au chemin nominal.

### 8.4 Nettoyage et état final (journaux 07)

Le script 07 retire toutes les interfaces `vlsm-*`, toutes les routes
`10.120.*` et `/tmp/vlsm` sur les 4 VM :

| VM | Interfaces supprimées | Routes supprimées | Contrôle final |
|---|---:|---:|---|
| `lab-linux-01` | 10 | 9 | 0 interface, 0 route |
| `lab-linux-02` | 8 | 8 | 0 interface, 0 route |
| `lab-linux-03` | 7 | 8 | 0 interface, 0 route |
| `lab-linux-04` | 6 | 7 | 0 interface, 0 route |
| **Total** | **31** | **32** | **état d’origine retrouvé** |

Vérification complémentaire après nettoyage : `wg0` et `veth-site` sont
toujours présents sur les 4 VM, aucune interface `vlsm-*`, aucune route
`10.120.*`, `/tmp/vlsm` absent.

## Fiche 9 — Problèmes et correctifs

| Problème | Diagnostic | Correctif |
|---|---|---|
| Sortie trop large pour la console VMware (98 colonnes) | Premières versions du tableau et des fiches de vérification dépassaient 98 caractères | Colonnes du tableau resserrées (93 colonnes au maximum), textes de vérification repliés avec `textwrap` sur 96 colonnes |
| Sortie trop longue pour l’écran (36 lignes visibles) | Les captures dépassaient la hauteur de la console, le haut défilait | Scripts d’affichage précédés de deux lignes vides (première ligne de console rognée), sorties compactées (`ip route get` sur une ligne sans `cache`, `ping -q`, matrice de pings en tableau), captures longues prises séparément |
| Les routes connectées `/30` des `dummy` WAN attiraient le ping du pair sur l’interface locale | Un `dummy` portant `x/30` crée une route connectée pour le `/30`, qui aurait été choisie pour joindre l’extrémité distante sans sortir de la VM | Routes `/32` explicites vers les extrémités WAN distantes via l’IP de gestion du pair sur `ens33` : préfixe plus long, donc prioritaire, et trafic effectivement routé par l’underlay |
| Risque de rejet du retour des pings à source `10.120.*` | Avec `rp_filter=1` (strict), une réponse arrivant par `ens33` avec une source `10.120.*` peut être rejetée | Inventaire préalable : `rp_filter=2` (loose) et `ip_forward=1` sur les 4 VM ; aucun réglage noyau modifié, comportement vérifié par les pings croisés |
| Absence de `jq` et `ipcalc` sur les VM | Les outils externes ne sont pas installés sur les postes Ubuntu | `vlsm.py` et les scripts ne dépendent que de Python 3 standard et d’`iproute2` ; les scripts de déploiement intègrent leur traitement en Python via `python3 - <<'PY'` |
| Risque de casser les acquis des projets précédents | Les VM portent `wg0`, `veth-site`, netplan, AD/SSSD, Docker | Nettoyage ciblé uniquement sur `vlsm-*` et `10.120.*` ; contrôle final à zéro et vérification de `wg0`/`veth-site` après nettoyage |

## Fiche 10 — Conclusion et suite

Le plan d’adressage VLSM du Groupe Meridian est **produit, contrôlé, reproduit
et vérifié sur les 4 VM réelles** : 19 zones LAN, 4 liens WAN et 4 loopbacks
soit 27 sous-réseaux sans aucun chevauchement ; 2862 hôtes demandés pour 3578
disponibles (80,0 %) et 93,4 % de l’espace `/16` laissé libre ; empreinte du
plan `5cef690e…` et JSON régénéré identique bit à bit. Le déploiement réel a
posé 31 interfaces `dummy` et 32 routes sur les 4 VM, les vérifications
croisées ont donné **100/100 pings réussis (0 % de perte)**, la panne ciblée
PAR → LYO a bien provoqué 100 % de perte avant retour à 0 %, les 3 plans
invalides ont été refusés et le nettoyage a ramené les VM à leur état
d’origine.

Limites assumées :

- la validation porte sur des interfaces `dummy` et un transport par
  l’underlay d’administration `192.168.99.0/24`, pas sur une topologie de
  routeurs physiques ou virtualisés avec liens WAN dédiés ;
- le plan ne définit ni réservations d’adresses par équipement, ni DHCP/DNS par
  site, ni plan IPv6 ;
- le bloc de chaque site est dimensionné pour le besoin exprimé ; toute
  augmentation significative d’une zone doit être répercutée dans
  `configs/besoins-vlsm.json` puis revalidée par `vlsm.py verifier` ;
- la révocation des routes `/32` et la symétrie des chemins n’ont été testées
  que pour le cas PAR → LYO ; les 3 autres liens sont couverts par les pings
  WAN mais pas par un test de panne individuel.

Suite recommandée : déployer le plan sur des routeurs (pfSense/OPNsense,
FRRouting ou équipements virtuels) avec les vrais liens `/30`, automatiser la
configuration par site avec Ansible, ajouter le DHCP par zone et un DNS
interne par site, puis décliner le plan en IPv6.
