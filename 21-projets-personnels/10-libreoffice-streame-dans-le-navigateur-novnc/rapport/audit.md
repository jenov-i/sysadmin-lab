# Rapport d’audit — LibreOffice streamé dans le navigateur (Docker, X11 et noVNC)

Projet `21-10` · *Projets personnels & académiques* · 22 décembre 2026, refondu le 23 décembre 2026

## Fiche 1 — Contexte et besoin

Un ministère à Brazzaville dispose d’applications de gestion métier et de
centaines de postes Windows. Installer et maintenir LibreOffice (Writer,
Calc, Impress, Draw) sur chaque poste est coûteux, source de versions
divergentes et difficile à mettre à jour. Le projet encapsule LibreOffice
dans un conteneur Docker sur un serveur Ubuntu central et le diffuse dans
le navigateur des agents via noVNC : aucun logiciel n’est installé sur les
postes, l’application est isolée de l’OS hôte, la mise à jour est
centralisée et le réseau VMware Host-Only contenus les flux.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Cadre | Projet CFI-CIRAS, M1 STI 2026, « Virtualisation et Streaming d’Applications Métiers », rapport de 23 pages (18 juillet 2026) |
| Hyperviseur | VMware Workstation, VMnet1 Host-Only `192.168.50.0/24`, DHCP désactivé, hôte `192.168.50.1` |
| Machine 1 — serveur | Ubuntu Server 22.04 LTS, `192.168.50.10`, 2 Go de RAM min. (4 Go recommandé), 2 vCPU, 20 Go ; Docker, noVNC, x11vnc, Xvfb, XFCE4, LibreOffice, UFW |
| Machine 2 — Client 1 | Windows 10/11, `192.168.50.20`, Chrome / Edge |
| Machine 3 — Client 2 | Windows 10/11, `192.168.50.30`, Chrome / Edge |
| Ports | 22/TCP SSH admin · 6080/TCP noVNC WebSocket · 5900/TCP VNC brut (interne) |
| Logiciels | Docker Engine + plugin Compose (dépôt officiel), Xvfb, XFCE4, x11vnc, novnc, websockify, LibreOffice 7.3 (l10n-fr, help-fr), UFW, xauth |
| Variante | X11 forwarding SSH (chapitre 11) avec MobaXterm, Xming ou VcXsrv |
| Livrables publiés | `README.md`, ce rapport, PDF source dans `document/`, 23 captures de pages, 1 schéma SVG/PNG, 6 fichiers de configuration, 4 scripts, 3 journaux de synthèse |
| Hors périmètre | Exposition Internet, authentification noVNC, reverse proxy TLS, haute disponibilité, dimensionnement multi-centaines de postes validé |

## Fiche 3 — Prérequis

1. VMware Workstation avec un switch Host-Only VMnet1 en `192.168.50.0/24`,
   sans DHCP ; trois VM : Ubuntu Server 22.04 LTS (`.10`, 2 Go min., 2 vCPU,
   20 Go) et deux Windows 10/11 (`.20` et `.30`).
2. ISO `ubuntu-22.04-live-server-amd64.iso` ; OpenSSH Server activé.
3. Accès Internet temporaire sur le serveur pour `apt`, le dépôt Docker et
   le téléchargement de l’image de base `ubuntu:22.04` et de l’image
   `hello-world`.
4. Chrome ou Microsoft Edge sur les postes clients ; PowerShell pour
   `Test-NetConnection`.
5. Aucun secret n’est nécessaire : le rapport ne contient ni mot de passe,
   ni clé, ni jeton.
6. Le laboratoire reste sur un réseau Host-Only, sans flux sortant vers
   Internet après l’installation.

## Fiche 4 — Architecture et flux

- **Trois machines** sur VMnet1 : le serveur Docker/noVNC (`192.168.50.10`)
  et deux clients Windows (`192.168.50.20`, `192.168.50.30`).
- **Chaîne de diffusion** : navigateur client → `http://192.168.50.10:6080/vnc.html`
  → UFW (6080/TCP autorisé depuis `192.168.50.0/24`) → conteneur
  `appmetier` : `websockify`/noVNC (6080) → `x11vnc` :1 (5900) → `Xvfb` :1
  (1280x720x24) → XFCE4 (`fr_FR.UTF-8`, `Africa/Brazzaville`) → LibreOffice
  Writer 7.3.
- **Persistance et ressources** : volume Docker `app_data` monté sur
  `/root/Documents`, montage `/usr/share/fonts`, `shm_size: 512mb`,
  healthcheck HTTP sur `localhost:6080`, réseau bridge `appnet`.
- **Variante** : X11 forwarding SSH (`X11Forwarding yes`, `X11DisplayOffset
  10`, `X11UseLocalhost no`, `xauth`) avec un client X11 Windows
  (MobaXterm recommandé, Xming ou VcXsrv).
