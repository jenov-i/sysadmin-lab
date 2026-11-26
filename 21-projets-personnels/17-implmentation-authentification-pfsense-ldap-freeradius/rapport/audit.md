# Rapport d’audit — Projet de Licence : implémentation d’une solution d’authentification via pfSense, OpenLDAP et FreeRADIUS

Projet `21-17` · **Projet de Licence** (mémoire de Licence Professionnelle LP-ASR 2024-2025) · *Projets personnels & académiques* · 25 décembre 2026, complété le 29 décembre 2026

## Fiche 1 — Contexte et besoin

Le mémoire de **Licence Professionnelle** source (LP-ASR 2024-2025, 60 pages,
2 440 603 octets) décrit la mise en place d’une **authentification Wi-Fi
centralisée** pour une institution publique : un portail captif **pfSense
2.7.2** pour le réseau des employés, un serveur **FreeRADIUS 3.0** comme
intermédiaire d’authentification et un annuaire **OpenLDAP** comme référentiel
unique des comptes et des groupes. Un second réseau Wi-Fi, `WIFI_INVITES`,
offre un accès Internet direct en WPA2-PSK sans passer par le portail captif.

Le laboratoire est entièrement virtualisé sous **VMware Workstation** : trois
machines virtuelles (`ldap-srv`, `radius-srv`, `pfSense`) et deux points d’accès
D-Link DWL-2600AP. Le besoin documentaire est de conserver la chaîne de preuves
réelle (captures, configurations, scripts, résultats) **sans publier le mémoire
source**, qui comporte les noms des auteurs en pied de page, un tableau
d’intervenants et des secrets en clair (mot de passe LDAP, secret partagé
RADIUS, secret de test `radtest`). Une **version anonymisée** du mémoire, qui
affiche explicitement la mention « Licence », est publiée dans `document/`.

Les figures 2, 4, 5, 13 et 14 sont exclues de la publication sur demande
explicite ; les figures 9, 10 et 17 ont été retravaillées pour respecter le
seuil minimal de 400 px de hauteur.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Cadre | **Projet de Licence** — mémoire de Licence Professionnelle LP-ASR 2024-2025, 60 pages, 2 440 603 octets, SHA-256 `01596f3b0ad6721e0617f6914fc71c06291eae3128a2e9cb204de7ac850523b5` ; PDF source non publié |
| Version publiée | `document/memoire-licence-authentification-pfsense-ldap-freeradius-anonymise.pdf` — 60 pages, 2 496 112 octets, SHA-256 `76bce938fe38e6d9eca07b7928f6debb6754586827f4a9f54620d0c269013eee` ; mention « Licence » en page 1, dans les 60 pieds de page et les métadonnées |
| Hyperviseur | VMware Workstation 17.5 (capture 07) ; 3 VM : `ldap-srv`, `radius-srv`, `pfSense` |
| pfSense | 2.7.2-RELEASE (amd64), FreeBSD 14.0-CURRENT (capture 14) ; `em0` WAN DHCP, `em1` LAN_EMPLOYES `192.168.10.1/24`, `em2` LAN_INVITES `192.168.20.1/24` |
| Réseau employés | `LAN_EMPLOYES` `192.168.10.0/24`, DHCP `192.168.10.100`–`.200` |
| Réseau invités | `LAN_INVITES` `192.168.20.0/24`, DHCP `192.168.20.100`–`.200` ; le tableau 5 indique `.20.2` — écart documenté |
| OpenLDAP | Ubuntu Server 22.04 LTS, `slapd` + `ldap-utils`, `192.168.10.10/24`, domaine `test.local`, base `dc=test,dc=local` |
| Annuaire | `ou=users,dc=test,dc=local` ; `cn=admins` (admin1), `cn=employes` (employe1, employe2) ; mots de passe `{SSHA}` non publiés |
| FreeRADIUS | Ubuntu Server 22.04 LTS, `freeradius` + `freeradius-ldap` 3.0, `192.168.10.20/24`, ports UDP/TCP 1812/1813 |
| Module LDAP | `server = 'ldap://192.168.10.10'`, `base_dn = 'dc=test,dc=local'`, filtre `uid`, `start_tls = no`, `tls_require_cert = never` |
| Client RADIUS | `client pfSense` : `ipaddr = 192.168.10.1/24`, secret partagé masqué |
| Points d’accès | 2 × D-Link DWL-2600AP ; `WIFI_EMPLOYES` (Open System, portail captif) et `WIFI_INVITES` (WPA2-PSK, accès direct) |
| Secrets | Mot de passe admin LDAP, secret partagé RADIUS, secret `radtest`, mots de passe utilisateurs : valeurs réelles non publiées (masquées dans le PDF anonymisé, les captures 10 à 12, `configs/` et `scripts/`) |
| Livrables publiés | `README.md`, ce rapport (10 fiches), PDF anonymisé du mémoire de Licence, 21 captures, 12 configurations, 12 scripts, 3 extraits de synthèse + `logs/00-source.txt`, schéma SVG + PNG 1440 × 1000 |
| Hors périmètre prouvé | Page finale du portail captif, test `Diagnostics > Authentication` sur pfSense, rejet d’identifiants, interface web des AP, journaux d’accounting |

