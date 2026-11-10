# Rapport d’audit — Supervision centralisée des logs avec Graylog, OpenSearch et rsyslog

Projet `21-15` · *Projets personnels & académiques* · 24 décembre 2026

## Fiche 1 — Contexte et besoin

Le mémoire source (ESGAE, LP-ARS 2024-2025, 68 pages, juillet 2025) traite de
la mise en place d’un **système de gestion de logs centralisés pour les
équipements réseaux Linux**. Le corps technique réalise deux machines
virtuelles Ubuntu Server 22.04 sous VMware Workstation sur un réseau NAT dédié
(`Vmnet4`, `192.168.20.0/24`) : une VM serveur `graylog-srv`
(`192.168.20.10`) et une VM cliente `srv-test` (`192.168.20.20`). La première
héberge Java 17, MongoDB 6.0, OpenSearch 2.x et Graylog 6.1 ; la seconde
transmet ses journaux système par rsyslog en Syslog UDP 514. Dans Graylog,
un Input `Rsyslog_Linux`, un Index Set `Linux Index` et un Stream
`Linux Stream` sont créés, puis des recherches ciblées (`source:srv\-test`,
échecs SSH, adresse IP) sont effectuées dans l’interface web.

Le besoin documentaire est double : conserver la chaîne de preuves réelle
(captures, commandes, configurations, résultats horodatés) et **ne pas publier
le mémoire lui-même**, car il contient les noms des auteurs, des membres du
jury, des tiers et des secrets de laboratoire. La présente fiche ne reproduit
aucun de ces noms ni aucun secret.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Cadre | Mémoire ESGAE — LP-ARS 2024-2025, juillet 2025, 68 pages ; PDF non publié |
| Hyperviseur | VMware Workstation 17.5.x ; ISO Ubuntu Server 22.04 LTS 64-bit ; réseau NAT `Vmnet4` `192.168.20.0/24`, passerelle `192.168.20.2` |
| VM `graylog-srv` | `192.168.20.10/24`, 2 vCPU, 8 Go (8192 Mo), disque 100 Go, utilisateur `admin`, OpenSSH non coché |
| VM `srv-test` | `192.168.20.20/24`, même dimensionnement ; source des journaux |
| Réseau | Netplan `/etc/netplan/net-conf.yaml`, renderer NetworkManager, `ens33`, DNS `8.8.8.8`/`8.8.4.4`, DHCP désactivé |
| Java | OpenJDK 17 JRE headless |
| MongoDB | 6.0 (`mongodb-org`), dépôt `jammy/mongodb-org/6.0`, service `mongod`, `127.0.0.1:27017` |
| OpenSearch | 2.x, dépôt `artifacts.opensearch.org`, `cluster.name: graylog`, `network.host: 127.0.0.1`, nœud unique, sécurité désactivée, heap `-Xms4g`/`-Xmx4g` |
| Graylog | 6.1 (capture 6.1.12+23f653e), dépôt `graylog-6.1-repository_latest.deb`, service `graylog-server`, web `http://192.168.20.10:9000` |
| Collecte | rsyslog sur `srv-test`, `/etc/rsyslog.d/10-graylog.conf`, `*.* @192.168.20.10:514;RSYSLOG_SyslogProtocol23Format` |
| Livrables publiés | `README.md`, ce rapport (10 fiches), 28 captures, 8 configurations, 8 scripts, 3 journaux de synthèse, schéma vectoriel et PNG 1440 × 1000 |
| Hors périmètre prouvé | Pare-feu, routeur MikroTik, switchs, dashboards et règles d’alerte annoncés sans capture ; TLS/authentification ; tests automatisés ; durée globale |

## Fiche 3 — Prérequis

1. VMware Workstation (ou équivalent) avec réseau NAT dédié, deux VM Ubuntu
   Server 22.04 LTS : 2 vCPU, 8 Go de RAM, 100 Go de disque.
2. Adresses statiques `192.168.20.10/24` et `192.168.20.20/24`, passerelle
   `192.168.20.2`, DNS `8.8.8.8` et `8.8.4.4`, interface `ens33`.
