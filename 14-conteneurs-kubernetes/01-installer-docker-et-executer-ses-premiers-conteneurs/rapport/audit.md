# Rapport d’audit — Installer Docker et exécuter ses premiers conteneurs

Projet `14-651` · VM QEMU/KVM `srv-docker` · 21 décembre 2026

## Fiche 1 — Contexte et besoin

Le laboratoire doit démontrer la **mise en service complète de Docker** sur
une machine Linux réelle : installation depuis le dépôt officiel Docker,
téléchargement d’images officielles, exécution de plusieurs conteneurs aux
usages distincts (serveur web, cache clé/valeur, outillage), puis inspection
et vérification de la persistance. Le livrable attendu est « trois images
lancées et inspectées », prouvé par des journaux horodatés, des captures de
console réelles et un schéma d’architecture, sans publier aucun secret.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Hyperviseur | QEMU/KVM (`-enable-kvm -cpu host`), VM `srv-docker` : 2 vCPU, 1024 Mio de RAM |
| Disque | qcow2 20 Go, partition racine 5,6 Go (4,6 Go libres à l’état initial) |
| Système | Debian GNU/Linux 13 (trixie), noyau `6.12.57+deb13-amd64`, hostname `srv-docker` |
| Réseau VM | `ens3` `10.0.2.15/24`, passerelle `10.0.2.2` (NIC user QEMU) ; `docker0` `172.17.0.1/16` |
| Dépôt Docker | `deb [arch=amd64 signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian trixie stable` |
| Clé GPG | `/etc/apt/keyrings/docker.asc`, empreinte `9DC858229FC7DD38854AE2D88D81803C0EBFCD88` |
| Paquets installés | `docker-ce 5:29.10.2-1~debian.13~trixie`, `docker-ce-cli`, `containerd.io 2.4.3`, `docker-buildx-plugin 0.39.1`, `docker-compose-plugin 5.8.1` |
| Moteur | Docker Engine 29.10.2, API 1.57, `overlayfs`, cgroup v2 `systemd`, logs `json-file` |
| Images | `nginx:alpine`, `redis:7-alpine`, `alpine:3.20` |
| Conteneurs | `web-nginx`, `cache-redis`, `outils-alpine`, tous `--restart unless-stopped` |
| Accès | SSH `root@127.0.0.1:2222` (redirection QEMU) ; ports des conteneurs limités à `127.0.0.1` |
| Livrables | `scripts/00` à `05`, `configs/docker-source.list` + `index-nginx.html`, `logs/00` à `04`, 6 captures PNG 1280×800, schéma SVG/PNG 1440×1000, `README.md`, `audit.md` |
| Hors périmètre | Construction d’images personnalisées (`docker build`), piles Compose, Kubernetes, registre privé, scan de vulnérabilités, cluster Swarm |
| Secrets | Aucun secret, mot de passe, jeton ni clé privée ; aucune image ni conteneur ne publie de port sur `0.0.0.0` |

## Fiche 3 — Prérequis vérifiés

1. Hôte disposant de KVM, `qemu-system-x86_64` et `qemu-img`, avec accès
   réseau pour télécharger les paquets Docker et les images depuis Docker Hub.
2. VM Debian 13 (trixie) installée par preseed dans
   `lab/vms/srv-docker/disk.qcow2`, 2 vCPU, 1024 Mio de RAM, disque 20 Go,
   console VGA 1280×800.
3. Nom d’hôte fixé à `srv-docker` et résolution `127.0.1.1 srv-docker` dans
   `/etc/hosts` par le script 00 ; `docker` absent à l’état initial.
4. Accès réseau vérifié : `curl -fsSI https://download.docker.com/linux/debian/`
   renvoie `HTTP/2 200` ; DNS et sortie Internet via `10.0.2.2`.
5. Dépendances minimales installées par le script 01 : `ca-certificates`,
   `curl`, `gnupg` (absents de la Debian minimale au départ).
6. `docker` et `docker compose` utilisables localement sur la VM via SSH ;
   `curl`, `redis-cli`, `ss` et `docker stats` disponibles pour les contrôles.
7. Aucune donnée personnelle traitée, aucun secret généré ni publié.

## Fiche 4 — Architecture et flux

