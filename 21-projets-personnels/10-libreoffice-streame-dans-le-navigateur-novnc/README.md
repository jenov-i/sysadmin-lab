# LibreOffice streamé dans le navigateur — Docker, X11 et noVNC

## Objectif

Répondre au besoin d’un ministère à Brazzaville qui exploite LibreOffice
(Writer, Calc, Impress, Draw) sur des centaines de postes Windows : au lieu
d’installer et de maintenir la suite bureautique sur chaque PC, elle est
encapsulée dans un **conteneur Docker** sur un serveur Ubuntu central, puis
diffusée aux agents dans leur navigateur (Chrome ou Edge) via **Xvfb, XFCE4,
x11vnc et noVNC**. Les bénéfices annoncés dans le rapport sont l’absence
d’installation côté client, l’isolation applicative, la mise à jour
centralisée, la reproductibilité de l’image et le cloisonnement du réseau
VMware Host-Only. Aucun logiciel n’est déployé sur les postes agents.

## Environnement

| Élément | Détail |
|---|---|
| Cadre | Rapport de projet CFI-CIRAS, M1 STI 2026, « Virtualisation et Streaming d’Applications Métiers », 23 pages (18 juillet 2026) — [PDF source](document/Projet4_Docker_LibreOffice.pdf) |
| Hyperviseur | VMware Workstation, réseau Host-Only **VMnet1** `192.168.50.0/24` (masque `255.255.255.0`, DHCP désactivé, hôte `192.168.50.1`) |
| Machine 1 — serveur | Ubuntu Server 22.04 LTS, `192.168.50.10/24`, 2 Go de RAM minimum (4 Go recommandé), 2 vCPU, disque 20 Go ; Docker Engine, noVNC, x11vnc, Xvfb, XFCE4, LibreOffice 7.3, UFW |
| Machine 2 — Client 1 | Windows 10/11, `192.168.50.20/24`, passerelle et DNS `192.168.50.1`, Chrome / Microsoft Edge |
| Machine 3 — Client 2 | Windows 10/11, `192.168.50.30/24`, passerelle et DNS `192.168.50.1`, Chrome / Microsoft Edge |
| Ports | `22/TCP` SSH (administration depuis `192.168.50.0/24`) · `6080/TCP` noVNC WebSocket (clients → serveur) · `5900/TCP` VNC brut (réservé à `192.168.50.1`) |
| Logiciels | Docker Engine + plugin Compose (dépôt officiel), Xvfb, XFCE4, x11vnc, novnc, websockify, LibreOffice 7.3 avec paquets français, UFW |
| Variante annexe | X11 forwarding SSH (`X11Forwarding yes`, `xauth`) avec MobaXterm, Xming ou VcXsrv (chapitre 11, page 23) |
| Secrets | Aucun identifiant, mot de passe ni clé dans le rapport ou les livrables publiés |

## Architecture

![Architecture de la diffusion LibreOffice : réseau VMnet1, chaîne UFW → websockify/noVNC → x11vnc → Xvfb → XFCE4 → LibreOffice et variante X11](schemas/architecture.png)

Source vectorielle : [`schemas/architecture.svg`](schemas/architecture.svg).
Configurations extraites dans [`configs/`](configs/), scripts de reprise dans
[`scripts/`](scripts/).

```
Machine 2 (Windows .20)                 Machine 3 (Windows .30)
Chrome / Edge                           Chrome / Edge
   │ http://192.168.50.10:6080/vnc.html?autoconnect=1&resize=scale
   └───────────────────┬────────────────────┘
                       ▼  VMnet1 Host-Only 192.168.50.0/24
Machine 1 — Ubuntu Server 22.04 LTS · 192.168.50.10
   UFW : deny incoming · 6080/TCP depuis .0/24 · 5900/TCP depuis .1 · 22/TCP admin
   └── Conteneur Docker « appmetier » (image appmetier-libreoffice:1.0)
        websockify / noVNC 6080 ──► x11vnc :1 (5900) ──► Xvfb :1 (1280x720x24)
                                                          └── XFCE4 (fr_FR.UTF-8)
                                                               └── LibreOffice Writer 7.3
   Volume app_data → /root/Documents · /usr/share/fonts · shm 512 Mo
Variante X11 : client Windows (MobaXterm/Xming/VcXsrv) ── SSH 22 + X11 forwarding ──► libreoffice --writer
```

