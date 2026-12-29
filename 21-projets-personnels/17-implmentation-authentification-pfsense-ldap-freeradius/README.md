# Projet de Licence — Implémentation d'une solution d'authentification via pfSense, OpenLDAP et FreeRADIUS

## Objectif

Mettre en place une **authentification Wi-Fi centralisée** en laboratoire virtualisé :
**pfSense 2.7.2** sert de pare-feu, de serveur DHCP et de **portail captif** pour
le réseau des employés ; **FreeRADIUS 3.0** reçoit les requêtes d'authentification
et interroge **OpenLDAP (slapd)** qui centralise les comptes et les groupes. Deux
SSID sont simulés avec des points d'accès **D-Link DWL-2600AP** :

- `WIFI_EMPLOYES` : réseau ouvert redirigé vers le portail captif pfSense, puis
  authentifié auprès de FreeRADIUS et d'OpenLDAP ;
- `WIFI_INVITES` : réseau WPA2-PSK avec accès Internet direct via le réseau
  `LAN_INVITES`.

La fiche s'appuie sur un **mémoire de Licence Professionnelle** de **60 pages**
(LP-ASR 2024-2025, 2 440 603 octets, SHA-256
`01596f3b0ad6721e0617f6914fc71c06291eae3128a2e9cb204de7ac850523b5`). Le PDF
source **n'est pas publié** : il contient les noms des auteurs en pied de page,
des noms de tiers (intervenants) ainsi que des secrets de laboratoire (mot de
passe LDAP, secret partagé RADIUS, mot de passe de test `radtest`). Une
**version anonymisée du mémoire de Licence** est publiée dans
[`document/memoire-licence-authentification-pfsense-ldap-freeradius-anonymise.pdf`](document/memoire-licence-authentification-pfsense-ldap-freeradius-anonymise.pdf)
(60 pages, 2 496 112 octets, SHA-256
`76bce938fe38e6d9eca07b7928f6debb6754586827f4a9f54620d0c269013eee`),
aux côtés de **21 captures assainies**, **12 configurations**, **12 scripts**,
**3 extraits de synthèse** et d'un schéma original. Les figures **2, 4, 5, 13
et 14** du mémoire sont exclues de la publication conformément à la demande.

## Environnement

| Élément | Détail |
|---|---|
| Source | Mémoire de Licence Professionnelle LP-ASR 2024-2025, 60 pages, 2 440 603 octets, SHA-256 `01596f3b0ad6721e0617f6914fc71c06291eae3128a2e9cb204de7ac850523b5`. PDF source non copié dans le dépôt |
| Version publiée | `document/memoire-licence-authentification-pfsense-ldap-freeradius-anonymise.pdf` — 60 pages, 2 496 112 octets, SHA-256 `76bce938fe38e6d9eca07b7928f6debb6754586827f4a9f54620d0c269013eee` ; mention « Licence » explicite en page 1, dans les 60 pieds de page et les métadonnées |
| Cadre | **Projet de Licence** — mémoire de Licence Professionnelle LP-ASR 2024-2025 sur l'authentification centralisée via pfSense ; auteurs et tiers non reproduits dans la version anonymisée |
| Hyperviseur | VMware Workstation 17.5 (capture 07) ; 3 VM : `ldap-srv`, `radius-srv`, `pfSense` |
| pfSense | 2.7.2-RELEASE (amd64), FreeBSD 14.0-CURRENT (capture 14) ; `em0` WAN bridgé/DHCP, `em1` LAN_EMPLOYES, `em2` LAN_INVITES |
| LAN_EMPLOYES | `192.168.10.0/24`, passerelle `192.168.10.1/24`, DHCP `192.168.10.100`–`192.168.10.200` |
| LAN_INVITES | `192.168.20.0/24`, passerelle `192.168.20.1/24`, DHCP `192.168.20.100`–`192.168.20.200`. Le tableau 5 (p. 29) indique `.20.2` : écart documenté |
| OpenLDAP | Ubuntu Server 22.04 LTS, `slapd` + `ldap-utils`, `192.168.10.10/24`, domaine `test.local`, base `dc=test,dc=local` |
| FreeRADIUS | Ubuntu Server 22.04 LTS, `freeradius` + `freeradius-ldap` 3.0, `192.168.10.20/24`, ports UDP/TCP 1812 (auth) et 1813 (accounting) |
| Annuaire | `ou=users,dc=test,dc=local` ; groupes `cn=admins` et `cn=employes` ; comptes de démonstration `admin1`, `employe1`, `employe2` (mots de passe `{SSHA}` non publiés) |
| Points d'accès | 2 × D-Link DWL-2600AP ; `WIFI_EMPLOYES` (Open System, portail captif) sur `LAN_EMPLOYES`, `WIFI_INVITES` (WPA2-PSK) sur `LAN_INVITES` |
| Secrets | Mot de passe admin LDAP, secret partagé pfSense/FreeRADIUS et mot de passe `radtest` : **masqués dans le PDF anonymisé et les captures 10, 11 et 12**, placeholders dans `configs/`, variables d'environnement dans `scripts/` |
| Livrables publiés | `README.md`, `rapport/audit.md` (10 fiches), PDF anonymisé du mémoire de Licence, 21 captures dans `screenshots/`, 12 fichiers dans `configs/`, 12 scripts dans `scripts/`, 3 extraits de synthèse + `logs/00-source.txt` dans `logs/`, schéma `schemas/architecture.svg` + PNG 1440 × 1000 |
| Hors périmètre prouvé | Page finale du portail captif, test `Diagnostics > Authentication` sur pfSense, tests de rejet d'identifiants, captures de l'interface web D-Link, journaux d'accounting |