- **Une VM unique `srv-docker`** porte le noyau, le moteur Docker et les trois
  conteneurs. Chaque conteneur dispose de ses propres espaces de noms et
  partage le noyau `6.12.57+deb13-amd64` de la VM.
- **Docker Engine 29.10.2** (API 1.57, containerd 2.4.3, runc 1.5.3) pilote
  les images et conteneurs, avec le stockage `overlayfs`, cgroup v2
  (`systemd`) et la journalisation `json-file`.
- **Réseau bridge `docker0` (`172.17.0.0/16`)** : les ports publiés sont liés
  explicitement à `127.0.0.1` ; `docker-proxy` écoute sur `127.0.0.1:8080` et
  `127.0.0.1:6379`. Aucun port n’est exposé sur l’interface externe `ens3`.
- **`web-nginx`** (`nginx:alpine`) sert une page HTML statique montée depuis
  `/srv/docker-web` vers `/usr/share/nginx/html` en lecture seule, exposée sur
  `127.0.0.1:8080→80`.
- **`cache-redis`** (`redis:7-alpine`) exécute `redis-server --appendonly yes`
  sur `127.0.0.1:6379→6379` ; les clés sont conservées dans un volume anonyme
  avec AOF activé, ce qui permet de les relire après redémarrage.
- **`outils-alpine`** (`alpine:3.20`) exécute `sleep infinity` sans port ni
  volume : conteneur d’outillage accessible par `docker exec`.
- **Politique de redémarrage** : les trois conteneurs sont créés avec
  `--restart unless-stopped` et le service `docker` est `enabled`, ce qui
  assure leur retour automatique après un reboot de la VM.

## Fiche 5 — Préparation de la VM et du système

- Le script [`../scripts/00-preparer-systeme.sh`](../scripts/00-preparer-systeme.sh)
  relève l’état initial : hôte `debian`, Debian 13 trixie, noyau
  `6.12.57+deb13-amd64`, 2 vCPU, 967 Mio de mémoire, 4,6 Go libres sur `/`,
  `docker` absent.
- Il renomme l’hôte en `srv-docker` (`hostnamectl`) et met à jour
  `/etc/hosts` (`127.0.1.1 srv-docker`).
- Il décrit le réseau (`ens3` `10.0.2.15/24`, route par défaut via
  `10.0.2.2`), vérifie l’accès au dépôt Docker (`HTTP/2 200`) et
  l’empreinte de la clé GPG (`9DC858229FC7DD38854AE2D88D81803C0EBFCD88`),
  puis met à jour l’index APT (23 entrées dans `/var/lib/apt/lists` après
  ajout du dépôt Docker).
- La première exécution a échoué en code 127 car `gpg` n’était pas installé :
  le script 00 teste désormais sa présence et délègue l’extraction de
  l’empreinte au script 01, qui installe `gnupg`.
- Le journal [`../logs/00-preparation-systeme.log`](../logs/00-preparation-systeme.log)
  conserve la trace horodatée de cette étape.

## Fiche 6 — Installation de Docker CE

- Le script [`../scripts/01-installer-docker.sh`](../scripts/01-installer-docker.sh)
  installe `ca-certificates`, `curl` et `gnupg`, crée `/etc/apt/keyrings`,
  télécharge la clé `https://download.docker.com/linux/debian/gpg` dans
  `/etc/apt/keyrings/docker.asc` (mode 0644) et affiche son empreinte
  `9DC858229FC7DD38854AE2D88D81803C0EBFCD88`.
- Il écrit le dépôt officiel dans `/etc/apt/sources.list.d/docker.list`
  (copie publiée dans [`../configs/docker-source.list`](../configs/docker-source.list))
  puis exécute `apt-get update` et `apt-get install -y docker-ce docker-ce-cli
  containerd.io docker-buildx-plugin docker-compose-plugin`.
- Le paquet `docker-ce 5:29.10.2-1~debian.13~trixie` s’installe et crée les
  liens `docker.service` et `docker.socket`. Le service est activé et démarré
  (`enabled`, `active`, MainPID 1724).
- Versions relevées par `docker version` : client et serveur **29.10.2**, API
  client/serveur **1.57** (minimum 1.40), Go 1.27.5, containerd **v2.4.3**,
  runc **1.5.3**, docker-init 0.19.0, Compose **v5.8.1**, buildx **v0.39.1**.