## Étapes clés

1. **Réseau VMware Host-Only** — VMnet1 en `192.168.50.0`, DHCP désactivé,
   trois VM (serveur Ubuntu `.10`, clients Windows `.20` et `.30`). Fichier
   d’infrastructure du labo : voir captures 03 et 04 ; extrait :
   [`logs/01-extrait-reseau-vmware-netplan.log`](logs/01-extrait-reseau-vmware-netplan.log).
2. **Ubuntu Server 22.04 et Netplan** — installation avec OpenSSH, puis
   `/etc/netplan/net-config.yaml` : `renderer: networkd`, `ens33`, `dhcp4: no`,
   `192.168.50.10/24`, DNS `8.8.8.8` et `1.1.1.1` ; `netplan apply`, `ip a`,
   `ping 192.168.50.1` ; mise à jour et outils (`curl`, `wget`, `git`,
   `net-tools`). Fichier :
   [`configs/netplan-net-config.yaml`](configs/netplan-net-config.yaml) ;
   script : [`scripts/01-preparer-systeme.sh`](scripts/01-preparer-systeme.sh) ;
   captures 05 et 06.
3. **Docker Engine et Compose** — installation depuis le dépôt officiel
   (clé GPG, `docker-ce`, `docker-ce-cli`, `containerd.io`,
   `docker-buildx-plugin`, `docker-compose-plugin`), ajout de l’utilisateur au
   groupe `docker`, activation de `docker` et `containerd`, test
   `docker run hello-world`, contrôle `docker compose version`. Script :
   [`scripts/02-installer-docker.sh`](scripts/02-installer-docker.sh) ;
   captures 07, 08 et 09 ; extrait :
   [`logs/02-extrait-docker-images-compose.log`](logs/02-extrait-docker-images-compose.log).
4. **Image conteneur LibreOffice** — répertoire de travail `~/LibreOffice`,
   Dockerfile basé sur `ubuntu:22.04` (XFCE4, x11vnc, xvfb, novnc, websockify,
   LibreOffice et localisation française, `DISPLAY=:1`,
   `SCREEN_GEOMETRY=1280x720x24`, `VNC_PORT=5900`, `NOVNC_PORT=6080`,
   `TZ=Africa/Brazzaville`), puis `start.sh` qui lance Xvfb, XFCE4,
   LibreOffice Writer, x11vnc et websockify. Fichiers :
   [`configs/Dockerfile`](configs/Dockerfile) et
   [`configs/start.sh`](configs/start.sh) ; captures 10, 11 et 12.
5. **Construction et lancement** — `docker build -t appmetier-libreoffice:1.0 .`
   puis `docker run -d --name appmetier -p 6080:6080 -p 5900:5900
   --shm-size=512m --restart unless-stopped appmetier-libreoffice:1.0`, ou
   `docker compose build --no-cache` / `docker compose up -d --build`.
   Fichier : [`configs/docker-compose.yml`](configs/docker-compose.yml) ;
   script : [`scripts/03-construire-lancer-conteneur.sh`](scripts/03-construire-lancer-conteneur.sh) ;
   capture 13.
6. **Docker Compose déclaratif** — service `appmetier`, build local, image
   `appmetier-libreoffice:1.0`, `restart: always`, `stop_grace_period: 30s`,
   ports `6080` et `5900`, `shm_size: 512mb`, volume `app_data` vers
   `/root/Documents`, montage `/usr/share/fonts`, réseau bridge `appnet`,
   healthcheck `curl -f http://localhost:6080` (30 s / 10 s / 5 essais /
   30 s). Commandes `up -d`, `down`, `logs -f`, `restart`, `ps`,
   `build --no-cache`. Captures 14 et 15.