3. Accès Internet temporaire pour `apt`, les clés GPG et les dépôts MongoDB
   6.0, OpenSearch 2.x et Graylog 6.1.
4. Ports : `514/UDP` en écoute sur Graylog (Input Syslog UDP), `9000/TCP` pour
   l’interface web Graylog, `27017/TCP` et le port OpenSearch en local
   (`127.0.0.1`) ; `22/TCP` seulement si OpenSSH est activé (non coché dans le
   mémoire).
5. Aucun secret réel n’est publié : les mots de passe, le `PASSWORD_SECRET`
   (96 caractères) et le hash `root_password_sha2` sont remplacés par des
   placeholders ou fournis par variables d’environnement.
6. Le montage est strictement de laboratoire : Graylog en HTTP clair, OpenSearch
   sans authentification (`plugins.security.disabled: true`), rsyslog en UDP
   sans file d’attente ni chiffrement.

## Fiche 4 — Architecture et flux

- **Trois acteurs** : `srv-test` (source rsyslog), `graylog-srv` (Graylog,
  OpenSearch, MongoDB, Java) et le poste d’administration (navigateur Firefox
  vers `:9000`, éventuelle session SSH de test vers `srv-test`).
- **Flux de collecte** : rsyslog (`srv-test`) → UDP 514 → Input
  `Rsyslog_Linux` (Syslog UDP) → Stream `Linux Stream` (règle `match input`,
  `gl_source_input`) → Index Set `Linux Index` (préfixe `linux_index`) →
  OpenSearch (indexation/stockage).
- **Rôle de MongoDB** : stocke la configuration Graylog (utilisateurs, index
  sets, streams, règles, réglages), pas les journaux eux-mêmes.
- **Rôle d’OpenSearch** : moteur d’indexation et de recherche sur les
  journaux reçus, en nœud unique `cluster.name: graylog`.
- **Rôle de Java** : runtime OpenJDK 17 utilisé par Graylog ; OpenSearch
  embarque son propre JDK et un heap JVM de 4 Go.
- **Accès web** : `http://192.168.20.10:9000` en HTTP non sécurisé ; la
  capture 12 montre l’écran de connexion, la capture 13 l’accueil Graylog.
- **Traçabilité des preuves** : captures terminal pour les installations et
  services, captures web pour Input/Index/Stream et recherches, extraits de
  synthèse dans `logs/`. Le schéma est dans
  [`../schemas/architecture.svg`](../schemas/architecture.svg) et
  [`../schemas/architecture.png`](../schemas/architecture.png).

```
Poste d'administration ── HTTP :9000 ──▶ Graylog Server 6.1 (graylog-srv 192.168.20.10)
srv-test 192.168.20.20                             │
rsyslog  *.* @192.168.20.10:514;...                │
        └── UDP 514 ──▶ Input Rsyslog_Linux ──▶ Stream Linux Stream
                              (match input)             │
                                                        ▼
                                            Index Set Linux Index (linux_index)
                                                        │
                                                        ▼
                                             OpenSearch 2.x (127.0.0.1, single-node)
MongoDB 6.0 (127.0.0.1:27017) ◀── configuration Graylog
```

## Fiche 5 — VM Ubuntu, réseau, Java, MongoDB et OpenSearch

- **Machines virtuelles (p. 26–28, figures 3 à 6)** : deux VM Ubuntu Server
  22.04 LTS sous VMware Workstation 17.5.x, 2 vCPU, 8 Go de RAM (8192 Mo),
  disque 100 Go, réseau NAT `Vmnet4`. L’installation Ubuntu utilise la langue
  française, le fuseau Brazzaville, l’utilisateur `admin` et n’active pas
  OpenSSH. Les mots de passe d’installation ne sont pas publiés.
- **Netplan (figures 5 et 6)** : `/etc/netplan/net-conf.yaml` version 2,
  `renderer: NetworkManager`, `ens33`, `addresses: [192.168.20.10/24]` ou
  `[192.168.20.20/24]`, route par défaut via `192.168.20.2`, DNS `8.8.8.8` et
  `8.8.4.4`, `dhcp4: false`, `dhcp6: false`. Fichiers :
  [`../configs/netplan-graylog.yaml`](../configs/netplan-graylog.yaml),
  [`../configs/netplan-srv-test.yaml`](../configs/netplan-srv-test.yaml).
