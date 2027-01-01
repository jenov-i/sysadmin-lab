# Installer Docker et exécuter ses premiers conteneurs

## Objectif

Installer **Docker Engine (Docker CE) depuis le dépôt officiel** sur une VM
Debian 13 (`srv-docker`), puis exécuter, inspecter et redémarrer **trois
conteneurs** issus d’images officielles : un serveur web `nginx:alpine`, un
cache clé/valeur `redis:7-alpine` et un conteneur d’outillage `alpine:3.20`.
Le livrable est une **preuve reproductible** : images et conteneurs inspectés
(taille, couches, digest, ports, montages, journaux, statistiques), page HTML
servie en HTTP, clés Redis écrites et relues, puis persistance vérifiée après
un redémarrage complet de la VM.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | QEMU/KVM (`-enable-kvm -cpu host`), VM `srv-docker` : 2 vCPU, 1024 Mio de RAM |
| Disque | qcow2 20 Go ; partition racine 5,6 Go (4,6 Go libres à l’état initial) |
| Système | Debian GNU/Linux 13 (trixie), noyau `6.12.57+deb13-amd64`, hôte `srv-docker` |
| Dépôt Docker | `https://download.docker.com/linux/debian trixie stable` (dépôt APT officiel Docker) |
| Clé GPG | `/etc/apt/keyrings/docker.asc`, empreinte `9DC858229FC7DD38854AE2D88D81803C0EBFCD88` |
| Paquets | `docker-ce 5:29.10.2-1~debian.13~trixie`, `docker-ce-cli`, `containerd.io 2.4.3`, `docker-buildx-plugin 0.39.1`, `docker-compose-plugin 5.8.1` |
| Moteur | Docker Engine 29.10.2 (API 1.57), runc 1.5.3, storage driver `overlayfs`, cgroup v2 `systemd`, logs `json-file` |
| Réseau VM | `ens3` `10.0.2.15/24`, passerelle `10.0.2.2` ; pont Docker `docker0` `172.17.0.1/16` |
| Accès | SSH `root@127.0.0.1:2222` (redirection QEMU), ports des conteneurs limités à `127.0.0.1` |
| Images | `nginx:alpine` (103 Mo, 8 couches), `redis:7-alpine` (58,5 Mo, 7 couches), `alpine:3.20` (12,2 Mo, 1 couche) |
| Conteneurs | `web-nginx` (`127.0.0.1:8080→80`), `cache-redis` (`127.0.0.1:6379→6379`), `outils-alpine` (aucun port), tous `--restart unless-stopped` |
| Secrets | Aucun secret, jeton ni clé privée ; aucune image ni conteneur ne publie de port sur `0.0.0.0` |

## Architecture

![Architecture Docker : VM srv-docker, moteur, trois conteneurs et preuves](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg). Dépôt APT
publié dans [`configs/docker-source.list`](configs/docker-source.list) et page
servie par nginx dans [`configs/index-nginx.html`](configs/index-nginx.html).

```
                     Poste hôte : ssh -p 2222 root@127.0.0.1
                                     │ (redirection QEMU)
                                     ▼
   Debian 13 trixie (srv-docker) — noyau 6.12.57+deb13-amd64 · 2 vCPU · 967 Mio
   ┌──────────────────────────────────────────────────────────────────────┐
   │  Docker Engine 29.10.2 · API 1.57 · containerd 2.4.3 · runc 1.5.3   │
   │  Storage overlayfs · cgroup v2 (systemd) · logs json-file           │
   │  Réseau bridge 172.17.0.0/16 — docker-proxy sur 127.0.0.1 uniquement │
   └───────┬───────────────────────┬────────────────────────┬─────────────┘
           │ 127.0.0.1:8080→80     │ 127.0.0.1:6379→6379    │ aucun port
           ▼                       ▼                        ▼
   web-nginx               cache-redis              outils-alpine
   nginx:alpine (103 Mo)   redis:7-alpine (58,5 Mo) alpine:3.20 (12,2 Mo)
   nginx 1.31.11           Redis 7.4.12, AOF        sleep infinity (PID 1)
   /srv/docker-web monté   clés lab:projet/theme    noyau de la VM partagé
   en lecture seule        relues après reboot      stats : 344 Kio
```

## Étapes clés

1. **Préparation de la VM** — Debian 13 installée en VM QEMU/KVM par
   preseed, nom d’hôte fixé à `srv-docker`, index APT mis à jour et accès au
   dépôt Docker vérifié par [`scripts/00-preparer-systeme.sh`](scripts/00-preparer-systeme.sh)
   ([`logs/00-preparation-systeme.log`](logs/00-preparation-systeme.log)).
2. **Installation de Docker CE** — prérequis `ca-certificates`, `curl`,
   `gnupg` ; clé officielle Docker téléchargée dans
   `/etc/apt/keyrings/docker.asc` avec contrôle de l’empreinte
   `9DC85822…CD88` ; dépôt `trixie stable` ajouté ; paquets `docker-ce`,
   `docker-ce-cli`, `containerd.io`, `docker-buildx-plugin` et
   `docker-compose-plugin` installés ; service `docker` activé et démarré
   ([`scripts/01-installer-docker.sh`](scripts/01-installer-docker.sh),
   [`logs/01-installation-docker.log`](logs/01-installation-docker.log)).
