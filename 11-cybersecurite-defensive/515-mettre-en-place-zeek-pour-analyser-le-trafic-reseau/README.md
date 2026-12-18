# Mettre en place Zeek pour analyser le trafic réseau

## Objectif

Installer un analyseur de trafic réseau Zeek sur `lab-linux-02`, l'alimenter
avec du trafic réel émis depuis `lab-linux-01`, puis écrire quatre détections
maison qui transforment les journaux Zeek en notices exploitables : scanner
Nikto, lecture de fichiers sensibles, requête DNS d'exfiltration et rafale de
connexions SSH.

Le projet prouve les deux côtés : le trafic légitime ne produit **aucune
notice**, le trafic suspect déclenche **les cinq notices attendues**, et les
journaux natifs (`conn.log`, `http.log`, `dns.log`, `ssh.log`, `notice.log`)
restent lisibles et exploitables.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | VMware Workstation 17, réseau `vmnet8` 192.168.99.0/24 |
| Capteur | `lab-linux-02` — Ubuntu 22.04.5 LTS, 2 vCPU, 2,9 Go de RAM, `ens33` 192.168.99.12/24 |
| Source du trafic | `lab-linux-01` — 192.168.99.11 |
| Hors périmètre | `lab-linux-03` — 192.168.99.13 (aucun flux de test vers le capteur) |
| Poste d'administration | 192.168.99.1 (SSH vers les VM ; exclu de la détection de rafale SSH) |
| Moteur réseau | Zeek 9.0.2-0, paquet openSUSE OBS `security:/zeek` pour Ubuntu 22.04 |
| Mode | `standalone` via ZeekControl, capture sur `ens33`, unité systemd `zeek.service` |
| Services réels sur `.12` | Apache 2.4 sur :80, OpenSSH sur :22, dnsmasq de labo sur :53 |
| DNS de labo | `www.lab.test` et `exfil.lab.test` → 192.168.99.12 (dnsmasq sur 192.168.99.12:53) |
| Détections maison | `configs/lab-detection.zeek`, 4 événements, 4 types de notice `LAB::*` |
| Journaux | `/opt/zeek/logs/current/` : `conn`, `http`, `dns`, `ssh`, `notice`, `stats`, `ssl`, `files`, `weird`… |
| Coexistence | Suricata 6.0.4 (projet 11-514) reste actif sur la même interface sans conflit |

## Architecture

![Architecture du capteur Zeek](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg).

Zeek écoute `ens33` en mode standalone et charge `site/local.zeek`, qui importe
`lab-detection.zeek`. Les paquets arrivent surtout de `lab-linux-01` : requêtes
HTTP vers Apache, requêtes DNS vers le résolveur dnsmasq et connexions SSH.
Zeek écrit ses journaux natifs, et le script maison ajoute une notice dans
`notice.log` dès qu'un signal suspect est reconnu.

## Étapes clés

1. **État initial** sur les trois VM : Zeek absent des dépôts Ubuntu par défaut,
   aucun dossier `/opt/zeek`, Apache et SSH déjà actifs sur `lab-linux-02`
   ([`scripts/01-etat-initial.sh`](scripts/01-etat-initial.sh),
   [journal 01](logs/01-etat-initial-lab-linux-02.log)).
2. **Installation de Zeek** 9.0.2 depuis le dépôt officiel OBS
   `security:/zeek`, clé GPG importée et vérifiée
   ([`scripts/02-installer-zeek.sh`](scripts/02-installer-zeek.sh),
   [journal 02](logs/02-installation-zeek.log)).
3. **Préparation de la cible** : dnsmasq limité à 192.168.99.12:53 avec deux
   zones de test, sans toucher au résolveur système `127.0.0.53`
   ([`configs/dnsmasq-lab.conf`](configs/dnsmasq-lab.conf),
   [`scripts/03-preparer-cible.sh`](scripts/03-preparer-cible.sh),
   [journal 03](logs/03-preparation-cible.log)).
4. **Configuration Zeek** : `node.cfg` sur `ens33`, réseau 192.168.99.0/24,
   chargement de `lab-detection.zeek`, contrôle syntaxique `zeek -b`,
   déploiement `zeekctl deploy`, unité `zeek.service` activée au démarrage
   ([`configs/lab-detection.zeek`](configs/lab-detection.zeek),
   [`scripts/04-configurer-zeek.sh`](scripts/04-configurer-zeek.sh),
   [journal 04](logs/04-configuration-zeek.log)).
5. **Campagne de test** depuis `lab-linux-01` : deux GET légitimes et un DNS
   `www.lab.test`, puis `GET /.env`, `User-Agent: Nikto/2.5.0`,
   `GET /.git/config`, requête `exfil.lab.test` et six connexions SSH en moins
   de dix secondes ([`scripts/05-generer-trafic.sh`](scripts/05-generer-trafic.sh),
   [journal 05](logs/05-campagne-test.log)).
6. **Lecture des journaux** : notices horodatées, requêtes HTTP et DNS,
   comptage des connexions par port, états SSH
   ([`scripts/06-verifier-journaux.sh`](scripts/06-verifier-journaux.sh),
   [journal 06](logs/06-verification-journaux.log)).