- Schéma : [`../schemas/architecture.svg`](../schemas/architecture.svg) et
  [`../schemas/architecture.png`](../schemas/architecture.png).

```
Client Windows .20/.30 — Chrome/Edge
        │ HTTP/WebSocket 6080 (URL noVNC)
        ▼
VM1 Ubuntu 22.04 — 192.168.50.10 — UFW (22 admin, 6080 clients, 5900 hôte)
        │ bridge Docker appnet
        ▼
Conteneur appmetier — image appmetier-libreoffice:1.0
  websockify/noVNC :6080 → x11vnc :1/:5900 → Xvfb :1 → XFCE4 → LibreOffice 7.3
```

## Fiche 5 — Réseau VMware, Ubuntu et Netplan

- **VMnet1 Host-Only** : `192.168.50.0` / `255.255.255.0`, DHCP désactivé,
  pont vers l’hôte `192.168.50.1`. Adressage statique : serveur `.10`,
  Client 1 `.20`, Client 2 `.30`, passerelle et DNS `192.168.50.1` côté
  Windows.
- **VM Ubuntu** : type Linux/Ubuntu 64-bit, 2048 Mo minimum (4096 Mo
  recommandé), 2 vCPU, disque 20 Go, adaptateur VMnet1.
- **Netplan** ([`../configs/netplan-net-config.yaml`](../configs/netplan-net-config.yaml)) :
  `version: 2`, `renderer: networkd`, `ethernets.ens33`, `dhcp4: no`,
  `192.168.50.10/24`, DNS `8.8.8.8` et `1.1.1.1`. Commandes :
  `sudo netplan apply`, `ip a`, `ping -c 3 192.168.50.1`.
- **Mise à jour** : `apt update && apt upgrade -y`, puis `curl`, `wget`,
  `git`, `net-tools`. Script :
  [`../scripts/01-preparer-systeme.sh`](../scripts/01-preparer-systeme.sh) ;
  extrait : [`../logs/01-extrait-reseau-vmware-netplan.log`](../logs/01-extrait-reseau-vmware-netplan.log).
- Captures : pages 1 à 6, notamment `05-preparation-ubuntu.png` (Netplan) et
  `06-mise-a-jour-systeme.png`.

## Fiche 6 — Docker Engine, image et conteneur

- **Docker Engine** : dépôt officiel Docker (et non `docker.io`), clé GPG
  dans `/etc/apt/keyrings/docker.gpg`, installation de `docker-ce`,
  `docker-ce-cli`, `containerd.io`, `docker-buildx-plugin` et
  `docker-compose-plugin` ; utilisateur ajouté au groupe `docker` ;
  `systemctl enable docker` et `containerd`. Script :
  [`../scripts/02-installer-docker.sh`](../scripts/02-installer-docker.sh).
- **Preuves imprimées (p. 8–9)** : `docker run hello-world` télécharge
  `hello-world:latest` (digest
  `sha256:c3cbe1cc1aa588a64951ac6286e0df7b27fe2e6324b1001c619bb358770c0178`) ;
  `systemctl status docker` indique `active (running)` depuis le lundi
  29 juin 2026 14:56:54 UTC (2 semaines et 4 jours à la capture), Main PID
  1169 (`dockerd`), 20 tâches, 898,1 Mo, CPU 7 min 20,730 s. `docker compose
  version` affiche `v5.3.1`, alors que le texte annonce `v2.x.x`.
- **Dockerfile** ([`../configs/Dockerfile`](../configs/Dockerfile)) :
  `FROM ubuntu:22.04`, `TZ=Africa/Brazzaville`, paquets `xfce4`,
  `xfce4-terminal`, `xfce4-taskmanager`, `x11vnc`, `xvfb`, `novnc`,
  `websockify`, `libreoffice`, `libreoffice-l10n-fr`, `libreoffice-help-fr`,
  `dbus-x11`, `locales` ; `DISPLAY=:1`, `SCREEN_GEOMETRY=1280x720x24`,
  `VNC_PORT=5900`, `NOVNC_PORT=6080`, `LANG=fr_FR.UTF-8` ; `COPY start.sh`,
  `EXPOSE 5900 6080`, `CMD ["/start.sh"]`.
- **Script de démarrage** ([`../configs/start.sh`](../configs/start.sh)) :
  Xvfb sur `:1`, `startxfce4`, `libreoffice --writer`, `x11vnc -display :1
  -nopw -listen 0.0.0.0 -xkb -forever -shared`, puis `websockify` sur 6080
  vers `localhost:5900`. La copie nano de la page 12 montre une variante à
  5 étapes avec valeurs par défaut et `x11vnc -bg` (écart consigné).