- `docker info` confirme : `Operating System` Debian 13 (trixie), noyau
  `6.12.57+deb13-amd64`, `Storage Driver` overlayfs, cgroup v2, `Logging
  Driver` json-file, 2 CPU, 1 014 067 200 octets de RAM, **0 conteneur et
  0 image** avant le lancement.
- Trace complète : [`../logs/01-installation-docker.log`](../logs/01-installation-docker.log).

## Fiche 7 — Téléchargement des images et lancement des conteneurs

- Le script [`../scripts/02-lancer-trois-conteneurs.sh`](../scripts/02-lancer-trois-conteneurs.sh)
  crée `/srv/docker-web/index.html` (348 octets, copie publiée dans
  [`../configs/index-nginx.html`](../configs/index-nginx.html)) puis télécharge
  les trois images officielles :

| Image | Digest manifeste | Taille | Couches |
|---|---|---|---|
| `nginx:alpine` | `sha256:25a0ee122bb000ec1286aa01f6dd34c8e01fb1a2c730e723398c513093cdc2c8` | 102 161 978 o (103 Mo) | 8 |
| `redis:7-alpine` | `sha256:7f7d30b7fdd09467bac58198a1f166dd69789d348d4fe859cccb20e0cf287fbe` | 57 976 413 o (58,5 Mo) | 7 |
| `alpine:3.20` | `sha256:d9e853e87e55526f6b2917df91a2115c36dd7c696a35be12163d44e6e2a4b6bc` | 12 102 484 o (12,2 Mo) | 1 |

- `docker run` crée ensuite les trois conteneurs en arrière-plan :
  - `web-nginx` : `-p 127.0.0.1:8080:80 -v /srv/docker-web:/usr/share/nginx/html:ro nginx:alpine` ;
  - `cache-redis` : `-p 127.0.0.1:6379:6379 redis:7-alpine redis-server --appendonly yes` ;
  - `outils-alpine` : `alpine:3.20 sleep infinity` ;
  - les trois avec `--name` et `--restart unless-stopped`.
- Le script attend la disponibilité réelle : nginx répond en HTTP dès la
  première tentative, Redis répond `PONG` dès la première tentative.
- `docker ps` montre les trois conteneurs `Up` et `docker image ls` les trois
  images. `docker system df` totalise 173,7 Mo d’images, 90,11 Ko de
  conteneurs et 1 volume local (177 o) pour le stockage AOF de Redis.
- Trace complète : [`../logs/02-lancement-conteneurs.log`](../logs/02-lancement-conteneurs.log).

## Fiche 8 — Inspection des trois images et conteneurs

- Le script [`../scripts/03-inspecter-conteneurs.sh`](../scripts/03-inspecter-conteneurs.sh)
  et les vues console du script 04 produisent les constats suivants
  ([`../logs/03-inspection-conteneurs.log`](../logs/03-inspection-conteneurs.log)) :

| Contrôle | `web-nginx` | `cache-redis` | `outils-alpine` |
|---|---|---|---|
| Image | `nginx:alpine`, `25a0ee122bb0`, 8 couches, amd64/linux | `redis:7-alpine`, `7f7d30b7fdd0`, 7 couches, amd64/linux | `alpine:3.20`, `d9e853e87e55`, 1 couche, amd64/linux |
| État / PID | `running`, PID 2440 | `running`, PID 2553 | `running`, PID 2639 |
| Redémarrage | `unless-stopped` | `unless-stopped` | `unless-stopped` |
| Ports | `127.0.0.1:8080→80/tcp` | `127.0.0.1:6379→6379/tcp` | aucun |
| Commande / montage | `-v /srv/docker-web:/usr/share/nginx/html` (`rw=false`) | `["redis-server","--appendonly","yes"]` | `["sleep","infinity"]` |
| Preuve applicative | nginx 1.31.11, HTTP 200, 348 octets, `<h1>nginx tourne dans un conteneur Docker</h1>` | `SET` OK, `GET lab:projet=14-651`, `GET lab:theme=conteneurs`, `DBSIZE 2` | Alpine Linux v3.20.10, noyau `6.12.57+deb13-amd64`, PID 1 `sleep infinity` |
| Journal | workers PID 30 et 31 puis `GET / 200 348` | mode standalone, AOF base + incr, `Ready to accept connections tcp` | — |
| Statistiques | 0,00 % CPU, 3,52 Mio, 3 PID | 1,13 % CPU, 3,48 Mio, 6 PID | 0,00 % CPU, 344 Kio, 1 PID |