- **Prérequis et Java 17 (p. 29, figure 7)** :
  `sudo apt update && sudo apt upgrade -y`,
  `sudo apt install curl lsb-release ca-certificates gnupg2 pwgen`,
  `sudo apt install openjdk-17-jre-headless -y` (19 paquets, 51,1 Mo
  téléchargés, 202 Mo d’espace disque annoncés).
- **MongoDB 6.0 (p. 30–31, figures 8 et 9)** :
  `wget -qO - https://www.mongodb.org/static/pgp/server-6.0.asc | sudo apt-key add -`
  (avertissement `apt-key is deprecated` visible), dépôt
  `deb [ arch=amd64,arm64 ] https://repo.mongodb.org/apt/ubuntu jammy/mongodb-org/6.0 multiverse`
  dans `/etc/apt/sources.list.d/mongodb-org-6.0.list`, `apt update`,
  `apt install -y mongodb-org`, `systemctl enable --now mongod`. Le mémoire
  télécharge aussi un paquet `libssl1.1_1.1.1f-1ubuntu2.24_amd64.deb` sans
  montrer de commande d’installation : étape non reprise. Sortie `status`
  (26 juin 2025 13:44:59 UTC) : actif, PID 20106, 68,0 Mo.
- **OpenSearch 2.x (p. 31–34, figures 10 à 14)** : clé
  `https://artifacts.opensearch.org/publickeys/opensearch.pgp` déarmée dans
  `/usr/share/keyrings/opensearch-keyring`, dépôt
  `deb [signed-by=/usr/share/keyrings/opensearch-keyring] https://artifacts.opensearch.org/releases/bundle/opensearch/2.x/apt stable main`,
  installation du paquet `opensearch` avec
  `OPENSEARCH_INITIAL_ADMIN_PASSWORD` (valeur réelle non publiée).
  `opensearch.yml` : `cluster.name: graylog`, `node.name: ${HOSTNAME}`,
  `network.host: 127.0.0.1`, `discovery.type: single-node`,
  `action.auto_create_index: false`, `plugins.security.disabled: true`.
  `jvm.options` : la capture 08 montre `-Xms4g` et `-Xmx4g` en bas de fichier ;
  le texte du mémoire répète `-Xms4g` deux fois (coquille). `systemctl
  daemon-reload`, `enable opensearch`, `restart opensearch`, `status` (4
  juillet 2025 13:29:18 UTC) : actif, PID 1013 (Java), 4,6 Go, 70 tâches.
  Fichiers : [`../configs/opensearch.yml`](../configs/opensearch.yml),
  [`../configs/opensearch-jvm.options`](../configs/opensearch-jvm.options),
  [`../configs/opensearch-2.x.list`](../configs/opensearch-2.x.list).
- **Scripts associés** : [`../scripts/01-preparer-hotes-ubuntu.sh`](../scripts/01-preparer-hotes-ubuntu.sh),
  [`../scripts/02-installer-java-et-mongodb.sh`](../scripts/02-installer-java-et-mongodb.sh),
  [`../scripts/03-installer-opensearch.sh`](../scripts/03-installer-opensearch.sh),
  [`../scripts/04-configurer-opensearch.sh`](../scripts/04-configurer-opensearch.sh) ;
  extrait : [`../logs/01-extrait-installation-serveur.log`](../logs/01-extrait-installation-serveur.log).
  Captures : 01 à 09.

## Fiche 6 — Graylog 6.1, secrets et configuration

- **Installation (p. 34–35, figure 15)** : téléchargement de
  `https://packages.graylog2.org/repo/packages/graylog-6.1-repository_latest.deb`,
  `sudo dpkg -i`, `sudo apt update`, `sudo apt install graylog-server -y` ;
  la sortie indique que `graylog-server` est déjà à jour (6.1.12). La figure 15
  (capture de 252 px de hauteur) est exclue pour lisibilité insuffisante.