7. **Pare-feu UFW** — `deny incoming`, `allow outgoing`, `22/tcp` depuis
   `192.168.50.0/24`, `6080/tcp` depuis `192.168.50.0/24`, `5900/tcp` depuis
   `192.168.50.1` seulement, `ufw --force enable` puis `ufw status verbose`.
   Fichier : [`configs/ufw-regles.sh`](configs/ufw-regles.sh) ; capture 16.
8. **Clients Windows et accès navigateur** — adressage statique `.20`/`.30`,
   `ping 192.168.50.10`, `Test-NetConnection -ComputerName 192.168.50.10
   -Port 6080`, ouverture de `http://192.168.50.10:6080/vnc.html`
   (`?autoconnect=1&resize=scale`), clic sur Connect, session XFCE4 +
   LibreOffice Writer. Captures 17 à 20 ; extrait :
   [`logs/03-extrait-acces-clients-tests-x11.log`](logs/03-extrait-acces-clients-tests-x11.log).
9. **Validation, dépannage et variante X11** — checklist (`docker ps`,
   `ss -tlnp | grep 6080`, pings, `curl`, logs, processus `soffice`), remèdes
   (`--shm-size=1g`, `sleep 5`, `DISPLAY=:1 libreoffice --writer`,
   `setxkbmap fr`), commandes `docker exec`, `docker stats`, reconstruction,
   puis X11 forwarding SSH avec MobaXterm/Xming/VcXsrv. Fichier :
   [`configs/sshd-x11-forwarding.conf`](configs/sshd-x11-forwarding.conf) ;
   script : [`scripts/04-verifier-streaming.sh`](scripts/04-verifier-streaming.sh) ;
   captures 21 à 23.

## Résultat prouvé

Le rapport de 23 pages a été rendu intégralement en 23 captures fidèles à
120 dpi (993 × 1404 px), une par page, dans l’ordre du document. Les copies
d’écran qu’il contient (Docker, Compose, build, navigateur) sont donc
publiées telles qu’elles figurent dans le PDF source. Le PDF original est
joint dans [`document/Projet4_Docker_LibreOffice.pdf`](document/Projet4_Docker_LibreOffice.pdf).