## Fiche 3 — Prérequis

1. **VMware Workstation** avec trois VM :
   - `ldap-srv` : Ubuntu Server 22.04 LTS, 1 à 2 vCPU, 2 à 4 Go de RAM, 20 Go ;
   - `radius-srv` : Ubuntu Server 22.04 LTS, 1 à 2 vCPU, 2 à 4 Go de RAM, 20 Go ;
   - `pfSense` : 1 à 2 vCPU, 1 à 2 Go de RAM, 10 Go, 3 cartes réseau bridgées.
2. **Images ISO** : Ubuntu Server 22.04 LTS et `netgate-installer-amd64.iso`
   (pfSense 2.7.2).
3. **Réseau** : `ldap-srv` en `192.168.10.10/24`, `radius-srv` en
   `192.168.10.20/24`, passerelle et DNS `192.168.10.1` pour le LAN employés ;
   plages DHCP pfSense `.100`–`.200` sur les deux LAN.
4. **Paquets** : `slapd`, `ldap-utils` sur `ldap-srv` ; `freeradius`,
   `freeradius-ldap`, `radtest` (fourni par `freeradius-utils`) sur
   `radius-srv` ; `slappasswd` pour générer les empreintes `{SSHA}`.
5. **Ports et flux** : TCP/UDP 1812 (authentification) et 1813 (accounting)
   entre pfSense et `192.168.10.20` ; TCP 389 entre FreeRADIUS et
   `192.168.10.10` ; HTTP/HTTPS pour le portail captif pfSense ; DHCP et DNS
   fournis par pfSense.
6. **Secrets** : mot de passe admin LDAP, secret partagé RADIUS identique dans
   `clients.conf` et pfSense, mots de passe utilisateurs. **Aucune valeur réelle
   n’est publiée** : placeholders dans `configs/`, variables d’environnement ou
   saisie interactive dans `scripts/`, masquage sur les captures 10, 11 et 12.
7. **Sécurité du laboratoire** : réseau isolé ; TLS désactivé entre FreeRADIUS
   et OpenLDAP ; PAP entre pfSense et FreeRADIUS. Ce montage ne convient pas à
   une production sans durcissement (voir fiche 9).

## Fiche 4 — Architecture et flux

- **Trois réseaux virtuels bridgés** : `em0` WAN (accès Internet/DHCP),
  `em1` LAN_EMPLOYES `192.168.10.0/24`, `em2` LAN_INVITES `192.168.20.0/24`.
  Le cloisonnement repose sur les cartes virtuelles, sans VLAN.
- **Postes employés** : SSID `WIFI_EMPLOYES` en Open System ; le poste obtient
  une adresse en `192.168.10.x` et toute requête HTTP/HTTPS est redirigée vers
  le portail captif pfSense (zone `WIFI_EMPLOYES`, interface `LAN_EMPLOYES`).
- **Postes invités** : SSID `WIFI_INVITES` en WPA2-PSK ; adresse en
  `192.168.20.x`, règle « Allow Internet », aucun portail captif.