- **Secrets (p. 35–36, figures 16 et 17, non publiées)** :
  `PASSWORD_SECRET=$(pwgen -N 1 -s 96)` puis
  `echo -n "<mot de passe admin>" | shasum -a 256`. Les captures 16 et 17
  exposent le secret réel, le mot de passe admin et le hash SHA-256 dans
  `server.conf` : elles sont volontairement exclues de `screenshots/` et aucun
  de ces valeurs n’apparaît dans les fichiers texte.
- **`/etc/graylog/server/server.conf` (p. 36–37, figure 18 = capture 10)** :
  `password_secret` et `root_password_sha2` renseignés avec les valeurs
  générées (placeholders dans
  [`../configs/graylog-server.conf`](../configs/graylog-server.conf)),
  `root_username = admin`, `http_bind_address = 0.0.0.0:9000`,
  `http_publish_uri = http://192.168.20.10:9000/`. Le fichier
  `configs/graylog-server.conf` ne contient que le bloc utile et des
  placeholders explicites.
- **Démarrage (p. 37–38, figure 19 = capture 11)** :
  `sudo systemctl daemon-reexec`, `sudo systemctl enable --now graylog-server`,
  `sudo systemctl status graylog-server` ; actif depuis le 4 juillet 2025
  13:28:37 UTC, PID 1112, 1,2 Go, 261 tâches.
- **Scripts** : [`../scripts/05-installer-graylog.sh`](../scripts/05-installer-graylog.sh)
  et [`../scripts/06-configurer-graylog.sh`](../scripts/06-configurer-graylog.sh)
  (valeurs fournies par `GRAYLOG_ADMIN_PASS`, `GRAYLOG_PASSWORD_SECRET`,
  `GRAYLOG_ROOT_PASSWORD_HASH`, jamais stockées dans le dépôt) ; extrait :
  [`../logs/02-extrait-configuration-graylog.log`](../logs/02-extrait-configuration-graylog.log).
- **Captures** : 10 et 11 ; l’écran de connexion (12) et l’accueil (13) sont
  décrits dans la fiche 7.

## Fiche 7 — Interface web : Input, Index Set, Stream

- **Connexion et accueil (p. 38–39, figures 20 et 21 = captures 12 et 13)** :
  `http://192.168.20.10:9000` dans Firefox avec mention « Non sécurisé » ;
  champs de connexion vides sur la capture (aucun identifiant affiché).
  L’accueil « Welcome to Graylog! » présente Search, Streams, Alerts,
  Dashboards, Enterprise, Security, System ; l’activité récente indique
  « The stream Linux Stream was created by Administrator ». Le pied de page des
  captures web identifie Graylog 6.1.12+23f653e, Eclipse Adoptium 17.0.15 et
  Linux 5.15.0-142-generic.
- **Comptes administrateur (p. 39, figure 22, non publiée)** : le texte
  recommande de créer un compte nominatif ensuite ; la capture liste des
  comptes réels avec noms et adresses e-mail. Elle est exclue pour protéger
  les données personnelles de tiers.
- **Input Syslog UDP (p. 41–43, figures 24 à 27 = captures 14 à 17)** :
  System > Inputs > `Syslog UDP` > Launch new input ; titre `Rsyslog_Linux`,
  nœud `f2f5f37c / graylog`, bind `0.0.0.0`, port `514`, options « Allow
  overriding date » et « Store full message » cochées. L’Input est `RUNNING`,
  identifiant `6867dc8a1c2f2c7be2dbeda0` ; paramètres visibles :
  `charset_name: UTF-8`, `expand_structured_data: false`, `force_rdns: false`,
  `number_worker_threads: 2`, `override_source: <empty>`,
  `recv_buffer_size: 262144`, `store_full_message: true`,
  `timezone: NotSet`.
- **Index Set (p. 43–44, figures 28 et 29 = capture 18)** : System > Indices >
  Create Index Set ; titre `Linux Index`, description « Index pours Logs
  Linux », préfixe `linux_index`. La figure 28 (aperçu de 800 × 285 px) est
  exclue pour hauteur insuffisante.