- **Construction** : `docker build -t appmetier-libreoffice:1.0 .` ou
  `docker compose build --no-cache`. La capture de la page 13 montre le
  build terminé en 1075,4 s (11/11), l’avertissement de clé `version`
  obsolète, puis `docker ps` : conteneur `e9eccdb96881`, commande
  `/start.sh`, ports 5900 et 6080 publiés, `Up 5 seconds (health: starting)`.
- Script de reprise :
  [`../scripts/03-construire-lancer-conteneur.sh`](../scripts/03-construire-lancer-conteneur.sh) ;
  extrait : [`../logs/02-extrait-docker-images-compose.log`](../logs/02-extrait-docker-images-compose.log).

## Fiche 7 — Docker Compose, UFW et clients Windows

- **Docker Compose** ([`../configs/docker-compose.yml`](../configs/docker-compose.yml)) :
  service `appmetier`, build local, image `appmetier-libreoffice:1.0`,
  `container_name: appmetier`, `restart: always`, `stop_grace_period: 30s`,
  `stdin_open: true`, ports `6080:6080` et `5900:5900`,
  `shm_size: 512mb`, environnement `DISPLAY=:1`,
  `SCREEN_GEOMETRY=1280x720x24`, `TZ=Africa/Brazzaville`, volumes
  `app_data:/root/Documents` et `/usr/share/fonts`, réseau `appnet`
  (bridge), healthcheck `curl -f http://localhost:6080` (interval 30 s,
  timeout 10 s, retries 5, start_period 30 s). La note de disponibilité
  (p. 15) cite `restart: unless-stopped`, contrairement au fichier et à la
  capture nano (`restart: always`).
- **UFW** ([`../configs/ufw-regles.sh`](../configs/ufw-regles.sh)) :
  `default deny incoming`, `default allow outgoing` ; `allow from
  192.168.50.0/24 to any port 22 proto tcp`, idem port 6080 ; `allow from
  192.168.50.1 to any port 5900 proto tcp` ; `ufw --force enable`,
  `ufw status verbose`. Vérifications annoncées : `ping` des clients,
  `ss -tlnp | grep 6080` (`0.0.0.0:6080 LISTEN`).
- **Clients Windows** : `.20` et `.30`, masque `255.255.255.0`, passerelle
  et DNS `192.168.50.1` ; carte VMnet1 ; `ping 192.168.50.10` et
  `Test-NetConnection -ComputerName 192.168.50.10 -Port 6080` ; accès
  `http://192.168.50.10:6080/vnc.html` ou
  `?autoconnect=1&resize=scale&reconnect=1`. La capture p. 18 montre le
  bureau Client2 avec Edge et Chrome, horloge 01:24 le 18/07/2026.
- **Variante X11** ([`../configs/sshd-x11-forwarding.conf`](../configs/sshd-x11-forwarding.conf)) :
  `X11Forwarding yes`, `X11DisplayOffset 10`, `X11UseLocalhost no`,
  redémarrage SSH, paquet `xauth`, clients MobaXterm/Xming/VcXsrv.
- Captures : pages 14 à 18 et 23 ; extrait :
  [`../logs/03-extrait-acces-clients-tests-x11.log`](../logs/03-extrait-acces-clients-tests-x11.log).

## Fiche 8 — Tests, résultats et preuves

Le rapport de 23 pages est publié intégralement en 23 rendus fidèles
(120 dpi, 993 × 1404 px, pages 1 à 23) ; le PDF source est dans
[`../document/Projet4_Docker_LibreOffice.pdf`](../document/Projet4_Docker_LibreOffice.pdf).

| Élément vérifié | Source dans le rapport | Résultat |
|---|---|---|
| Docker opérationnel | Copie `docker run hello-world` (p. 8) | image téléchargée et message « Hello from Docker! » |
| Service Docker actif | Copie `systemctl status docker` (p. 8) | `active (running)` depuis le 29/06/2026 14:56:54 UTC, PID 1169, 20 tâches, 898,1 Mo |
| Version Compose | Copie `docker compose version` (p. 9) | `Docker Compose version v5.3.1` |
| Build de l’image | Copie `docker compose build --no-cache` (p. 13) | `1075.4s (11/11) FINISHED`, image `appmetier-libreoffice:1.0` |
| Conteneur en marche | Copie `docker ps` (p. 13) | conteneur `e9eccdb96881`, `Up 5 seconds (health: starting)`, ports 5900 et 6080 |
| Bureau XFCE4 et LibreOffice 7.3 | Copies navigateur (p. 19–20) | page noVNC puis LibreOffice Writer 7.3 en français dans Chrome, sessions à 00:35 et 00:43 le 18/07/2026 |
| Client Windows | Copie bureau Client2 (p. 18) | poste Windows 10/11 prêt avec Edge et Chrome, horloge 01:24 le 18/07/2026 |
| Checklist (p. 21) | Tableau des attendus | conteneur `Up`, port 6080 `LISTEN`, pings `.20`/`.30` à 4 paquets reçus, `curl` HTML, logs sans erreur critique, processus `soffice` visible, navigateur affichant XFCE + LibreOffice |