| Capture | Ce que la page documente |
|---|---|
| ![Couverture](screenshots/01-couverture.png) | Page 1 — page de garde CFI-CIRAS M1 STI 2026 : virtualisation et streaming d’applications métiers, environnement VMware/Ubuntu/Docker, réseau `192.168.50.0/24` |
| ![Présentation et objectifs](screenshots/02-presentation-besoins.png) | Page 2 — besoin du ministère (centaines de PC), encapsulage Docker de LibreOffice, tableau des bénéfices (zéro installation, isolation, mise à jour centralisée, sécurité réseau, reproductibilité) |
| ![Architecture réseau VMware](screenshots/03-architecture-vmware.png) | Page 3 — tableau des trois machines (`.10`, `.20`, `.30`, 2 Go / 2 vCPU) et ports réseau 5900, 6080, 22 |
| ![Configuration VMware](screenshots/04-configuration-vmware.png) | Page 4 — configuration de VMnet1 Host-Only (sous-réseau `.50.0`, DHCP désactivé), création de la VM Ubuntu (2048 Mo minimum, 2 vCPU, 20 Go, ISO 22.04) et des VM Windows |
| ![Préparation Ubuntu](screenshots/05-preparation-ubuntu.png) | Page 5 — installation d’Ubuntu Server 22.04, interface `ens33`, fichier Netplan `net-config.yaml` : `192.168.50.10/24`, DNS `8.8.8.8` et `1.1.1.1` |
| ![Mise à jour du système](screenshots/06-mise-a-jour-systeme.png) | Page 6 — `apt update && apt upgrade -y` et installation de `curl`, `wget`, `git`, `net-tools` |
| ![Installation Docker](screenshots/07-installation-docker.png) | Page 7 — dépôt officiel Docker : retrait des anciennes versions, clé GPG, dépôt apt, installation de Docker Engine et du plugin Compose |
| ![Docker hello-world](screenshots/08-docker-hello-world.png) | Page 8 — copie d’écran `docker run hello-world` (digest `sha256:c3cbe1cc…0178`) et `systemctl status docker` actif depuis le 29/06/2026 14:56:54 UTC, PID 1169, 20 tâches, 898,1 Mo |
| ![Docker Compose version](screenshots/09-docker-compose-version.png) | Page 9 — commande `docker compose version` ; la capture affiche `v5.3.1` alors que le texte annonce `v2.x.x` (écart consigné) |
| ![Dockerfile LibreOffice](screenshots/10-dockerfile-libreoffice.png) | Page 10 — chapitre 4 et Dockerfile : base `ubuntu:22.04`, paquets XFCE4/X11/noVNC/LibreOffice, variables `DISPLAY=:1`, `SCREEN_GEOMETRY=1280x720x24`, ports 5900 et 6080 |
| ![Suite du Dockerfile](screenshots/11-dockerfile-suite.png) | Page 11 — fin du Dockerfile (`COPY start.sh`, `EXPOSE 5900 6080`, `CMD`) et début du script `start.sh` (Xvfb, XFCE4, LibreOffice, x11vnc) |
| ![Script start.sh](screenshots/12-script-start-sh.png) | Page 12 — fin du `start.sh` imprimé, copie nano d’une variante à 5 étapes (valeurs par défaut, x11vnc `-bg`, message `[OK]`) et commandes `docker build` / `docker run` |
| ![Build et lancement](screenshots/13-build-et-lancement.png) | Page 13 — `docker compose build --no-cache` : avertissement clé `version` obsolète, build 1075,4 s (11/11), image `appmetier-libreoffice:1.0` ; `docker ps` : conteneur `e9eccdb96881`, ports 5900 et 6080, `Up 5 seconds (health: starting)` |
| ![Docker Compose YAML](screenshots/14-docker-compose-yml.png) | Page 14 — introduction de Docker Compose et début du `docker-compose.yml` (service `appmetier`, build, image, redémarrage, ports, environnement, volume) |
| ![Docker Compose nano](screenshots/15-docker-compose-nano.png) | Page 15 — copie nano du `docker-compose.yml` (GNU nano 6.2), healthcheck `curl http://localhost:6080`, tableau des commandes Compose et note `restart: unless-stopped` |
| ![Règles UFW](screenshots/16-ufw-regles.png) | Page 16 — activation d’UFW, autorisations `22/tcp` et `6080/tcp` depuis `192.168.50.0/24`, `5900/tcp` depuis `192.168.50.1`, vérifications `ping` et `ss -tlnp` |
| ![Configuration clients Windows](screenshots/17-clients-windows-config.png) | Page 17 — adressage statique des deux clients Windows (`.20` et `.30`, masque `255.255.255.0`, passerelle et DNS `192.168.50.1`) et procédure de configuration de la carte VMnet1 |
| ![Client Windows](screenshots/18-client-windows.png) | Page 18 — copie d’écran du bureau Client2 (Edge et Chrome, horloge 01:24 le 18/07/2026), tests `ping` et `Test-NetConnection` port 6080, URL noVNC |
| ![Connexion noVNC](screenshots/19-novnc-connexion.png) | Page 19 — deux copies d’écran : page de connexion noVNC (`192.168.50.10:6080/vnc.html`) puis session XFCE4 avec LibreOffice Writer 7.3 en français (horloge 00:35 le 18/07/2026) |
| ![LibreOffice dans noVNC](screenshots/20-novnc-libreoffice.png) | Page 20 — LibreOffice Writer affiché dans l’onglet noVNC `5271ccb28151 - noVNC`, fenêtre maximisée, horloge 00:43 le 18/07/2026 |
| ![Checklist de validation](screenshots/21-checklist-validation.png) | Page 21 — checklist de validation (conteneur, port 6080, pings, `curl`, logs, processus `soffice`, navigateurs clients), problèmes fréquents et solutions, commandes de diagnostic |
| ![Commandes de diagnostic](screenshots/22-diagnostic-commandes.png) | Page 22 — fin des commandes de diagnostic : `docker compose down`, `docker rmi appmetier-libreoffice:1.0`, `docker compose up -d --build` |
| ![Variante X11](screenshots/23-variante-x11.png) | Page 23 — chapitre 11 : X11 forwarding dans `sshd_config` (`X11Forwarding yes`, `X11DisplayOffset 10`, `X11UseLocalhost no`, `xauth`), clients Xming/MobaXterm/VcXsrv et procédure MobaXterm |