- **Stream (p. 45–46, figures 30 à 32 = captures 19 à 21)** : Create stream
  `Linux Stream` sur l’Index Set `Linux Index` ; dans les règles du stream,
  type `match input`, Input `Rsyslog_Linux (Syslog UDP)`, résultat
  « gl_source_input must match input Rsyslog_Linux ». Le stream apparaît dans
  la liste `Running` à 0 msg/s avant émission.
- **Première recherche (p. 47, figure 33 = capture 22)** : le 4 juillet 2025 à
  16:45:05 sur `Linux Stream`, fenêtre 5 minutes, sans filtre : 0 résultat en
  54 ms. Cela précède l’envoi des journaux par `srv-test`.
- **Scripts et journal** :
  [`../scripts/06-configurer-graylog.sh`](../scripts/06-configurer-graylog.sh)
  pour `server.conf` ; [`../logs/02-extrait-configuration-graylog.log`](../logs/02-extrait-configuration-graylog.log).

## Fiche 8 — Client rsyslog, tests, résultats et preuves

- **Client rsyslog (p. 47–49, figures 34 et 35 = captures 23 et 24)** :
  `sudo apt-get update`, `sudo apt-get install rsyslog`,
  `sudo systemctl status rsyslog` (actif depuis le 4 juillet 2025 14:27:42 UTC,
  PID 943, 1,8 Mo) ; fichier `/etc/rsyslog.d/10-graylog.conf` avec la ligne
  unique `*.* @192.168.20.10:514;RSYSLOG_SyslogProtocol23Format`. `*.*` =
  tous les journaux, `@` = UDP (`@@` = TCP), `192.168.20.10:514` = Input
  Graylog, `RSYSLOG_SyslogProtocol23Format` = format Syslog 23. Le mémoire
  cite `sudo systemctl restart rsyslog.service` sans capture dédiée ; la
  réception dans Graylog en est la preuve fonctionnelle. Fichier :
  [`../configs/10-graylog.conf`](../configs/10-graylog.conf) ; script :
  [`../scripts/07-configurer-rsyslog-client.sh`](../scripts/07-configurer-rsyslog-client.sh).
- **Preuves de collecte et de recherche (p. 50–54, figures 36 à 39 = captures 25 à 28)** :

| Date/heure | Requête | Résultat constaté | Capture |
|---|---|---|---|
| 5 juil. 2025 12:46:31 | `source:srv\-test` (fenêtre 5 min, stream Linux Stream) | 5 résultats en 11 ms ; lignes source `srv-test` : `Removed session 3.` (12:42:04.443), `session-3.scope: Deactivated successfully.` (12:42:04.442), `pam_unix(sudo:session): session closed for user root` (12:42:04.416), `Session 3 logged out...` (12:42:04.402) | 25 |
| 5 juil. 2025 12:59:05 | Stream `Linux Stream`, fenêtre 2 h, sans filtre | 18 ms ; compteur total tronqué en bord d’image (commence par « 3 ») ; barres entre 11:15 et 13:00 ; `Failed password for test from 192.168.20.1 port 50294 ssh2` (12:58:18.450), `pam_unix(sshd:auth): authentication failure ; ... user=test` (12:58:16.278), fins de session | 26 |
| 5 juil. 2025 13:01:53 | `message:Failed password AND application_name:sshd AND source:srv\-test` | 2 résultats en 130 ms ; `Failed password ...` (12:58:18.450) **et** `Accepted password for test from 192.168.20.1 port 49982 ssh2` (12:06:46.268) | 27 |
| 5 juil. 2025 13:10:12 | `message:"192.168.20.1"` | 5 résultats en 17 ms : `Failed password` (12:58:18.450), `pam_unix` failure (12:58:16.278), `Disconnected from user test 192.168.20.1 port 49982` (12:58:07.970), `Received disconnect ...` (12:58:07.961), `Accepted password` (12:06:46.268) | 28 |

- **Niveau de preuve** : les services sont prouvés actifs par `systemctl
  status` (captures 06, 09, 11, 23) ; l’Input, l’Index Set et le Stream par
  l’interface Graylog (17 à 21) ; la collecte par des lignes `srv-test`
  horodatées dans Graylog (25 à 28). Aucun fichier de log brut, aucune capture
  réseau (Wireshark/tcpdump) et aucun journal d’exécution horodaté ne sont
  joints : les fichiers de `logs/` sont des extraits de synthèse clairement
  libellés.