3. **Téléchargement des trois images** — `docker pull` pour `nginx:alpine`,
   `redis:7-alpine` et `alpine:3.20` avec digests enregistrés dans le journal
   ([`logs/02-lancement-conteneurs.log`](logs/02-lancement-conteneurs.log)).
4. **Lancement des trois conteneurs** — page HTML montée depuis
   `/srv/docker-web` en lecture seule sur `web-nginx`, Redis lancé avec
   `--appendonly yes` sur `cache-redis`, `sleep infinity` sur `outils-alpine`,
   tous en `--restart unless-stopped` et ports liés à `127.0.0.1`
   ([`scripts/02-lancer-trois-conteneurs.sh`](scripts/02-lancer-trois-conteneurs.sh)).
   HTTP 200 et `PONG` Redis obtenus dès la première tentative.
5. **Inspection** — [`scripts/03-inspecter-conteneurs.sh`](scripts/03-inspecter-conteneurs.sh)
   relève l’identité, la taille, le nombre de couches et le digest de chaque
   image, l’état/PID/ports/montages des conteneurs, les journaux, `curl`,
   `redis-cli SET/GET/DBSIZE/INFO`, `docker exec`, `docker stats`,
   `docker top` et `ss -tlnp` ([`logs/03-inspection-conteneurs.log`](logs/03-inspection-conteneurs.log)).
6. **Redémarrage de la VM** — `systemctl reboot`, puis
   [`scripts/05-verifier-persistance.sh`](scripts/05-verifier-persistance.sh)
   vérifie que le service `docker` revient `enabled/active`, que les trois
   conteneurs redémarrent seuls, que les clés Redis et la page nginx sont
   intactes ([`logs/04-persistance-apres-redemarrage.log`](logs/04-persistance-apres-redemarrage.log)).
7. **Captures console** — [`scripts/04-afficher-docker.sh`](scripts/04-afficher-docker.sh)
   compose des vues ASCII de 26 à 27 lignes sur 88 colonnes, affichées sur la
   console VGA 1280×800 de la VM (police `Lat2-Terminus28x14`) et capturées
   par le moniteur QEMU.

## Résultat prouvé

| Capture | Ce qu’elle montre |
|---|---|
| ![Docker installé](screenshots/01-docker-installe.png) | Docker Engine 29.10.2, API 1.57, runc 1.5.3, containerd.io 2.4.3, compose 5.8.1, buildx 0.39.1 ; service `enabled/active` ; `docker info` : overlayfs, cgroup v2 systemd, 3 conteneurs, 3 images |
| ![Trois conteneurs lancés](screenshots/02-trois-conteneurs-lances.png) | `docker ps -a` : `outils-alpine`, `cache-redis`, `web-nginx` à l’état `running` avec `unless-stopped` ; trois images locales ; ports publiés sur `127.0.0.1:8080` et `127.0.0.1:6379` uniquement |
| ![Inspection nginx](screenshots/03-inspection-nginx.png) | Image `nginx:alpine` (8 couches, digest, 102 161 978 octets), conteneur `web-nginx` PID 2440, montage `/srv/docker-web` en lecture seule, nginx 1.31.11, réponse HTTP 200 de 348 octets |
| ![Inspection redis](screenshots/04-inspection-redis.png) | Image `redis:7-alpine` (7 couches), conteneur `cache-redis` avec `--appendonly yes`, clés `lab:projet=14-651` et `lab:theme=conteneurs`, `DBSIZE 2`, Redis 7.4.12 |
| ![Inspection alpine](screenshots/05-inspection-alpine.png) | Image `alpine:3.20` (1 couche), conteneur `outils-alpine`, Alpine Linux v3.20.10, noyau partagé 6.12.57, `sleep infinity` PID 1, statistiques des trois conteneurs |
| ![Persistance après redémarrage](screenshots/06-persistance-apres-redemarrage.png) | Après reboot (`boot_id` différent), Docker `enabled/active`, trois conteneurs revenus seuls, clés Redis `14-651`/`conteneurs` intactes, page nginx toujours en HTTP 200 |

Valeurs mesurées ([`logs/01-installation-docker.log`](logs/01-installation-docker.log)
à [`logs/04-persistance-apres-redemarrage.log`](logs/04-persistance-apres-redemarrage.log)) :