- **Flux d’authentification employé** :
  1. l’utilisateur saisit son identifiant et son mot de passe dans le portail ;
  2. pfSense transmet une requête RADIUS/PAP à `192.168.10.20:1812` avec le
     client `pfSense` (`192.168.10.1/24`) et le secret partagé ;
  3. FreeRADIUS interroge OpenLDAP sur `192.168.10.10:389` avec le compte
     `cn=admin,dc=test,dc=local` et le filtre `(uid=...)` ;
  4. OpenLDAP vérifie l’entrée `uid=<user>,ou=users,dc=test,dc=local` et le
     mot de passe haché `{SSHA}` ;
  5. FreeRADIUS renvoie `Access-Accept` ou `Access-Reject` ; pfSense applique
     l’accès (Internet + réseau interne) ou maintient la redirection.
- **Schéma** : [`../schemas/architecture.svg`](../schemas/architecture.svg)
  (source vectorielle) et [`../schemas/architecture.png`](../schemas/architecture.png)
  (1440 × 1000, rendu Chromium headless, thème pfSense rouge / bleu acier /
  ambre). La figure 2 générique du mémoire n’est pas publiée.
- **Traçabilité** : captures de configuration et de tests dans `screenshots/`,
  configurations dans `configs/`, scripts dans `scripts/`, extraits de synthèse
  dans `logs/`.

## Fiche 5 — Installation des VM, réseau et services

- **VM et VMware (p. 24-29, figure 11 = capture 07)** : capture 07 montre la VM
  pfSense sous VMware Workstation : 2,4 Go de RAM, 1 processeur, disque 10 Go,
  contrôleur SCSI, trois cartes réseau bridgées automatiques, état Suspendu.
  Le chemin `Configuration file` contenait le nom d’utilisateur de l’hôte : il
  est masqué par `[user]` sur la capture publiée.
- **Netplan (p. 25, figure 6 = capture 03)** : `/etc/netplan/config-static.yaml`
  sur `ldap-srv` : `version: 2`, `renderer: NetworkManager`, `eth0`,
  `addresses: [192.168.10.10/24]`, route par défaut via `192.168.10.1`,
  DNS `8.8.8.8` et `8.8.4.4`, `dhcp4: false`. Application : `sudo netplan apply`
  (le mémoire mentionne aussi `netplan try`). Fichiers :
  [`../configs/netplan-ldap-srv.yaml`](../configs/netplan-ldap-srv.yaml) et
  [`../configs/netplan-radius-srv.yaml`](../configs/netplan-radius-srv.yaml)
  (`192.168.10.20/24`).
- **OpenLDAP (p. 25-26, figure 7 = capture 04)** :
  `sudo apt update && sudo apt install slapd ldap-utils -y` ; installation de
  `slapd` et `ldap-utils` (téléchargement de 128 ko, 10 paquets). Vérification :
  `sudo systemctl status slapd` → service actif depuis le **27 mai 2025
  07:53:11 UTC**, documentation `man:slapd-config(5)` et `man:slapd(8)`.
  Script [`../scripts/01-preparer-serveur-ldap.sh`](../scripts/01-preparer-serveur-ldap.sh).
- **FreeRADIUS (p. 26-27, figures 8 à 10 = captures 05 et 06)** :
  `sudo apt update && sudo apt install freeradius freeradius-ldap -y` ;
  installation de `freeradius`, `freeradius-config`, `freeradius-utils`,
  `freeradius-common`, `freeradius-ldap` et bibliothèques associées. Vérification :
  `sudo systemctl status freeradius` → service actif depuis le **26 mai 2025
  13:06:16 UTC**. Figures 9 et 10 étant trop courtes (305 px et 271 px), elles
  sont assemblées dans la capture 06 (composite avec légendes). Script
  [`../scripts/06-installer-freeradius.sh`](../scripts/06-installer-freeradius.sh).
- **Points d’accès (p. 40-41, sans capture)** : branchement des D-Link
  DWL-2600AP au switch, vérification par ping depuis un poste du même réseau.
  Aucune capture de l’interface web n’est publiée ; configuration reprise dans
  [`../configs/ap-dlink-ssid.md`](../configs/ap-dlink-ssid.md).

## Fiche 6 — Configuration OpenLDAP