- **Anomalie du filtre SSH (capture 27)** : la requête avec `message:Failed
  password AND application_name:sshd AND source:srv\-test` affiche aussi une
  ligne `Accepted password`. Cela contredit un filtrage strict ; cause
  possible : syntaxe/opérateur de recherche, rafraîchissement ou capture prise
  avant application complète. À rejouer avant de conclure. De plus, le texte
  cite `source:srv\test` alors que la capture utilise `source:srv\-test`
  (antislash d’échappement).
- **Compteur tronqué (capture 26)** : le total des résultats est coupé en bord
  d’image ; il n’est pas reconstitué.
- **Script** : [`../scripts/08-tester-collecte-logs.sh`](../scripts/08-tester-collecte-logs.sh) ;
  extrait : [`../logs/03-extrait-client-rsyslog-tests.log`](../logs/03-extrait-client-rsyslog-tests.log).

## Fiche 9 — Sécurité, limites et problèmes

- **Secrets de laboratoire** : le mémoire affiche en clair le secret
  `PASSWORD_SECRET`, le mot de passe admin et son hash SHA-256, ainsi que le
  mot de passe initial OpenSearch. Aucun n’est reproduit dans le dépôt ; les
  configurations et scripts utilisent des placeholders ou des variables
  d’environnement. Toute réutilisation doit générer de nouveaux secrets.
- **Données personnelles** : le mémoire contient noms d’auteurs, de membres du
  jury, de tiers et adresses e-mail (figure 22), un chemin utilisateur Windows
  (figure 3) et une planification nominative (figures 40–41). Le PDF n’est pas
  publié, ces captures sont exclues et aucun nom n’est repris dans les textes.
- **Exposition réseau** : Graylog est servi en HTTP clair sur
  `0.0.0.0:9000` ; OpenSearch écoute sur `127.0.0.1` mais avec
  `plugins.security.disabled: true` ; MongoDB est supposé local sans
  authentification décrite ; rsyslog envoie tout en UDP sans TLS ni file
  d’attente. Le montage convient à un laboratoire isolé, pas à une production
  exposée.
- **Objectifs non prouvés** : la conclusion et les objectifs mentionnent
  l’intégration d’équipements réseau (pare-feu, routeur MikroTik, switchs),
  des dashboards personnalisés et des règles d’alerte. Aucune capture ni
  commande du corps technique ne les montre : ils sont déclarés hors
  périmètre prouvé.
- **Écarts de forme** : coquille `deamon-reload` dans le texte (corrigée en
  `daemon-reload`) ; `-Xms4g` répété deux fois dans le texte alors que la
  capture 08 montre `-Xms4g` et `-Xmx4g` ; `server.yml` inexistant (le fichier
  est `opensearch.yml`) ; téléchargement `libssl1.1` sans installation ;
  `apt-key` déprécié ; la numérotation des figures du mémoire va de 1 à 41,
  mais les captures 11, 12, 15, 23 et 28 sont trop petites ou courtes pour
  être publiées.

| Problème / écart | Détail dans la source | Traitement ou précaution |
|---|---|---|
| Secret, mot de passe et hash exposés | Figures 16–17 | Captures exclues ; placeholders dans `configs/graylog-server.conf` ; variables d’environnement dans les scripts |
| Noms et e-mails de tiers | Figures 3, 22, 40–41 | Captures exclues ; PDF non publié ; aucun nom dans les textes |
| Captures illisibles ou trop courtes | Figures 11, 12, 15, 23, 28 | Exclues ; `opensearch.yml` reconstitué dans `configs/` |
| Coquilles JVM et systemd | `-Xms4g` dupliqué ; `deamon-reload` | Corrigés en `-Xms4g`/`-Xmx4g` et `daemon-reload` |
| `libssl1.1` sans installation | Téléchargement `.deb` sans commande | Étape non reprise, commentée dans le script 02 |
| Filtre SSH incohérent | Figure 38 : `Accepted password` dans un filtre `Failed password` | Signalé, requête à rejouer |
| Requête `source:srv\test` | Antislash manquant dans le texte | Normalisée en `source:srv\-test` |
| Compteur tronqué | Figure 37 | Seules les lignes visibles sont citées |
| Redémarrage rsyslog non capturé | Seule la réception prouve l’envoi | Script 07 fourni ; preuve par recherche Graylog |
| Sécurité insuffisante | HTTP clair, OpenSearch sans auth, UDP sans TLS | Labo isolé uniquement ; évolutions listées en conclusion |
| Dashboards, alertes, équipements réseau | Annoncés sans capture | Hors périmètre prouvé |
| Aucune durée globale | Dates de captures uniquement | Aucune durée inventée ; fenêtre de preuves indiquée |