## Architecture

![Architecture de l'authentification Wi-Fi centralisée : postes employés et invités, pfSense portail captif et NAT, FreeRADIUS et OpenLDAP](schemas/architecture.png)

Source vectorielle : [`schemas/architecture.svg`](schemas/architecture.svg).
Configurations : [`configs/`](configs/) · scripts : [`scripts/`](scripts/) ·
extraits de synthèse : [`logs/`](logs/) · mémoire de Licence anonymisé :
[`document/memoire-licence-authentification-pfsense-ldap-freeradius-anonymise.pdf`](document/memoire-licence-authentification-pfsense-ldap-freeradius-anonymise.pdf).

```
Postes employés                              Postes invités
SSID WIFI_EMPLOYES (Open)                    SSID WIFI_INVITES (WPA2-PSK)
        │ HTTP/HTTPS portail                         │
        ▼                                             ▼
┌────────────────────────────── pfSense 2.7.2 ──────────────────────────────┐
│ em1 LAN_EMPLOYES 192.168.10.1/24          em2 LAN_INVITES 192.168.20.1/24 │
│ DHCP .100–.200 · Captive Portal zone WIFI_EMPLOYES    DHCP .100–.200 · NAT │
│ Règles pare-feu : UDP/TCP 1812-1813 vers 192.168.10.20                    │
└───────────────┬───────────────────────────────────────────┬───────────────┘
                │ RADIUS/UDP 1812/1813 (PAP)                │ WAN em0 DHCP
                ▼                                           ▼
     FreeRADIUS 3.0 192.168.10.20                    Internet
     module ldap · client pfSense 192.168.10.1/24
                │ LDAP/TCP 389
                ▼
     OpenLDAP slapd 192.168.10.10
     dc=test,dc=local · ou=users · cn=admins, cn=employes
```

- **Segmentation sans VLAN** : trois cartes réseau virtuelles bridgées
  (`em0`, `em1`, `em2`) isolent le WAN, le LAN employés et le LAN invités. Le
  mémoire précise que le cloisonnement repose sur les cartes virtuelles, pas
  sur des VLAN.
- **Chaîne d'authentification employé** : le poste se connecte au SSID ouvert
  `WIFI_EMPLOYES`, pfSense le redirige vers son portail captif, l'utilisateur
  saisit ses identifiants, pfSense les transmet en RADIUS/PAP à FreeRADIUS
  (`192.168.10.20`), qui interroge OpenLDAP (`192.168.10.10`, filtre `uid`) et
  renvoie `Access-Accept` ou `Access-Reject`.
- **Voie invité** : `WIFI_INVITES` en WPA2-PSK, adressage `192.168.20.0/24`
  et règle de pare-feu « Allow Internet » sans portail captif ni RADIUS.
- **Annuaire** : `userPassword` est stocké haché (`{SSHA}` via `slappasswd`).
  Les groupes `cn=admins` et `cn=employes` sont des `groupOfNames` sous
  `ou=users,dc=test,dc=local`.
- **Traçabilité** : le schéma original remplace la figure 2 générique du
  mémoire ; les captures réelles documentent les configurations et les tests.

## Étapes clés

1. **Préparation du laboratoire VMware** — création de trois VM : `ldap-srv` et
   `radius-srv` (Ubuntu Server 22.04 LTS, 1 à 2 vCPU, 2 à 4 Go de RAM, 20 Go,
   réseau bridgé) et `pfSense` (1 à 2 vCPU, 1 à 2 Go de RAM, 10 Go, 3 cartes
   réseau bridgées `em0` WAN, `em1` LAN_EMPLOYES, `em2` LAN_INVITES). Capture
   07 (configuration de la VM pfSense) et capture 08 (écran d'accueil de
   l'installateur pfSense).
2. **Adressage statique des serveurs** — `ldap-srv` en `192.168.10.10/24` et
   `radius-srv` en `192.168.10.20/24` via Netplan (`config-static.yaml`,
   passerelle `192.168.10.1`, DNS `8.8.8.8` / `8.8.4.4`), puis
   `sudo netplan apply`. Capture 03 (netplan de `ldap-srv`) ; fichiers
   [`configs/netplan-ldap-srv.yaml`](configs/netplan-ldap-srv.yaml) et
   [`configs/netplan-radius-srv.yaml`](configs/netplan-radius-srv.yaml).
3. **Installation d'OpenLDAP** — sur `ldap-srv` :
   `sudo apt update && sudo apt install slapd ldap-utils -y`, puis
   `sudo systemctl status slapd` (actif depuis le 27 mai 2025 07:53:11 UTC).
   Captures 04 et 06 ; scripts
   [`scripts/01-preparer-serveur-ldap.sh`](scripts/01-preparer-serveur-ldap.sh) et
   [`scripts/11-verifier-services-radius-ldap.sh`](scripts/11-verifier-services-radius-ldap.sh).
4. **Initialisation de l'annuaire** — `sudo dpkg-reconfigure slapd` avec le
   domaine DNS `test.local`, l'organisation `MFPTSS` et la base
   `dc=test,dc=local`. Création de `ou=users`, des groupes `cn=admins` et
   `cn=employes`, des utilisateurs `admin1` (uidNumber 1006), `employe1` (1005)
   et `employe2` (1007) avec mots de passe hachés via `slappasswd`. Captures
   09 ; fichiers
   [`configs/openldap-base.ldif`](configs/openldap-base.ldif),
   [`configs/openldap-utilisateurs-exemple.ldif`](configs/openldap-utilisateurs-exemple.ldif),
   [`configs/openldap-groupes.ldif`](configs/openldap-groupes.ldif) ; scripts
   [`scripts/02-initialiser-annuaire-ldap.sh`](scripts/02-initialiser-annuaire-ldap.sh),
   [`scripts/03-generer-groupe-ldif.sh`](scripts/03-generer-groupe-ldif.sh),
   [`scripts/04-generer-utilisateur-ldif.sh`](scripts/04-generer-utilisateur-ldif.sh),
   [`scripts/05-importer-ldif.sh`](scripts/05-importer-ldif.sh).
5. **Installation de FreeRADIUS** — sur `radius-srv` :
   `sudo apt update && sudo apt install freeradius freeradius-ldap -y` ; service
   actif depuis le 26 mai 2025 13:06:16 UTC. Captures 05 et 06 ; script
   [`scripts/06-installer-freeradius.sh`](scripts/06-installer-freeradius.sh).
6. **Module LDAP de FreeRADIUS** — dans
   `/etc/freeradius/3.0/mods-available/ldap` : `server = 'ldap://192.168.10.10'`,
   `identity = 'cn=admin,dc=test,dc=local'`, mot de passe masqué,
   `base_dn = 'dc=test,dc=local'`,
   `filter = '(uid=%{%{Stripped-User-Name}:-%{User-Name}})'`, `start_tls = no`,
   `tls_require_cert = never` ; lien symbolique dans `mods-enabled/`. Capture 10 ;
   fichier [`configs/freeradius-mods-ldap.conf`](configs/freeradius-mods-ldap.conf) ;
   script [`scripts/07-configurer-freeradius-ldap.sh`](scripts/07-configurer-freeradius-ldap.sh).
7. **Client RADIUS pfSense et site par défaut** — ajout de `client pfSense` avec
   `ipaddr = 192.168.10.1/24` et un secret partagé masqué dans
   `/etc/freeradius/3.0/clients.conf` ; ajout de `ldap` dans `authorize` et de
   `Auth-Type LDAP { ldap }` dans `authenticate` du site `default`, puis
   `sudo freeradius -XC` et redémarrage. Capture 11 ; fichiers
   [`configs/freeradius-clients.conf`](configs/freeradius-clients.conf) et
   [`configs/freeradius-site-default.conf`](configs/freeradius-site-default.conf) ;
   scripts [`scripts/08-ajouter-client-pfsense.sh`](scripts/08-ajouter-client-pfsense.sh),
   [`scripts/09-activer-module-ldap-default.sh`](scripts/09-activer-module-ldap-default.sh) et
   [`scripts/12-generer-secret-partage.sh`](scripts/12-generer-secret-partage.sh).
8. **Installation et interface de pfSense** — installation depuis l'ISO
   `netgate-installer-amd64.iso`, attribution `em0` WAN, `em1` LAN_EMPLOYES,
   `em2` LAN_INVITES, adresses `192.168.10.1/24` et `192.168.20.1/24`, plages
   DHCP `.100`–`.200`. Accès à l'interface web `https://192.168.10.1` (captures
   13 et 14). Fichier
   [`configs/pfsense-interfaces-dhcp.md`](configs/pfsense-interfaces-dhcp.md).
9. **Règles de pare-feu** — sur `LAN_EMPLOYES`, règles UDP/TCP vers
   `192.168.10.20` ports 1812–1813 pour FreeRADIUS et règle par défaut LAN ;
   sur `LAN_INVITES`, règle « Allow Internet ». Capture 15 ; fichier
   [`configs/pfsense-pare-feu.md`](configs/pfsense-pare-feu.md).
10. **Serveur d'authentification et portail captif** — dans
    `System > User Manager > Authentication Servers`, serveur `FreeRADIUS-LDAP`
    de type RADIUS, hôte `192.168.10.20`, ports 1812/1813, protocole PAP,
    secret partagé masqué. Puis dans `Services > Captive Portal`, zone
    `WIFI_EMPLOYES` sur `LAN_EMPLOYES`, méthode « Use an authentication
    backend » avec `FreeRADIUS-LDAP`. Captures 16 à 19 ; fichiers
    [`configs/pfsense-portail-captif.md`](configs/pfsense-portail-captif.md) et
    [`configs/ap-dlink-ssid.md`](configs/ap-dlink-ssid.md).
11. **Test RADIUS/LDAP** — `radtest employe1 <mot_de_passe> 127.0.0.1 0 <secret>`
    sur `radius-srv` : `Received Access-Accept` pour `employe1`. Capture 12 ;
    script
    [`scripts/10-tester-radtest.sh`](scripts/10-tester-radtest.sh) ; extrait
    [`logs/02-extrait-configuration-ldap-freeradius.log`](logs/02-extrait-configuration-ldap-freeradius.log).
12. **Scénarios finaux (déclarés)** — connexion invité (IP `192.168.20.x`,
    `ping 8.8.8.8`, navigation directe), connexion employé (IP
    `192.168.10.x`, redirection portail, authentification, accès Internet) et
    test `Diagnostics > Authentication` sur pfSense. Aucune capture ne montre
    la page finale du portail ni le résultat de ces tests : ils restent
    décrits par le texte. Extrait
    [`logs/03-extrait-tests-pfsense-portail-captif.log`](logs/03-extrait-tests-pfsense-portail-captif.log).

## Résultat prouvé

Le mémoire contient 27 figures ; après exclusion des figures 2, 4, 5, 13 et 14
et assemblage des figures 9 et 10, **21 captures réelles sont publiées** dans
`screenshots/`, toutes ≥ 800 × 400 px. Les secrets visibles sur les figures 16,
17 et 18 (captures 10, 11, 12) et le nom d'utilisateur du chemin VMware (figure
11, capture 07) ont été masqués sur fond opaque et vérifiés visuellement. Le PDF
source n'est pas diffusé ; sa **version anonymisée** est publiée dans
[`document/memoire-licence-authentification-pfsense-ldap-freeradius-anonymise.pdf`](document/memoire-licence-authentification-pfsense-ldap-freeradius-anonymise.pdf).

