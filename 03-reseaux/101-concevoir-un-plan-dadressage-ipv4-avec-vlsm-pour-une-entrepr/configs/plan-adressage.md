# Plan d’adressage IPv4 VLSM — Groupe Meridian

Espace privé **10.120.0.0/16** · 4 sites · 19 zones LAN · 4 liens WAN · 4 loopbacks. Réserve de transit : **10.120.16.0/24**.

## Synthèse

| Site | Nom | Bloc site | Adresses | Besoin | Capacité | Zones |
|---|---|---|---:|---:|---:|---:|
| PAR | Siège Paris | 10.120.0.0/21 | 2048 | 1560 | 2004 | 6 |
| LYO | Agence Lyon | 10.120.8.0/22 | 1024 | 690 | 854 | 5 |
| BOD | Agence Bordeaux | 10.120.12.0/23 | 512 | 402 | 456 | 4 |
| LIL | Agence Lille | 10.120.14.0/23 | 512 | 210 | 264 | 4 |
| **Total** | | | **4096** | **2862** | **3578** | **19** |

Capacité utile : 2862 hôtes demandés pour 3578 disponibles (80.0 %). Espace libre hors blocs sites et réserve de transit : 61184 adresses.

## Siège Paris (PAR) — bloc 10.120.0.0/21

VM de validation : `lab-linux-01` (192.168.99.11). Besoin site : 1560 hôtes, capacité : 2004.

| Zone | Besoin | Sous-réseau | Masque | Plage utilisable | Passerelle | Capacité | Util. | Usage |
|---|---:|---|---|---|---|---:|---:|---|
| Utilisateurs | 900 | 10.120.0.0/22 | 255.255.252.0 | 10.120.0.1 – 10.120.3.254 | 10.120.0.1 | 1022 | 88.1 % | Postes de travail, imprimantes et terminaux fixes |
| Voix | 280 | 10.120.4.0/23 | 255.255.254.0 | 10.120.4.1 – 10.120.5.254 | 10.120.4.1 | 510 | 54.9 % | Téléphonie IP sur VLAN voix dédié |
| Wi-Fi | 200 | 10.120.6.0/24 | 255.255.255.0 | 10.120.6.1 – 10.120.6.254 | 10.120.6.1 | 254 | 78.7 % | Wi-Fi collaborateurs et visiteurs |
| Serveurs | 120 | 10.120.7.0/25 | 255.255.255.128 | 10.120.7.1 – 10.120.7.126 | 10.120.7.1 | 126 | 95.2 % | Serveurs internes et équipements d’infrastructure |
| Administration | 40 | 10.120.7.128/26 | 255.255.255.192 | 10.120.7.129 – 10.120.7.190 | 10.120.7.129 | 62 | 64.5 % | Postes d’administration et outillage réseau |
| DMZ | 20 | 10.120.7.192/27 | 255.255.255.224 | 10.120.7.193 – 10.120.7.222 | 10.120.7.193 | 30 | 66.7 % | Services exposés : reverse proxy, messagerie |

## Agence Lyon (LYO) — bloc 10.120.8.0/22

VM de validation : `lab-linux-02` (192.168.99.12). Besoin site : 690 hôtes, capacité : 854.

| Zone | Besoin | Sous-réseau | Masque | Plage utilisable | Passerelle | Capacité | Util. | Usage |
|---|---:|---|---|---|---|---:|---:|---|
| Utilisateurs | 400 | 10.120.8.0/23 | 255.255.254.0 | 10.120.8.1 – 10.120.9.254 | 10.120.8.1 | 510 | 78.4 % | Postes de travail et imprimantes |
| Voix | 120 | 10.120.10.0/25 | 255.255.255.128 | 10.120.10.1 – 10.120.10.126 | 10.120.10.1 | 126 | 95.2 % | Téléphonie IP |
| Wi-Fi | 100 | 10.120.10.128/25 | 255.255.255.128 | 10.120.10.129 – 10.120.10.254 | 10.120.10.129 | 126 | 79.4 % | Wi-Fi collaborateurs et visiteurs |
| Serveurs locaux | 50 | 10.120.11.0/26 | 255.255.255.192 | 10.120.11.1 – 10.120.11.62 | 10.120.11.1 | 62 | 80.6 % | Serveurs de fichiers et de sauvegarde locale |
| Administration | 20 | 10.120.11.64/27 | 255.255.255.224 | 10.120.11.65 – 10.120.11.94 | 10.120.11.65 | 30 | 66.7 % | Postes d’administration |

## Agence Bordeaux (BOD) — bloc 10.120.12.0/23

VM de validation : `lab-linux-03` (192.168.99.13). Besoin site : 402 hôtes, capacité : 456.