- **Initialisation (p. 30-31)** : `sudo dpkg-reconfigure slapd` avec suppression
  de la base existante, domaine DNS `test.local`, organisation `MFPTSS`, base
  `dc=test,dc=local`. Le mot de passe admin LDAP est saisi à ce moment-là et
  n’est pas reproduit dans le dépôt.
- **Structure (p. 31-32, capture 09 = figure 15)** : `ou=users,dc=test,dc=local`
  en `organizationalUnit` ; groupes `cn=admins,ou=users,dc=test,dc=local`
  (`member: uid=admin1,...`) et `cn=employes,ou=users,dc=test,dc=local`
  (`member: uid=employe1,...`, complété par `employe2` dans le fichier publié).
  Le mémoire cite aussi un groupe `invites` dans le fonctionnement (p. 18)
  mais ne fournit pas de LDIF le créant : il n’est pas inventé.
- **Utilisateurs (p. 32-33)** : `admin1` (uidNumber 1006, gidNumber 1006),
  `employe1` (1005/1005), `employe2` (1007/1007), `objectClass` `inetOrgPerson`,
  `posixAccount`, `shadowAccount`, `homeDirectory /home/<uid>`,
  `loginShell /bin/bash`, courriel `<uid>@test.local`. Le champ `userPassword`
  contient une empreinte `{SSHA}` produite par `slappasswd` dans le mémoire ;
  les empreintes réelles ne sont pas publiées.
- **Vérification (capture 09)** : `ldapsearch -x -D "cn=admin,dc=test,dc=local"
  -W -b "dc=test,dc=local"` affiche la racine `dc=test,dc=local` (`o: MFPTSS`),
  `ou=users,dc=test,dc=local`, les groupes et les entrées utilisateurs sans
  révéler les mots de passe.
- **Fichiers publiés** :
  [`../configs/openldap-base.ldif`](../configs/openldap-base.ldif),
  [`../configs/openldap-utilisateurs-exemple.ldif`](../configs/openldap-utilisateurs-exemple.ldif)
  et [`../configs/openldap-groupes.ldif`](../configs/openldap-groupes.ldif).
- **Scripts** : [`../scripts/02-initialiser-annuaire-ldap.sh`](../scripts/02-initialiser-annuaire-ldap.sh),
  [`../scripts/03-generer-groupe-ldif.sh`](../scripts/03-generer-groupe-ldif.sh)
  (génération LDIF de groupe à partir du nom, de l’OU et du domaine),
  [`../scripts/04-generer-utilisateur-ldif.sh`](../scripts/04-generer-utilisateur-ldif.sh)
  (saisie interactive, hachage `slappasswd`, suppression du mot de passe en
  clair) et [`../scripts/05-importer-ldif.sh`](../scripts/05-importer-ldif.sh).
- **Écarts / limites** : les groupes sont rangés sous `ou=users` (pas
  `ou=group`) comme dans la source ; le compte de bind FreeRADIUS est
  `cn=admin` (accès complet) au lieu d’un compte en lecture seule.

## Fiche 7 — Configuration FreeRADIUS

- **Module LDAP (p. 37-38, figure 16 = capture 10)** :
  `/etc/freeradius/3.0/mods-available/ldap` configuré avec
  `server = 'ldap://192.168.10.10'`, `port = 389`,
  `identity = 'cn=admin,dc=test,dc=local'`, mot de passe masqué,
  `base_dn = 'dc=test,dc=local'`,
  `filter = '(uid=%{%{Stripped-User-Name}:-%{User-Name}})'`, `start_tls = no`
  et `tls_require_cert = never`. La capture 10 remplace la ligne mot de passe
  par `[masqué]` sur fond opaque. Fichier :
  [`../configs/freeradius-mods-ldap.conf`](../configs/freeradius-mods-ldap.conf).
  Activation : `ln -s ../mods-available/ldap /etc/freeradius/3.0/mods-enabled/ldap`.
  Script [`../scripts/07-configurer-freeradius-ldap.sh`](../scripts/07-configurer-freeradius-ldap.sh).