**PDF anonymisé du mémoire de Licence (60 pages) :**

| Élément | Traitement dans la version publiée |
|---|---|
| Mention « Licence » | Page 1 : titre `MÉMOIRE DE LICENCE PROFESSIONNELLE` et sous-titre `LP-ASR 2024-2025 · Édition anonymisée` ; pied de page des 60 pages : `Mémoire de Licence Professionnelle — LP-ASR 2024-2025` ; métadonnées `Title`, `Subject` et `Keywords` avec « Licence Professionnelle » |
| Noms d'auteurs et de tiers | Pieds de page des 60 pages remplacés ; pages 1-2 (dédicaces et remerciements) réécrites en textes génériques sans aucun nom ; tableau des intervenants (page 54 du PDF, page imprimée 47) remplacé par les rôles neutres `Encadrant`, `Encadrant`, `Auteur 1`, `Auteur 2` |
| Secrets dans le texte | Lignes remplacées par `[masqué]` / `[masquée]` aux pages 44 (`password = [masqué]`), 45 (`secret = [masqué]`), 46 (`radtest ... [masqué]`), 47 (`Password : [masqué]`), 48 (`Passphrase / Pre-Shared Key : [masquée]`, `admin / [masqué]`) et 51 (`Shared secret: [masqué]`) |
| Secrets et données dans les figures | Images XObject remplacées aux pages 31 et 35 (chemin VMware `/home/[user]/...`), 40 (empreinte `{SSHA}[empreinte masquée]`), 45 (`password = admin` → `[masqué]`), 46 (`secret = pfsensesecret` → `[masqué]`) et 47 (`radtest`, `User-Password`, `Cleartext-Password` → `[masqué]`) |
| Métadonnées | Auteur vidé ; titre, sujet et mots-clés contiennent « Licence Professionnelle » ; métadonnées XMP supprimées |
| Contrôle textuel | Recherche des noms d'auteurs, de tiers et des secrets dans le texte extrait : aucune occurrence restante ; 60 occurrences de « Mémoire de Licence Professionnelle » (une par page) |