| Zone | Besoin | Sous-réseau | Masque | Plage utilisable | Passerelle | Capacité | Util. | Usage |
|---|---:|---|---|---|---|---:|---:|---|
| Utilisateurs | 240 | 10.120.12.0/24 | 255.255.255.0 | 10.120.12.1 – 10.120.12.254 | 10.120.12.1 | 254 | 94.5 % | Postes de travail et imprimantes |
| Voix | 90 | 10.120.13.0/25 | 255.255.255.128 | 10.120.13.1 – 10.120.13.126 | 10.120.13.1 | 126 | 71.4 % | Téléphonie IP |
| Wi-Fi | 60 | 10.120.13.128/26 | 255.255.255.192 | 10.120.13.129 – 10.120.13.190 | 10.120.13.129 | 62 | 96.8 % | Wi-Fi collaborateurs et visiteurs |
| Administration | 12 | 10.120.13.192/28 | 255.255.255.240 | 10.120.13.193 – 10.120.13.206 | 10.120.13.193 | 14 | 85.7 % | Postes d’administration |

## Agence Lille (LIL) — bloc 10.120.14.0/23

VM de validation : `lab-linux-04` (192.168.99.14). Besoin site : 210 hôtes, capacité : 264.

| Zone | Besoin | Sous-réseau | Masque | Plage utilisable | Passerelle | Capacité | Util. | Usage |
|---|---:|---|---|---|---|---:|---:|---|
| Utilisateurs | 110 | 10.120.14.0/25 | 255.255.255.128 | 10.120.14.1 – 10.120.14.126 | 10.120.14.1 | 126 | 87.3 % | Postes de travail et imprimantes |
| Voix | 50 | 10.120.14.128/26 | 255.255.255.192 | 10.120.14.129 – 10.120.14.190 | 10.120.14.129 | 62 | 80.6 % | Téléphonie IP |
| Wi-Fi | 40 | 10.120.14.192/26 | 255.255.255.192 | 10.120.14.193 – 10.120.14.254 | 10.120.14.193 | 62 | 64.5 % | Wi-Fi collaborateurs et visiteurs |
| Administration | 10 | 10.120.15.0/28 | 255.255.255.240 | 10.120.15.1 – 10.120.15.14 | 10.120.15.1 | 14 | 71.4 % | Postes d’administration |

## Liens WAN — réserve 10.120.16.0/24

| Lien | Sous-réseau | Masque | Extrémité A | Extrémité B | Capacité | Usage |
|---|---|---|---|---|---:|---|
| PAR-LYO | 10.120.16.0/30 | 255.255.255.252 | PAR = 10.120.16.1 | LYO = 10.120.16.2 | 2 | Lien principal siège ↔ Lyon |
| PAR-BOD | 10.120.16.4/30 | 255.255.255.252 | PAR = 10.120.16.5 | BOD = 10.120.16.6 | 2 | Lien principal siège ↔ Bordeaux |
| PAR-LIL | 10.120.16.8/30 | 255.255.255.252 | PAR = 10.120.16.9 | LIL = 10.120.16.10 | 2 | Lien principal siège ↔ Lille |
| LYO-BOD | 10.120.16.12/30 | 255.255.255.252 | LYO = 10.120.16.13 | BOD = 10.120.16.14 | 2 | Lien de secours Lyon ↔ Bordeaux |

## Loopbacks (Router-ID)

| Site | Adresse | Rôle |
|---|---|---|
| PAR | 10.120.16.16/32 | Adresse de boucle / Router-ID |
| LYO | 10.120.16.17/32 | Adresse de boucle / Router-ID |
| BOD | 10.120.16.18/32 | Adresse de boucle / Router-ID |
| LIL | 10.120.16.19/32 | Adresse de boucle / Router-ID |

## Contrôles de cohérence

- **Espace racine** : réserve transit 10.120.16.0/24 dans 10.120.0.0/16
- **Blocs sites** : 4 blocs disjoints : 10.120.0.0/21 · 10.120.8.0/22 · 10.120.12.0/23 · 10.120.14.0/23
- **Zones LAN** : 19 zones dans leur bloc site, 2862 hôtes demandés / 3578 disponibles
- **Marge minimale** : 2 adresse(s) (BOD Wi-Fi 60/62)
- **Liens WAN** : 4 liens /30 dans 10.120.16.0/24 : 10.120.16.0/30 · 10.120.16.4/30 · 10.120.16.8/30 · 10.120.16.12/30
- **Loopbacks** : 4 /32 uniques dans 10.120.16.0/24 : 10.120.16.16/32 · 10.120.16.17/32 · 10.120.16.18/32 · 10.120.16.19/32
- **Chevauchements** : 0 conflit sur 27 sous-réseaux (19 zones + 4 WAN + 4 loopbacks)
- **Capacité** : 2862 hôtes demandés / 3578 disponibles (80.0 %)
- **Espace libre** : 61184 adresses hors blocs sites (4096) et réserve transit (256) — 93.4 % de 10.120.0.0/16

Empreinte SHA-256 du plan JSON : `5cef690ef7fa9385a95558e60c2fbf80c5684ac5faf3406fb6f81e3cf383853d`.