- **Client RADIUS pfSense (p. 38-39, figure 17 = capture 11)** :
  `/etc/freeradius/3.0/clients.conf` reçoit :
  `client pfSense { ipaddr = 192.168.10.1/24; secret = <masqué> }`. Le secret
  réel est masqué sur la capture et remplacé par `${RADIUS_CLIENT_SECRET}` dans
  le fichier publié. La capture 11 est complétée par un bandeau de légende pour
  dépasser 400 px de hauteur. Fichier :
  [`../configs/freeradius-clients.conf`](../configs/freeradius-clients.conf) ;
  script [`../scripts/08-ajouter-client-pfsense.sh`](../scripts/08-ajouter-client-pfsense.sh) ;
  générateur de secret
  [`../scripts/12-generer-secret-partage.sh`](../scripts/12-generer-secret-partage.sh).
- **Site par défaut (p. 39)** : dans
  `/etc/freeradius/3.0/sites-available/default`, ajout de `ldap` dans
  `authorize { ... }` et de `Auth-Type LDAP { ldap }` dans
  `authenticate { ... }`. Fichier :
  [`../configs/freeradius-site-default.conf`](../configs/freeradius-site-default.conf) ;
  script [`../scripts/09-activer-module-ldap-default.sh`](../scripts/09-activer-module-ldap-default.sh)
  (sauvegarde, installation, `freeradius -XC`, redémarrage).
- **Test local (p. 39-40, figure 18 = capture 12)** : `radtest` sur
  `127.0.0.1` avec le client de test local (port NAS 0). La capture montre
  `Sent Access-Request Id 168 from 0.0.0.0:42341 to 127.0.0.1:1812 length 78`,
  puis `Received Access-Accept Id 168 from 127.0.0.1:1812 ... length 38` et un
  `Message-Authenticator`. Le mot de passe `User-Password` /
  `Cleartext-Password` et le secret de test sont masqués par `[masqué]`. Script
  [`../scripts/10-tester-radtest.sh`](../scripts/10-tester-radtest.sh) (saisie
  interactive ou variables d’environnement).
- **Extrait de synthèse** :
  [`../logs/02-extrait-configuration-ldap-freeradius.log`](../logs/02-extrait-configuration-ldap-freeradius.log).

## Fiche 8 — Configuration pfSense et portail captif

- **Installation (p. 28-29, figure 12 = capture 08)** : écran d’accueil de
  l’installateur pfSense (`Install`, `Install pfSense`, `Rescue Shell`,
  `Launch a shell for rescue operations`). Le mémoire choisit l’installation
  standard, disque 10 Go, puis redémarre. La figure 13 (assignation des
  interfaces en console) est exclue de la publication ; le tableau 5 et le texte
  documentent l’attribution `em0` WAN, `em1` LAN_EMPLOYES, `em2` LAN_INVITES.
- **Interfaces et DHCP (p. 29-30)** : `em1` `192.168.10.1/24` avec DHCP
  `192.168.10.100`–`192.168.10.200` ; `em2` `192.168.20.1/24` avec DHCP
  `192.168.20.100`–`192.168.20.200`. **Écart** : le tableau 5 indique
  `192.168.20.2/24` pour `LAN_INVITES`, la console et le reste du texte
  `192.168.20.1/24` ; cette dernière valeur est retenue et signalée. Fichier :
  [`../configs/pfsense-interfaces-dhcp.md`](../configs/pfsense-interfaces-dhcp.md).
- **Interface web (p. 41-42, figures 19 et 20 = captures 13 et 14)** : accès
  `https://192.168.10.1`, page de connexion (mot de passe en points), tableau
  de bord pfSense 2.7.2-RELEASE avec interfaces `WAN`, `LAN_EMPLOYES`
  `192.168.10.1/24` et `LAN_INVITES` `192.168.20.1/24` ; statut du portail
  captif visible (zone `WIFI_EMPLOYES`, 1 utilisateur sur la capture 14).
- **Règles de pare-feu (p. 42-43, figure 21 = capture 15)** : sur
  `LAN_EMPLOYES`, deux règles UDP vers `192.168.10.20` ports `1812`–`1813`
  (FreeRADIUS), des règles IPv6 bloquées/refusées et une règle par défaut
  « Default allow LAN to any rule » ; sur `LAN_INVITES`, règle « Allow
  Internet ». Fichier :
  [`../configs/pfsense-pare-feu.md`](../configs/pfsense-pare-feu.md).