- **Réseau et processus** : `docker network ls` liste `bridge`, `host` et
  `none` ; `docker top web-nginx` montre le master nginx (PID 2440) et deux
  workers ; `ss -tlnp` confirme que seuls `docker-proxy` (PID 2470 sur
  `127.0.0.1:8080` et PID 2576 sur `127.0.0.1:6379`) écoutent, aucun port
  Docker sur `0.0.0.0` ni sur les API 2375/2376.
- **Version serveur Redis** : 7.4.12, `process_id:1`, `tcp_port:6379`.
- Captures correspondantes : `03-inspection-nginx.png`,
  `04-inspection-redis.png`, `05-inspection-alpine.png`.

## Fiche 9 — Persistance après redémarrage et problèmes

- **Redémarrage vérifié** : `systemctl reboot` de la VM, retour de SSH,
  puis [`../scripts/05-verifier-persistance.sh`](../scripts/05-verifier-persistance.sh)
  ([`../logs/04-persistance-apres-redemarrage.log`](../logs/04-persistance-apres-redemarrage.log)) :
  - `boot_id` passé de `c418a2b1-a4bb-4723-b079-a550dadd7a4c` à
    `3bb18a4a-04b6-48ca-b16c-87409c6caf34` ;
  - `docker` `enabled` et `active` (MainPID 746) ;
  - les trois conteneurs sont revenus seuls (`Up 6 seconds`) avec leurs ports
    et leur politique `unless-stopped` ;
  - les trois images sont toujours présentes ;
  - `GET lab:projet` → `14-651`, `GET lab:theme` → `conteneurs`,
    `DBSIZE` → `2`, `loading:0`, `aof_enabled:1`,
    `aof_last_bgrewrite_status:ok`, `aof_current_size:547` ;
  - nginx répond `HTTP/1.1 200 OK`, `Content-Length: 348`, même titre et même
    `<h1>` ; le journal nginx montre un nouveau worker et la requête `GET / 200 348`.

| Problème | Cause | Correctif |
|---|---|---|
| Script 00 en code 127 sur l’empreinte GPG | `gpg` absent de la Debian 13 minimale | Contrôle `command -v gpg` dans le script 00, extraction de l’empreinte dans le script 01 après installation de `gnupg` |
| Compteur APT `0 fichiers Packages` | Listes compressées en Debian 13, motif `*.Packages` inadapté | Comptage des entrées de `/var/lib/apt/lists` |
| `Server.Runc.Version` et `Server.Containerd.Version` absents de `docker version` | Champs absents du modèle Go de l’API 1.57 | runc lu par `runc --version`, containerd par `dpkg-query` ; script 04 corrigé |
| Vues console > 28 lignes ou > 91 colonnes | Digests complets et commandes `inspect` trop longs | Vues limitées à 26–27 lignes × 88 colonnes, digests tronqués à 70 caractères, journaux filtrés |
| Historique Redis complet réaffiché après reboot | `docker logs` conserve tout l’historique du conteneur recréé | Filtre `Running mode|Ready to accept` sur les deux dernières lignes |
| Hôte nommé `debian` après le preseed | Le preseed ne fixe pas le hostname | `hostnamectl set-hostname srv-docker` et `/etc/hosts` dans le script 00 |

## Fiche 10 — Conclusion et suite

L’objectif « trois images lancées et inspectées » est **atteint et prouvé** :
Docker CE 29.10.2 est installé depuis le dépôt officiel sur Debian 13 avec
clé GPG vérifiée, les images `nginx:alpine`, `redis:7-alpine` et `alpine:3.20`
sont téléchargées et inspectées (identité, taille, couches, digest), les trois
conteneurs tournent avec leurs usages respectifs (HTTP 200, clés Redis lues et
écrites, outillage `docker exec`), les ports sont limités à `127.0.0.1`, et la
persistance après reboot complet de la VM est démontrée. Aucune donnée
sensible n’est publiée.

Suite proposée : décrire la pile dans un `compose.yaml` pour remplacer les
trois `docker run`, ajouter un réseau bridge dédié et des volumes nommés,
construire une image personnalisée avec `docker build`, puis prolonger vers
Kubernetes (catégorie 14) et la supervision des conteneurs.