**Preuves de services et d'annuaire :**

| Élément | Capture | Constat visible |
|---|---|---|
| `slapd` | 04, 06 | Installation `slapd ldap-utils` ; `systemctl status slapd` actif depuis le 27 mai 2025 07:53:11 UTC |
| `freeradius` | 05, 06 | Installation `freeradius freeradius-ldap` ; `systemctl status freeradius` actif depuis le 26 mai 2025 13:06:16 UTC |
| Netplan | 03 | `config-static.yaml` : `addresses: [192.168.10.10/24]`, route par défaut `192.168.10.1`, DNS `8.8.8.8` / `8.8.4.4` |
| Annuaire | 09 | `ldapsearch` : `dn: dc=test,dc=local`, `o: MFPTSS`, `ou=users`, groupes et comptes (mots de passe non affichés) |
| Module LDAP | 10 | `/etc/freeradius/3.0/mods-available/ldap` : serveur `ldap://192.168.10.10`, `identity`, `base_dn`, filtre `uid` ; mot de passe remplacé par `[masqué]` |
| Client RADIUS | 11 | `client pfSense { ipaddr = 192.168.10.1/24; secret = [secret masqué] }` |
| Test RADIUS/LDAP | 12 | `radtest` : `Sent Access-Request` puis `Received Access-Accept` pour `employe1` ; mot de passe et secret masqués |