- **Serveur d’authentification (p. 43-44, figure 22 = capture 16)** :
  `System > User Manager > Authentication Servers` montre `FreeRADIUS-LDAP`
  (type RADIUS, hôte `192.168.10.20`, ports 1812/1813, protocole PAP) et
  `Local Database` (pfSense). Le secret partagé n’est pas visible sur la
  capture publiée.
- **Portail captif (p. 44-45, figures 23 à 25 = captures 17 à 19)** :
  `Services > Captive Portal` liste la zone `WIFI_EMPLOYES` sur
  `LAN_EMPLOYES` ; la configuration active le portail sur `LAN_EMPLOYES` ; la
  méthode choisie est « Use an authentication backend » avec le serveur
  `FreeRADIUS-LDAP`. Fichier :
  [`../configs/pfsense-portail-captif.md`](../configs/pfsense-portail-captif.md).
- **SSID (p. 40-41)** : `WIFI_EMPLOYES` en Open System sur
  `192.168.10.0/24`, `WIFI_INVITES` en WPA2-PSK sur `192.168.20.0/24` ; la clé
  WPA2 n’est pas publiée. Aucune capture de l’interface D-Link n’est fournie ;
  fichier [`../configs/ap-dlink-ssid.md`](../configs/ap-dlink-ssid.md).
- **Extrait de synthèse** :
  [`../logs/03-extrait-tests-pfsense-portail-captif.log`](../logs/03-extrait-tests-pfsense-portail-captif.log).

## Fiche 9 — Tests, sécurité, limites et problèmes

- **Tests réellement prouvés par capture** :
  - services `slapd` et `freeradius` actifs (`systemctl status`, captures 04 à 06) ;
  - structure LDAP lisible via `ldapsearch` (capture 09) ;
  - `radtest` local : `Received Access-Accept` pour `employe1` (capture 12) ;
  - configuration pfSense : interfaces, règles 1812–1813, serveur
    d’authentification `FreeRADIUS-LDAP`, zone et méthode du portail captif
    (captures 13 à 19).
- **Tests décrits mais non capturés** : connexion d’un invité (IP
  `192.168.20.x`, `ping 8.8.8.8`, navigation), connexion d’un employé (IP
  `192.168.10.x`, redirection vers le portail, authentification, accès Internet
  et réseau interne), test `Diagnostics > Authentication` sur pfSense
  (`Authentication Successful` attendu) et rejet d’identifiants invalides.
  Aucune image ne montre la page finale du portail ni le résultat de ces tests.
- **Secrets de laboratoire** : le PDF source affiche le mot de passe admin LDAP
  (figure 16), le secret partagé du client pfSense (figure 17) et le mot de
  passe `radtest` avec le secret de test local (figure 18), ainsi que des
  secrets en clair dans le texte et les figures des pages 44 à 48 et 51. Aucune
  valeur n’est reproduite : **PDF anonymisé** avec lignes réécrites en
  `[masqué]` / `[masquée]` (pages 44, 45, 46, 47, 48 et 51) et images XObject
  remplacées (pages 45, 46 et 47), captures 10 à 12 masquées, configs en
  placeholders, scripts en variables d’environnement ou saisie interactive.
- **Données personnelles** : noms des auteurs en pied de page sur les 60 pages,
  dédicaces et remerciements nominatifs (pages 1-2), tableau des intervenants
  (page 54 du PDF, page imprimée 47) et organigramme nominatif dans la source.
  Dans le **PDF anonymisé publié**, les 60 pieds de page sont remplacés par
  `Mémoire de Licence Professionnelle — LP-ASR 2024-2025`, les pages 1-2 sont
  réécrites avec des textes génériques sans nom, le tableau est remplacé par
  des rôles neutres (`Encadrant`, `Auteur 1`, `Auteur 2`), les chemins VMware
  `/home/[user]/...` sont masqués (pages 31 et 35, images XObject remplacées) et
  l’empreinte `{SSHA}` de la page 40 est masquée. Les captures sont recadrées
  sans pied de page ; la figure 1 conservée est un organigramme d’institution
  sans nom de personne ; le chemin VMware nominatif de la figure 11 est masqué.
  Métadonnées : auteur vidé, XMP supprimé.