**Niveau de preuve** : les captures d’écran intégrées au rapport prouvent le
fonctionnement de Docker, le build, le conteneur, l’accès noVNC et
LibreOffice dans le navigateur sur au moins un client. Les autres lignes de
la checklist sont des résultats attendus, non accompagnés de sorties
horodatées séparées ; aucun journal d’exécution original n’est joint. Les
journaux publiés sont des extraits de synthèse du rapport.

## Fiche 9 — Sécurité, limites et problèmes

- **Sécurité mise en place** : réseau VMnet1 Host-Only isolé, UFW en
  politique `deny incoming` avec 6080 limité au sous-réseau, 5900 limité à
  l’hôte, 22 limité au sous-réseau ; conteneur cloisonné ; exécution de
  LibreOffice dans le conteneur et non sur l’OS hôte.
- **Limites** : accès noVNC en HTTP (le navigateur affiche « Non sécurisé »),
  pas d’authentification décrite, `x11vnc -nopw`, pas de reverse proxy TLS,
  un seul serveur et un seul conteneur, pas de haute disponibilité ni de
  test de charge chiffré ; chapitre 11 sans chapitres 9–10.

| Problème / écart | Détail | Précautions |
|---|---|---|
| Version Compose | Capture `v5.3.1` vs texte `v2.x.x` | Aligner la documentation sur la version réellement installée |
| Politique de redémarrage | `restart: always` (compose, capture p. 15) vs note `unless-stopped` (p. 15) et `docker run` p. 12 | Retenir `unless-stopped` partout |
| `start.sh` | Version imprimée (2 étapes, variables nues) ≠ copie nano (5 étapes, valeurs par défaut, `-bg`, message `[OK]`) | Publier la version exécutée comme référence |
| Clé `version` | Avertissement d’obsolescence au build (p. 13) | Supprimer `version: '3.8'` |
| Healthcheck | Appelle `curl`, absent du Dockerfile imprimé (p. 10–11) | Ajouter `curl` dans l’image ou changer d’outil de test |
| Volume polices | `/usr/share/fonts` sans source:destination explicite | Définir un montage explicite |
| Durée et état du build | 1075,4 s (> 15 min annoncées), healthcheck encore `starting` | Prévoir la marge, attendre `healthy` |
| Sécurité de l’accès | HTTP non chiffré, aucune authentification noVNC décrite | Réseau Host-Only uniquement ; en production TLS + authentification |

## Fiche 10 — Traçabilité

- **Document de référence** : `Projet4_Docker_LibreOffice.pdf`, 23 pages,
  1 518 735 octets, SHA-256
  `eba798faa9f844f959e8b27a40147cb706ac50233168cf22dadc82830951fc11`,
  créé le 18 juillet 2026 00:44:12 WAT avec ONLYOFFICE 9.3.1.8 ; copie
  publiée dans [`../document/Projet4_Docker_LibreOffice.pdf`](../document/Projet4_Docker_LibreOffice.pdf).
- **Structure du rapport** : page de garde, présentation et objectifs,
  architecture VMware, configuration VMware, préparation Ubuntu et Netplan,
  installation Docker, Dockerfile et `start.sh`, build et lancement, Docker
  Compose, UFW, clients Windows, accès noVNC, tests/dépannage, variante X11.
- **Captures** : 23 rendus de pages entières du PDF à 120 dpi (993 × 1404 px)
  publiés dans `screenshots/` sous les noms `01-…` à `23-…`, dans l’ordre
  des pages.
- **Configurations** : 6 fichiers dans `configs/` (Dockerfile, start.sh,
  docker-compose.yml, netplan, règles UFW, sshd X11) ; la variante de
  `start.sh` non retenue est signalée dans le README et dans le fichier.
- **Scripts** : 4 scripts dans `scripts/` (préparation, installation Docker,
  construction/lancement, vérification), sans secret ni chemin local.
- **Journaux** : 3 extraits de synthèse dans `logs/` ; ce sont des extraits
  du rapport et non des journaux d’exécution horodatés.
- **Schéma** : `schemas/architecture.svg` (écrit pour la fiche) rendu en PNG
  1440 × 1000 via Chromium headless.
- **Ancienne version** : la fiche antérieure s’appuyait sur un guide de
  17 pages et citait des chemins locaux ; elle est remplacée par la présente
  fiche fondée sur le PDF de 23 pages. La copie du PDF source est committée
  dans le dépôt privé conformément à la demande de l’auteur du dépôt ; le
  document ne contient aucun mot de passe, clé ou jeton.