7. **Vérification finale** : service actif et activé au boot, syntaxe des
   scripts, journaux produits, pertes à zéro
   ([`scripts/07-verification-finale.sh`](scripts/07-verification-finale.sh),
   [journal 07](logs/07-verification-finale.log)).

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![Zeek actif](screenshots/01-zeek-actif.png) | Zeek 9.0.2 actif et activé au boot, processus sur `ens33`, réseau 192.168.99.0/24, 16 journaux, 0 perte, 5 notices LAB |
| ![Script de détection](screenshots/02-script-detection.png) | Le script `lab-detection.zeek` : événements, types de notice, conditions des 4 règles, exclusion de l'admin, syntaxe valide |
| ![Notices](screenshots/03-notices-labo.png) | Les 5 notices LAB horodatées et leur comptage par type |
| ![HTTP et DNS](screenshots/04-http-dns.png) | `http.log` : 5 requêtes de `.11` (dont Nikto et `/.env`), `dns.log` : `www.lab.test` et `exfil.lab.test` |
| ![SSH et flux](screenshots/05-ssh-connexions.png) | `conn.log` par port, 6 connexions SSH et leurs états, 6 sessions `ssh.log`, notice `SSH_Burst` |
| ![Configuration et journaux](screenshots/06-config-journaux.png) | Configuration finale, service `active/enabled`, syntaxe OK, fichiers de journaux, 0 paquet perdu, 5 notices LAB |

**Mesures relevées (campagne du 18/12/2026, 11:06:48 → 11:06:50)**

| Trafic envoyé depuis `lab-linux-01` | Comportement attendu | Observé |
|---|---|---|
| `GET /` et `GET /index.html` | 0 notice | **0 notice** (2 requêtes dans `http.log`) |
| DNS `www.lab.test` | 0 notice | **0 notice** (`dns.log`) |
| `GET /.env` (Apache 404) | 1 notice `LAB::Sensitive_Path` | 1 notice |
| `GET /` avec `User-Agent: Nikto/2.5.0` | 1 notice `LAB::Scan_Web_Nikto` | 1 notice |
| `GET /.git/config` (Apache 404) | 1 notice `LAB::Sensitive_Path` | 1 notice |
| DNS `exfil.lab.test` | 1 notice `LAB::DNS_Exfiltration` | 1 notice |
| 6 connexions SSH vers `.12:22` en moins de 10 s | 1 notice `LAB::SSH_Burst` (seuil 5) | 1 notice |
| **Total trafic suspect** | **5 notices LAB** | **5 notices LAB** |
| Pertes de paquets | 0 | **0** (`pkts_dropped` dans `stats.log`) |

Détail des journaux natifs : `http.log` contient les 5 requêtes HTTP de `.11`
(dont les deux GET légitimes) ; `dns.log` contient les deux requêtes DNS de
`.11` ; `conn.log` compte 6 connexions vers :22, 5 vers :80 et 2 vers :53 depuis
`.11`. Les champs `auth_success` et `auth_attempts` de `ssh.log` valent `-` et
`0` : OpenSSH 8.9 chiffre l'échange d'authentification, Zeek voit les sessions
mais pas leur résultat. C'est pourquoi la détection SSH maison s'appuie sur les
connexions TCP de `new_connection`, et non sur les échecs d'authentification.

Journaux détaillés :

- [État initial — lab-linux-01](logs/01-etat-initial-lab-linux-01.log), [02](logs/01-etat-initial-lab-linux-02.log), [03](logs/01-etat-initial-lab-linux-03.log)
- [Installation de Zeek](logs/02-installation-zeek.log)
- [Préparation DNS de la cible](logs/03-preparation-cible.log)
- [Configuration et déploiement Zeek](logs/04-configuration-zeek.log)
- [Campagne de trafic](logs/05-campagne-test.log)
- [Vérification des journaux](logs/06-verification-journaux.log)
- [Vérification finale](logs/07-verification-finale.log)

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| Zeek absent des dépôts Ubuntu 22.04 (`Candidate: (none)`) | Le paquet n'est pas distribué par Ubuntu | Dépôt officiel openSUSE OBS `security:/zeek` + clé GPG |
| Première règle Nikto silencieuse | Zeek 9 normalise le nom d'en-tête en majuscules (`USER-AGENT`) | Motif insensible à la casse `[Uu][Ss]...` sur le nom et la valeur |
| La policy SSH intégrée ne produit aucune notice | OpenSSH chiffre l'authentification : `ssh.log` affiche `auth_success=-`, `auth_attempts=0` | Détection maison sur rafale de connexions TCP vers :22 (≥ 5 en 10 s) |
| Auto-alerte SSH depuis le poste d'administration | Les scripts `vmexec`/`vmshot` ouvrent plusieurs SSH en rafale | Source `192.168.99.1` exclue de `SSH_Burst` |
| Aucun `dns.log` pour les requêtes de `.11` | Le client interroge le résolveur NAT `.2`, le trafic ne traverse pas `.12` | dnsmasq sur `192.168.99.12:53` avec deux zones de test |
| Notices `CaptureLoss::Too_Little_Traffic` sur un segment calme | Policy système de Zeek, pas une détection du labo | Filtrage des synthèses sur `^LAB::` et mention explicite dans l'audit |
| `zeek-cut` ne lit pas les journaux en tant que `test` | `/opt/zeek/logs` appartient à `root:zeek` | Lecture via `sudo bash -c` ou `vmexec` (root) |

## Durée et publication

- Durée : environ 55 minutes (relance des VM, installation Zeek 9.0.2, mise au
  point des règles sur les journaux réels, campagne, captures et schéma).
- Date de publication : 18 décembre 2026.
- Auteur : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- Suite possible : ajouter `zeekctl` en cluster manager/workers, brancher
  `notice.log`/`eve.json` vers un SIEM, charger des détections communautaires
  via `zkg` (JA3, détection de tunnelling DNS) et corréler avec les alertes
  Suricata du projet 11-514.