- **Mention « Licence »** : le mémoire source n’affiche que `LP-ASR 2024-2025`
  et jamais le mot « Licence ». La version publiée l’ajoute explicitement :
  page 1 `MÉMOIRE DE LICENCE PROFESSIONNELLE` et `LP-ASR 2024-2025 · Édition
  anonymisée`, pied de page des 60 pages `Mémoire de Licence Professionnelle —
  LP-ASR 2024-2025`, métadonnées `Title`, `Subject` et `Keywords` avec
  « Licence Professionnelle » ; le README, le catalogue et le portfolio
  intitulent le projet « Projet de Licence ».
- **Sécurité insuffisante pour la production** : LDAP sans TLS
  (`start_tls = no`, `tls_require_cert = never`), RADIUS/PAP en clair entre
  pfSense et FreeRADIUS, compte de bind `cn=admin` trop privilégié, pas de
  RadSec, portail captif en HTTP/HTTPS basique. Acceptable pour un laboratoire
  isolé ; durcissement listé comme suite possible.
- **Écarts documentés** : `LAN_INVITES` `.20.2` (tableau 5) contre `.20.1`
  (console/texte) ; `ou=group` cité dans le texte p. 18 contre `ou=users` dans
  les LDIF réels ; groupe `invites` cité mais non créé ; `ou=utilisateurs`
  exemple p. 21 contre `ou=users` réel ; figures 9, 10 et 17 trop courtes
  (305, 271 et 365 px) avant retraitement.
- **Difficultés déclarées** : la conclusion (p. 50) mentionne des problèmes
  réels de DHCP, de redirection du portail captif et de droits sur le serveur
  LDAP, sans détail ni journal. Ils sont signalés sans diagnostic inventé.

| Problème / écart | Détail dans la source | Traitement ou précaution |
|---|---|---|
| Secrets exposés | Figures 16, 17, 18 ; texte et figures p. 44-48, 51 | PDF anonymisé (`[masqué]`, images remplacées) ; captures 10 à 12 masquées ; configs et scripts sans valeur réelle |
| Noms d’auteurs et de tiers | Pieds de page, pages 1-2, tableau p. 54 du PDF (p. imprimée 47) | PDF anonymisé (pieds de page, pages 1-2 et tableau remplacés) ; captures recadrées ; aucun nom dans les textes |
| Mention « Licence » absente de la source | Le PDF source n’affiche que `LP-ASR 2024-2025` | PDF anonymisé avec « Mémoire de Licence Professionnelle » en page 1, dans les 60 pieds de page et les métadonnées ; README, catalogue et portfolio en « Projet de Licence » |
| Chemin VMware nominatif | Figure 11 ; figures 4 et 11 du PDF | Masqué par `[user]` sur la capture 07 et dans le PDF anonymisé (pages 31 et 35) ; la figure 4 reste exclue des captures |
| Adresse `LAN_INVITES` contradictoire | `.20.2` (tableau 5) vs `.20.1` (console) | `.20.1` retenu, écart documenté |
| Client RADIUS en `/24` | `ipaddr = 192.168.10.1/24` | Repris pour fidélité ; `/32` recommandé en production |
| TLS et PAP | `start_tls = no`, PAP | Labo isolé ; TLS/EAP-TTLS/RadSec en production |
| Compte de bind administrateur | `cn=admin,dc=test,dc=local` | Signalé ; compte lecture seule recommandé |
| Groupe `invites` absent des LDIF | Cité p. 18 seulement | Non inventé, écart signalé |
| Figures trop courtes | 9 : 305 px ; 10 : 271 px ; 17 : 365 px | Composite 9+10 et bandeau de légende pour 17 |
| Tests finaux non capturés | Portail, `Diagnostics > Authentication`, rejet | Déclarés hors preuve visuelle ; seule la preuve `radtest` existe |
| AP non capturé | Configuration D-Link décrite p. 40-41 | Reprise comme configuration déclarée, sans capture inventée |
| Problèmes DHCP / portail / LDAP | Conclusion p. 50, sans détail | Documentés comme difficultés déclarées |

## Fiche 10 — Traçabilité

- **Document de référence** : mémoire de Licence Professionnelle LP-ASR
  2024-2025, 60 pages, 2 440 603 octets, SHA-256
  `01596f3b0ad6721e0617f6914fc71c06291eae3128a2e9cb204de7ac850523b5`. Le PDF
  source n’est **pas copié dans le dépôt** (noms d’auteurs et de tiers,
  secrets de laboratoire).