| Élément | Valeur mesurée |
|---|---|
| Docker Engine | 29.10.2 (client et serveur), API 1.57, Go 1.27.5, runc 1.5.3 |
| Services | `docker` `enabled` et `active` ; `docker info` : 2 CPU, 1 014 067 200 octets, overlayfs, cgroup v2/systemd, logs `json-file` |
| Images | `nginx:alpine` `25a0ee122bb0` 102 161 978 o / 8 couches ; `redis:7-alpine` `7f7d30b7fdd0` 57 976 413 o / 7 couches ; `alpine:3.20` `d9e853e87e55` 12 102 484 o / 1 couche ; total 173,7 Mo |
| Conteneurs | `web-nginx` PID 2440 ; `cache-redis` PID 2553 ; `outils-alpine` PID 2639 ; tous `running` et `unless-stopped` |
| nginx | nginx/1.31.11, HTTP/1.1 200 OK, `Content-Length: 348`, `<h1>nginx tourne dans un conteneur Docker</h1>`, montage `/srv/docker-web -> /usr/share/nginx/html` (`rw=false`) |
| Redis | Redis 7.4.12, `SET`/`GET` OK, `lab:projet=14-651`, `lab:theme=conteneurs`, `DBSIZE 2`, `aof_enabled:1` |
| alpine | Alpine Linux v3.20.10, noyau `6.12.57+deb13-amd64`, PID 1 `sleep infinity`, 1 processus |
| Statistiques | `outils-alpine` 0 % / 344 Kio / 1 PID ; `cache-redis` 1,13 % / 3,48 Mio / 6 PID ; `web-nginx` 0 % / 3,52 Mio / 3 PID |
| Écoute réseau | `ss -tlnp` : `127.0.0.1:8080` et `127.0.0.1:6379` tenus par `docker-proxy` uniquement |
| Après redémarrage | `boot_id` `c418a2b1…` → `3bb18a4a…` ; 3 conteneurs `Up 6 seconds` ; `GET lab:projet` → `14-651` ; `aof_last_bgrewrite_status:ok` ; HTTP 200, 348 octets |

Journaux bruts (horodatés, publiés tels quels) :

- [`logs/00-preparation-systeme.log`](logs/00-preparation-systeme.log) — état initial, nom d’hôte, réseau, accès au dépôt Docker, empreinte GPG, index APT.
- [`logs/01-installation-docker.log`](logs/01-installation-docker.log) — clé et dépôt Docker, installation des paquets, service, versions et `docker info`.
- [`logs/02-lancement-conteneurs.log`](logs/02-lancement-conteneurs.log) — page HTML, `docker pull` des trois images, `docker run`, disponibilité HTTP/Redis, `docker ps` et `docker image ls`.
- [`logs/03-inspection-conteneurs.log`](logs/03-inspection-conteneurs.log) — `docker system df`, `inspect`, `logs`, `exec`, `stats`, `top`, `ss`.
- [`logs/04-persistance-apres-redemarrage.log`](logs/04-persistance-apres-redemarrage.log) — avant/après `reboot`, conteneurs relancés, clés Redis et page nginx relues.

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| Le script de préparation échouait en code 127 sur l’empreinte GPG | `gpg` n’est pas installé dans la Debian 13 minimale | Le script 00 contrôle la présence de `gpg` et délègue l’extraction de l’empreinte au script 01, qui installe `gnupg` au préalable |
| Le compteur de l’index APT affichait `0 fichiers Packages` après `apt-get update` | Les listes Debian 13 sont stockées compressées et le motif `*.Packages` ne correspondait à rien | Comptage des entrées de `/var/lib/apt/lists` (21 puis 23 entrées après l’ajout du dépôt Docker) |
| Le format `docker version` n’exposait pas `Server.Runc.Version` ni `Server.Containerd.Version` | Ces champs ne font pas partie du modèle Go de `docker version` (API 1.57) | Version de runc lue par `runc --version` et version de containerd par `dpkg-query` ; le script d’affichage 04 corrigé |
| Les premières vues console dépassaient 28 lignes ou 91 colonnes | `docker inspect --format` et les digests complets allongeaient les lignes | Vues resserrées à 26–27 lignes × 88 colonnes, digests tronqués à 70 caractères et journaux nginx filtrés sur les lignes de démarrage des workers |
| Anciennes lignes de logs Redis affichées après le redémarrage | `docker logs` conserve tout l’historique du conteneur recréé au boot | Filtrage `Running mode|Ready to accept` limité aux deux dernières lignes |
| Le nom d’hôte de la VM restait `debian` après l’installation preseed | Le preseed ne fixe pas le hostname | `hostnamectl set-hostname srv-docker` et mise à jour de `/etc/hosts` dans le script 00 |

## Durée et publication

- Déroulé : installation Debian 13 en VM QEMU/KVM, préparation du système et
  du nom d’hôte, installation de Docker CE depuis le dépôt officiel,
  téléchargement des trois images, lancement des conteneurs, inspection
  complète, redémarrage de la VM et vérification de la persistance, captures
  console, schéma, README et audit.
- Date de publication : 20 septembre 2026.
- Auteur : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- Suite possible : écrire un `compose.yaml` pour remplacer les `docker run`,
  construire une image personnalisée avec `docker build`, ajouter un réseau
  bridge dédié et des volumes nommés, puis déployer la même pile dans un
  cluster Kubernetes (catégorie 14).