**Preuves de configuration pfSense :**

| Capture | Constat visible |
|---|---|
| 07 | VM pfSense sous VMware Workstation : 2,4 Go de RAM, 1 processeur, disque 10 Go, 3 cartes réseau bridgées ; chemin utilisateur masqué |
| 08 | Écran d'accueil de l'installateur pfSense : `Install`, `Install pfSense`, `Rescue Shell`, `Launch a shell for rescue operations` |
| 13 | Page de connexion pfSense (`https://192.168.10.1`), utilisateur `admin`, mot de passe en points |
| 14 | Tableau de bord pfSense 2.7.2-RELEASE : interfaces `em0` WAN DHCP, `em1` LAN_EMPLOYES `192.168.10.1/24`, `em2` LAN_INVITES `192.168.20.1/24` |
| 15 | Règles `LAN_EMPLOYES` : UDP 1812–1813 vers `192.168.10.20` (FreeRADIUS), IPv6 bloqué/refusé, règle par défaut |
| 16 | Serveurs d'authentification : `FreeRADIUS-LDAP` (RADIUS, `192.168.10.20`) et `Local Database` |
| 17 | Zones du portail captif : `WIFI_EMPLOYES` sur `LAN_EMPLOYES` |
| 18 | Configuration de la zone `WIFI_EMPLOYES` : interface `LAN_EMPLOYES`, portail activé |
| 19 | Méthode d'authentification : « Use an authentication backend », serveur `FreeRADIUS-LDAP` |
| 20, 21 | Planification MS Project et diagramme de Gantt du projet : du 14/10/2024 au 23/06/2025 (182,29 jours) |

**Captures publiées (21) :**