- **Version publiée** :
  `document/memoire-licence-authentification-pfsense-ldap-freeradius-anonymise.pdf`,
  60 pages, 2 496 112 octets, SHA-256
  `76bce938fe38e6d9eca07b7928f6debb6754586827f4a9f54620d0c269013eee`.
  Anonymisation par PyMuPDF : pieds de page des 60 pages remplacés par
  `Mémoire de Licence Professionnelle — LP-ASR 2024-2025` ; pages 1-2 réécrites
  (titre `MÉMOIRE DE LICENCE PROFESSIONNELLE`, dédicaces et remerciements
  génériques sans aucun nom) ; tableau des intervenants (page 54 du PDF)
  remplacé par des rôles neutres ; lignes de secrets remplacées par
  `[masqué]` / `[masquée]` aux pages 44-48 et 51 ; images XObject des pages 31,
  35, 40, 45, 46 et 47 remplacées par leurs versions assainies (pas d’image
  originale résiduelle) ; métadonnées auteur vidées, titre/sujet/mots-clés avec
  « Licence Professionnelle », XMP supprimé. Contrôle par extraction textuelle
  (`pdftotext`) : aucune occurrence des noms d’auteurs, de tiers ou des secrets ;
  60 occurrences de « Mémoire de Licence Professionnelle » (une par page).
- **Captures (21 fichiers dans `screenshots/`)** : de
  `01-organigramme-cadre-institutionnel.png` à
  `21-diagramme-gantt-planning.png`, correspondant aux figures 1, 3, 6 à 12,
  15 à 27 du mémoire ; figures 9 et 10 assemblées en une capture composite
  (06), figures 2, 4, 5, 13 et 14 exclues. Toutes ≥ 800 px de large et
  ≥ 400 px de haut (minimum : capture 11, 1916 × 475 px). Masquages vérifiés
  visuellement sur les captures 07, 10, 11 et 12.
- **Configurations (12 fichiers dans `configs/`)** :
  `netplan-ldap-srv.yaml`, `netplan-radius-srv.yaml`, `openldap-base.ldif`,
  `openldap-utilisateurs-exemple.ldif`, `openldap-groupes.ldif`,
  `freeradius-mods-ldap.conf`, `freeradius-clients.conf`,
  `freeradius-site-default.conf`, `pfsense-interfaces-dhcp.md`,
  `pfsense-pare-feu.md`, `pfsense-portail-captif.md`, `ap-dlink-ssid.md`.
  Aucun secret réel.
- **Scripts (12 fichiers dans `scripts/`)** : douze scripts bash
  (`01-preparer-serveur-ldap.sh` à
  `12-generer-secret-partage.sh`), tous vérifiés par `bash -n` (OK). Les
  secrets passent par des variables d’environnement, une saisie interactive
  ou `openssl rand`.
- **Extraits de synthèse (3 fichiers dans `logs/`)** :
  `01-extrait-installation-serveurs-reseau.log`,
  `02-extrait-configuration-ldap-freeradius.log`,
  `03-extrait-tests-pfsense-portail-captif.log`. Ce sont des synthèses
  rédigées, pas des journaux d’exécution bruts. Provenance et empreintes :
  [`../logs/00-source.txt`](../logs/00-source.txt).
- **Schéma** : `schemas/architecture.svg` (thème sombre rouge pfSense / bleu
  acier / ambre, distinct des fiches précédentes) rendu en PNG 1440 × 1000 via
  Chromium headless et vérifié visuellement.
- **Publication** : fiche `21-17` **Projet de Licence** publiée le 25 décembre
  2026 dans `sysadmin-lab`, catégorie *Projets personnels & académiques*
  (`21-projets-personnels`), enrichie le 29 décembre 2026 avec le PDF anonymisé
  du mémoire de Licence et `logs/00-source.txt`. Le PDF source reste hors
  dépôt. Contrôles : `python3 tools/check_projects.py 17-implmentation --strict`
  (0 erreur, 0 avertissement) et `python3 bin/verifier_catalogue.py` (catalogue
  cohérent).