Valeurs et sorties documentées dans le rapport (copies d’écran ci-dessus) :

| Élément | Valeur documentée |
|---|---|
| Réseau | VMnet1 Host-Only `192.168.50.0/24`, DHCP désactivé, hôte `.1` ; VM1 `.10`, VM2 `.20`, VM3 `.30` |
| Docker Engine | service `docker.service` actif (`running`) depuis le lundi 29 juin 2026 14:56:54 UTC, 2 semaines et 4 jours au moment de la capture, Main PID 1169 (`dockerd`), 20 tâches, 898,1 Mo, CPU 7 min 20,730 s, CGroup `/system.slice/docker.service` (p. 8) |
| Image hello-world | `hello-world:latest`, téléchargée, digest `sha256:c3cbe1cc1aa588a64951ac6286e0df7b27fe2e6324b1001c619bb358770c0178` (p. 8) |
| Docker Compose | `Docker Compose version v5.3.1` sur la capture (p. 9) ; le texte annonce `v2.x.x` |
| Build Compose | `docker compose build --no-cache` : `Building 1075.4s (11/11) FINISHED`, image `appmetier-libreoffice:1.0` construite, avertissement `the attribute 'version' is obsolete` (p. 13) |
| Conteneur | `e9eccdb96881`, image `appmetier-libreoffice:1.0`, commande `/start.sh`, `Up 5 seconds (health: starting)`, ports `0.0.0.0:5900->5900`, `0.0.0.0:6080->6080` (p. 13) |
| Session noVNC | Chrome sur le client, `192.168.50.10:6080/vnc.html` ; XFCE4 et LibreOffice Writer 7.3 en français (p. 19–20) ; horloges de session 00:35 puis 00:43 le 18 juillet 2026 ; horloge Windows Client2 01:24 le 18/07/2026 (p. 18) |
| Checklist (p. 21) | Attendu : conteneur appmetier `Up`, `0.0.0.0:6080 LISTEN`, pings `.20`/`.30` à 4 paquets reçus, `curl localhost:6080` retourne du HTML, logs sans erreur critique, processus `soffice` visible, bureau XFCE + LibreOffice sur les deux clients |
| Statut de preuve | Les copies d’écran prouvent `docker run hello-world`, l’état de `docker.service`, la version Compose, le build, `docker ps`, le bureau noVNC et LibreOffice 7.3 dans Chrome. Les autres lignes de la checklist (pings, `curl`, `ss`, `ps aux`, logs) sont des **attendus** du rapport, pas des sorties jointes ; aucun journal d’exécution horodaté séparé n’est fourni |

Journaux de synthèse (extraits du rapport, sans secret ni chemin local) :

- [`logs/01-extrait-reseau-vmware-netplan.log`](logs/01-extrait-reseau-vmware-netplan.log) — architecture, VMnet1, adressage, ports, VMware, Netplan.
- [`logs/02-extrait-docker-images-compose.log`](logs/02-extrait-docker-images-compose.log) — Docker Engine, hello-world, Compose, image, build, conteneur, UFW.
- [`logs/03-extrait-acces-clients-tests-x11.log`](logs/03-extrait-acces-clients-tests-x11.log) — clients Windows, accès noVNC, sessions, checklist et variante X11.

## Problèmes rencontrés