| Capture (fichier) | Figure source | Ce qu'elle montre |
|---|---|---|
| ![Organigramme du cadre institutionnel](screenshots/01-organigramme-cadre-institutionnel.png)<br>`01-organigramme-cadre-institutionnel.png` | Figure 1 | Organigramme générique de la structure d'accueil (sans nom de personne) |
| ![Architecture de la solution](screenshots/02-architecture-solution-authentification.png)<br>`02-architecture-solution-authentification.png` | Figure 3 | Schéma du mémoire : postes, points d'accès, pfSense, RADIUS `192.168.10.20`, LDAP `192.168.10.10` |
| ![Configuration Netplan du serveur LDAP](screenshots/03-configuration-netplan-openldap.png)<br>`03-configuration-netplan-openldap.png` | Figure 6 | Netplan `config-static.yaml` du serveur LDAP : `192.168.10.10/24` |
| ![Installation d'OpenLDAP](screenshots/04-installation-openldap-apt.png)<br>`04-installation-openldap-apt.png` | Figure 7 | Terminal `sudo apt update && sudo apt install slapd ldap-utils -y` |
| ![Installation de FreeRADIUS](screenshots/05-installation-freeradius-ldap-apt.png)<br>`05-installation-freeradius-ldap-apt.png` | Figure 8 | Terminal `sudo apt install freeradius freeradius-ldap -y` et liste des paquets |
| ![Services slapd et freeradius actifs](screenshots/06-services-systemd-slapd-freeradius.png)<br>`06-services-systemd-slapd-freeradius.png` | Figures 9 + 10 (composite) | `systemctl status slapd` et `systemctl status freeradius` : services actifs |
| ![VM pfSense sous VMware Workstation](screenshots/07-vmware-pfsense-vm.png)<br>`07-vmware-pfsense-vm.png` | Figure 11 | Détails de la VM pfSense (RAM, CPU, disque, 3 cartes réseau) ; nom d'utilisateur du chemin masqué |
| ![Écran d'installation de pfSense](screenshots/08-installation-pfsense-ecran-accueil.png)<br>`08-installation-pfsense-ecran-accueil.png` | Figure 12 | Écran d'accueil de l'installateur pfSense |
| ![Vérification LDAP par ldapsearch](screenshots/09-ldapsearch-annuaire-openldap.png)<br>`09-ldapsearch-annuaire-openldap.png` | Figure 15 | `ldapsearch` : base `dc=test,dc=local`, `ou=users`, groupes et structure |
| ![Configuration du module LDAP de FreeRADIUS](screenshots/10-module-ldap-freeradius.png)<br>`10-module-ldap-freeradius.png` | Figure 16 | `/etc/freeradius/3.0/mods-available/ldap` ; mot de passe remplacé par `[masqué]` |
| ![Client pfSense dans clients.conf](screenshots/11-clients-freeradius-pfsense.png)<br>`11-clients-freeradius-pfsense.png` | Figure 17 | `client pfSense { ipaddr = 192.168.10.1/24; secret = [secret masqué] }` |
| ![Test radtest Access-Accept](screenshots/12-test-radtest-accept.png)<br>`12-test-radtest-accept.png` | Figure 18 | `radtest` : `Received Access-Accept` pour `employe1` ; mot de passe et secret masqués |
| ![Connexion à l'interface pfSense](screenshots/13-pfsense-page-connexion.png)<br>`13-pfsense-page-connexion.png` | Figure 19 | Page de connexion web pfSense sur `192.168.10.1` |
| ![Tableau de bord pfSense](screenshots/14-pfsense-tableau-de-bord.png)<br>`14-pfsense-tableau-de-bord.png` | Figure 20 | Tableau de bord pfSense 2.7.2 et interfaces WAN / LAN_EMPLOYES / LAN_INVITES |
| ![Règles de pare-feu LAN_EMPLOYES](screenshots/15-pfsense-regles-lan-employes.png)<br>`15-pfsense-regles-lan-employes.png` | Figure 21 | Règles UDP 1812–1813 vers `192.168.10.20`, IPv6 et règle par défaut |
| ![Serveurs d'authentification pfSense](screenshots/16-pfsense-serveurs-authentification.png)<br>`16-pfsense-serveurs-authentification.png` | Figure 22 | `FreeRADIUS-LDAP` (`192.168.10.20`) et `Local Database` |
| ![Zones du portail captif](screenshots/17-pfsense-zones-portail-captif.png)<br>`17-pfsense-zones-portail-captif.png` | Figure 23 | Zone `WIFI_EMPLOYES` sur `LAN_EMPLOYES` |
| ![Configuration du portail captif WIFI_EMPLOYES](screenshots/18-pfsense-portail-captif-config.png)<br>`18-pfsense-portail-captif-config.png` | Figure 24 | Configuration de la zone : portail activé, interface `LAN_EMPLOYES` |
| ![Méthode d'authentification du portail captif](screenshots/19-pfsense-methode-authentification.png)<br>`19-pfsense-methode-authentification.png` | Figure 25 | Backend d'authentification et serveur `FreeRADIUS-LDAP` sélectionné |
| ![Planification MS Project](screenshots/20-planning-projet-ms-project.png)<br>`20-planning-projet-ms-project.png` | Figure 26 | Planification des tâches sous Microsoft Project (14/10/2024 – 23/06/2025) |
| ![Diagramme de Gantt](screenshots/21-diagramme-gantt-planning.png)<br>`21-diagramme-gantt-planning.png` | Figure 27 | Diagramme de Gantt du projet |

**Éléments écartés de la publication :**

- **Figures 2** (architecture générique), **4 et 5** (installation d'Ubuntu
  Server), **13** (assignation des interfaces en console) et **14** (utilisateurs
  créés) : exclues sur demande explicite.
- Les pieds de page du PDF (noms d'auteurs) et le tableau des intervenants
  (page 54 du PDF, page imprimée 47) ne sont jamais recopiés dans les captures
  recadrées ni dans les textes ; dans le PDF anonymisé, ils sont remplacés par
  des pieds de page « Mémoire de Licence Professionnelle » et des rôles neutres.
- Les valeurs réelles du mot de passe admin LDAP, du secret partagé RADIUS,
  du secret `radtest` et des mots de passe utilisateurs ne figurent dans aucun
  fichier publié.
- Les figures 9, 10 (305 px et 271 px de haut) et 17 (365 px) étaient trop
  courtes pour le seuil de 400 px : 9 et 10 ont été assemblées dans la capture
  06, et la capture 11 comporte un bandeau de légende sous l'image.

Extraits de synthèse (rédigés, sans secret ni nom de tiers) et provenance :

- [`logs/00-source.txt`](logs/00-source.txt) — empreintes du mémoire source et du PDF anonymisé, méthode d'anonymisation.
- [`logs/01-extrait-installation-serveurs-reseau.log`](logs/01-extrait-installation-serveurs-reseau.log) — VM, Netplan, installation OpenLDAP, FreeRADIUS et pfSense.
- [`logs/02-extrait-configuration-ldap-freeradius.log`](logs/02-extrait-configuration-ldap-freeradius.log) — annuaire, module LDAP, client pfSense, test `radtest`.
- [`logs/03-extrait-tests-pfsense-portail-captif.log`](logs/03-extrait-tests-pfsense-portail-captif.log) — interface pfSense, règles, portail captif, scénarios de test et limites.

## Problèmes rencontrés

| Problème / constat | Détail dans la source | Traitement dans la fiche |
|---|---|---|
| Secrets exposés dans le PDF | Figures 16, 17 et 18 : mot de passe admin LDAP, `secret = ...` du client pfSense, mot de passe `radtest` et secret partagé ; également en clair dans le texte et les figures des pages 44 à 48 et 51 | Version anonymisée publiée dans `document/` avec secrets masqués par `[masqué]` ; captures 10, 11 et 12 masquées ; configs en placeholders ; scripts avec variables d'environnement |
| Noms d'auteurs et de tiers | Noms en pied de page sur les 60 pages ; dédicaces et remerciements (pages 1-2) ; tableau des intervenants (page 54 du PDF, page imprimée 47) ; organigramme nominatif dans la source | Version anonymisée publiée dans `document/` : pieds de page, pages 1-2 et tableau remplacés ; captures recadrées sans pied de page ; aucun nom dans les textes, le schéma ou le PDF anonymisé |
| Mention « Licence » absente du mémoire source | Le PDF source n'affiche que `LP-ASR 2024-2025` et jamais le mot « Licence » | PDF anonymisé : page 1 `MÉMOIRE DE LICENCE PROFESSIONNELLE`, pied de page des 60 pages `Mémoire de Licence Professionnelle — LP-ASR 2024-2025`, métadonnées avec « Licence Professionnelle » ; README, catalogue et portfolio intitulés « Projet de Licence » |
| Adresse `LAN_INVITES` contradictoire | Tableau 5 (p. 29) : `192.168.20.2/24` ; console et configuration (p. 30) : `192.168.20.1/24` | Valeur `192.168.20.1/24` retenue et écart signalé dans le README, l'audit et les configs |
| Chemin VMware nominatif | Figure 11 : chemin `/home/<utilisateur>/vmware/...` | Nom d'utilisateur masqué par `[user]` sur la capture 07 |
| Figures trop courtes | Figures 9 (305 px), 10 (271 px) et 17 (365 px) sous le seuil de 400 px de haut | Figures 9 et 10 assemblées en un composite (capture 06) ; bandeau de légende ajouté sous la capture 11 |
| `ipaddr = 192.168.10.1/24` pour un client RADIUS | Le mémoire configure le client pfSense avec un `/24` au lieu d'un `/32` | Repris tel quel pour fidélité ; un `/32` est recommandé en production |
| TLS désactivé et PAP en clair | `start_tls = no`, `tls_require_cert = never` dans le module ldap ; protocole PAP entre pfSense et FreeRADIUS ; portail captif en HTTP/HTTPS | Acceptable en laboratoire isolé ; durcissement TLS/ldaps, RadSec ou EAP-TTLS listé comme suite possible |
| Compte de service LDAP trop privilégié | FreeRADIUS s'authentifie avec `cn=admin,dc=test,dc=local`, compte administrateur de l'annuaire | Signalé ; en production, créer un compte de lecture dédié avec ACL minimales |
| Groupe `invites` annoncé mais absent des LDIF | Le texte cite `cn=invites` (p. 18) ; les LDIF explicites ne créent que `cn=admins` et `cn=employes` | Non inventé dans les fichiers ; signalé comme écart |
| `ou=users` utilisé pour les groupes | Les groupes `cn=admins` et `cn=employes` sont placés sous `ou=users` (et non `ou=group`) | Repris à l'identique pour fidélité ; commentaire ajouté dans le LDIF |
| Problèmes DHCP / portail / droits LDAP | La conclusion (p. 50) évoque des difficultés réelles de résolution (DHCP, redirection du portail captif, droits sur le serveur LDAP) sans détail ni journal | Documenté comme difficultés déclarées ; aucun diagnostic n'est inventé |
| Tests finaux non capturés | Aucune capture de la page du portail, du test `Diagnostics > Authentication`, d'un `ping 8.8.8.8` invité ou d'un rejet d'identifiants | Déclarés hors preuve visuelle ; la preuve RADIUS publiée reste `radtest` (capture 12) |
| Interface des points d'accès non capturée | La configuration D-Link (SSID, WPA2-PSK) est décrite dans le texte uniquement | Reprise dans `configs/ap-dlink-ssid.md` comme configuration déclarée ; clé WPA2 non publiée |
| Mot de passe `radtest` de test | Le mémoire utilise le secret de test local et le mot de passe de `employe1` | Masqués sur la capture 12 ; script avec saisie interactive ou variables d'environnement |

## Durée et publication

- **Source** : mémoire de Licence Professionnelle LP-ASR 2024-2025,
  **60 pages**, 2 440 603 octets, SHA-256
  `01596f3b0ad6721e0617f6914fc71c06291eae3128a2e9cb204de7ac850523b5`.
  Le PDF source n'est **pas copié dans le dépôt** (noms d'auteurs et de tiers,
  secrets de laboratoire) ; sa **version anonymisée** est publiée dans
  `document/memoire-licence-authentification-pfsense-ldap-freeradius-anonymise.pdf`
  (60 pages, 2 496 112 octets, SHA-256
  `76bce938fe38e6d9eca07b7928f6debb6754586827f4a9f54620d0c269013eee`).
- **Planification du projet** (captures 20 et 21, Microsoft Project) : début
  **14/10/2024**, fin **23/06/2025**, durée planifiée **182,29 jours**. Le
  mémoire cite notamment une préparation du projet de 62 jours et une
  planification de 76 jours ; le diagramme de Gantt couvre l'ensemble des
  tâches jusqu'à la clôture.
- **Chronologie des preuves** : `freeradius` actif depuis le **26 mai 2025
  13:06:16 UTC** (capture 06) ; `slapd` actif depuis le **27 mai 2025
  07:53:11 UTC** (capture 06) ; tableau de bord pfSense daté du **27 mai 2025**
  (capture 14) ; test `radtest` `Access-Accept` pour `employe1` (capture 12).
- **Publication** : fiche `21-17` **Projet de Licence** publiée le
  **25 décembre 2026** dans `sysadmin-lab`, catégorie *Projets personnels &
  académiques* (`21-projets-personnels`), puis enrichie le **29 décembre 2026**
  avec le **PDF anonymisé du mémoire de Licence** (mention « Licence »
  explicite) et `logs/00-source.txt`. 21 captures, 12 configurations, 12
  scripts, 3 extraits de synthèse, le PDF anonymisé et un schéma SVG + PNG sont
  publiés ; le PDF source ne l'est pas.
- **Suite possible** : activer StartTLS ou ldaps entre FreeRADIUS et OpenLDAP,
  créer un compte de bind en lecture seule, remplacer PAP par EAP-TTLS/PEAP ou
  RadSec, capturer les tests finaux (portail, `Diagnostics > Authentication`,
  rejet d'identifiants, journal d'accounting), ajouter un groupe `cn=invites`
  et un VLAN par profil, exporter les journaux RADIUS vers un collecteur
  central.

Traçabilité détaillée : [`rapport/audit.md`](rapport/audit.md).