## Fiche 10 — Traçabilité

- **Document de référence** : `MEMOIRE Graylog.pdf`, 68 pages, 5 086 616
  octets, SHA-256 `722f44b7d9bdf978d5f9cbaedcc83802eb08a913584dab564a990317494b1f17`,
  PDF 1.7, A4, créé et modifié le 10 juillet 2025 à 20:02 WAT avec Word LTSC.
  Non copié dans le dépôt ; aucune copie dans `document/`.
- **Structure du mémoire** : pages de garde, dédicaces, remerciements et liste
  des figures (non publiés) ; introduction et concepts (Graylog, OpenSearch,
  MongoDB, rsyslog) ; chapitre 1 installation et configuration (VM, Netplan,
  Java, MongoDB, OpenSearch, Graylog, Input/Index/Stream, rsyslog, tests) ;
  chapitre 2 évaluation (organisation, intervenants, Microsoft Project, Gantt,
  charges) et conclusion.
- **Captures** : 41 figures dans le mémoire ; 28 captures réelles publiées dans
  `screenshots/` (figures 4–10, 13–14, 18–21, 24–27, 29–39), nommées
  `01-…png` à `28-…png`. Résolutions : 1000 × 414 à 1380 × 905 px, toutes
  ≥ 800 × 400 px (une capture large de 800 × 521 px). Les figures 1–2 sont
  remplacées par le schéma original ; 3, 11–12, 15–17, 22–23, 28, 40–41 sont
  exclues (données personnelles, secrets, taille insuffisante ou hors sujet).
- **Configurations (8 fichiers dans `configs/`)** :
  `netplan-graylog.yaml`, `netplan-srv-test.yaml`, `mongodb-org-6.0.list`,
  `opensearch-2.x.list`, `opensearch.yml`, `opensearch-jvm.options`,
  `graylog-server.conf`, `10-graylog.conf`. Aucun secret réel.
- **Scripts (8 fichiers dans `scripts/`, syntaxe `bash -n` OK)** :
  `01-preparer-hotes-ubuntu.sh`, `02-installer-java-et-mongodb.sh`,
  `03-installer-opensearch.sh`, `04-configurer-opensearch.sh`,
  `05-installer-graylog.sh`, `06-configurer-graylog.sh`,
  `07-configurer-rsyslog-client.sh`, `08-tester-collecte-logs.sh`.
  `configs/opensearch.yml` est un YAML valide ; les fichiers de dépôt APT
  reproduisent les lignes du mémoire.
- **Journaux (3 fichiers dans `logs/`, 3,5 à 4,0 Ko)** :
  `01-extrait-installation-serveur.log`,
  `02-extrait-configuration-graylog.log`,
  `03-extrait-client-rsyslog-tests.log`. Ce sont des extraits de synthèse
  clairement libellés, pas des journaux d’exécution horodatés.
- **Schéma** : `schemas/architecture.svg` (écrit pour la fiche, thème
  bleu-vert distinct) rendu en PNG 1440 × 1000 via Chromium headless ;
  vérifié visuellement.
- **Publication** : fiche `21-15` publiée le 24 décembre 2026 dans
  `sysadmin-lab`, catégorie *Projets personnels & académiques*
  (`21-projets-personnels`). Le PDF source reste hors dépôt.