| Problème / écart constaté | Détail dans le rapport | Correctif ou précaution |
|---|---|---|
| Version de Docker Compose | Le texte attend `Docker Compose version v2.x.x`, la capture de la page 9 affiche `v5.3.1` | Relever la version réellement installée et aligner le texte ; ne pas figer une version sans la vérifier |
| Directive de redémarrage | `docker-compose.yml` et la copie nano (p. 15) indiquent `restart: always`, tandis que l’encadré « disponibilité » cite `restart: unless-stopped` ; le `docker run` de la page 12 utilise `unless-stopped` | Choisir une seule politique (`unless-stopped` est cohérent avec le `docker run`) et corriger l’autre occurrence |
| `start.sh` : texte et capture divergent | Le script imprimé (p. 11–12) comporte 2 étapes et des variables nues ; la copie nano (p. 12) montre 5 étapes, `${SCREEN_GEOMETRY:-1280x720x24}`, `sleep 2`, `x11vnc -bg`, un message `[OK]` et des valeurs par défaut `${NOVNC_PORT:-6080}` / `${VNC_PORT:-5900}` | Retenir la version exécutée (celle de la capture) et la publier comme référence ; la variante imprimée est signalée dans `configs/start.sh` |
| Clé `version` obsolète | Le build de la page 13 affiche `WARN ... The attribute 'version' is obsolete, it will be ignored` | Supprimer `version: '3.8'` du compose et rejouer le build |
| Healthcheck sans `curl` | Le compose teste `curl -f http://localhost:6080` ; `curl` n’est pas installé dans le Dockerfile imprimé en pages 10–11 | Ajouter `curl` dans l’image ou remplacer le healthcheck par un outil présent dans l’image |
| Montage `/usr/share/fonts` ambigu | Le compose (p. 14) et la copie nano (p. 15) écrivent un seul chemin sans source:destination | Déclarer un volume ou un bind mount explicite avec des droits vérifiés |
| Durée de build supérieure à l’annonce | Le commentaire annonce 5 à 15 min, la capture mesure 1075,4 s (environ 18 min) | Prévoir une marge ou un cache de build ; l’annonce de durée n’est qu’indicative |
| Healthcheck en cours au démarrage | `docker ps` affiche `Up 5 seconds (health: starting)` immédiatement après le build | Attendre `healthy` avant de conclure au bon fonctionnement ; le healthcheck a un `start_period` de 30 s |
| Accès non chiffré et non authentifié | Navigateur marque « Non sécurisé » (HTTP) ; `x11vnc -nopw` et noVNC sans authentification décrite | Rester sur le réseau Host-Only de laboratoire ; en production placer un reverse proxy TLS et une authentification devant 6080 |
| Numérotation des chapitres | Le rapport passe du chapitre 8 (tests) au chapitre 11 (variante X11), sans chapitres 9–10 | Renuméroter le document ou ajouter les chapitres manquants avant diffusion |
| Ancienne source écartée | La fiche antérieure citait un guide de 17 pages ; la refonte s’appuie uniquement sur le PDF de 23 pages fourni | Trace du remplacement en fiche 10 de l’audit |

## Durée et publication

- **Source** : `Projet4_Docker_LibreOffice.pdf`, 23 pages,
  1 518 735 octets, SHA-256
  `eba798faa9f844f959e8b27a40147cb706ac50233168cf22dadc82830951fc11`,
  créé le 18 juillet 2026 00:44:12 WAT avec ONLYOFFICE 9.3.1.8 ; copie
  publiée dans [`document/`](document/). Les copies d’écran internes sont
  datées du 29 juin 2026 (Docker) et du 18 juillet 2026 (build, clients,
  sessions noVNC, horloge Windows 01:24).
- **Durée** : le rapport ne donne pas de durée globale du projet ; seule la
  durée du build est imprimée (1 075,4 s). La refonte de cette fiche
  (23 rendus de pages, 6 configurations, 4 scripts, 3 journaux, schéma,
  README et audit) a été réalisée le 23 décembre 2026.
- **Publication** : fiche initialement publiée le 22 décembre 2026 dans
  `sysadmin-lab`, catégorie *Projets personnels & académiques*
  (`21-projets-personnels`), puis refondue le 23 décembre 2026 sur la base
  du rapport de 23 pages, PDF source joint.
- **Auteur de la fiche** : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- **Suite possible** : supprimer la clé `version`, fiabiliser le healthcheck,
  ajouter TLS et authentification devant noVNC, tester la charge multi-agents
  et documenter une vraie campagne de mesures avec journaux horodatés.
