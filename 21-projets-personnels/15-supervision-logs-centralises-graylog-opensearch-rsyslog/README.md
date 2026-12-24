# Supervision centralisée des logs avec Graylog, OpenSearch et rsyslog

## Objectif

Mettre en place une chaîne de **collecte et de recherche centralisées de journaux
Linux** en laboratoire virtualisé : deux VM Ubuntu Server 22.04 sous VMware
Workstation sur un réseau NAT dédié, un serveur `graylog-srv`
(`192.168.20.10`) portant **Java 17, MongoDB 6.0, OpenSearch 2.x et Graylog
6.1**, et une machine cliente `srv-test` (`192.168.20.20`) dont **rsyslog**
transmet tous les journaux en **Syslog UDP 514**. Côté Graylog, l'Input
`Rsyslog_Linux`, l'Index Set `Linux Index` et le Stream `Linux Stream` sont
configurés pour router les messages, puis les recherches `source:srv\-test`,
échecs d'authentification SSH et `message:"192.168.20.1"` sont testées dans
l'interface web.

La fiche s'appuie sur un mémoire de **68 pages** (ESGAE, LP-ARS 2024-2025,
juillet 2025). Le PDF source **n'est pas publié** : il contient les noms des
auteurs, des membres du jury et des tiers, ainsi que des secrets de laboratoire.
Seules **28 captures sélectionnées**, **8 configurations**, **8 scripts bash**
et **3 extraits de synthèse** sont publiés, avec des valeurs sensibles
remplacées par des placeholders.

## Environnement

| Élément | Détail |
|---|---|
| Source | Mémoire `MEMOIRE Graylog.pdf`, 68 pages, 5 086 616 octets, SHA-256 `722f44b7d9bdf978d5f9cbaedcc83802eb08a913584dab564a990317494b1f17`, PDF 1.7 A4, créé et modifié le 10 juillet 2025 à 20:02 WAT (Word LTSC). Non joint au dépôt |
| Cadre | ESGAE — LP-ARS 2024-2025, mémoire sur la gestion des logs centralisés pour les équipements réseaux Linux (juillet 2025) ; auteurs et jury non reproduits |
| Hyperviseur | VMware Workstation 17.5.x, ISO Ubuntu Server 22.04 LTS 64-bit, réseau NAT `Vmnet4` `192.168.20.0/24`, passerelle `192.168.20.2` |
| VM `graylog-srv` | `192.168.20.10/24`, 2 vCPU, 8 Go de RAM (8192 Mo), disque 100 Go, utilisateur `admin`, OpenSSH non coché |
| VM `srv-test` | `192.168.20.20/24`, même dimensionnement, machine source des journaux |
| Réseau | Netplan `/etc/netplan/net-conf.yaml` : version 2, renderer `NetworkManager`, `ens33`, DNS `8.8.8.8` et `8.8.4.4`, DHCP désactivé |
| Java | OpenJDK 17 JRE headless (`openjdk-17-jre-headless`) |
| MongoDB | 6.0 (`mongodb-org`), clé GPG `server-6.0.asc`, dépôt `jammy/mongodb-org/6.0`, service `mongod`, écoute locale `127.0.0.1:27017` |
| OpenSearch | 2.x, dépôt `artifacts.opensearch.org/releases/bundle/opensearch/2.x/apt`, nœud unique `cluster.name: graylog`, `network.host: 127.0.0.1`, `plugins.security.disabled: true`, heap JVM `-Xms4g` / `-Xmx4g` |
| Graylog | 6.1 (capture 6.1.12+23f653e), dépôt `graylog-6.1-repository_latest.deb`, service `graylog-server`, web `http://192.168.20.10:9000`, `root_username = admin`, `http_bind_address = 0.0.0.0:9000` |
| Secret/hash Graylog | Générés avec `pwgen -N 1 -s 96` et `sha256sum` ; **valeurs réelles non publiées**, placeholders dans `configs/graylog-server.conf` |
| Collecte | `rsyslog` sur `srv-test`, `/etc/rsyslog.d/10-graylog.conf` : `*.* @192.168.20.10:514;RSYSLOG_SyslogProtocol23Format` (UDP 514, Syslog 23) |
| Livrables publiés | `README.md`, `rapport/audit.md` (10 fiches), 28 captures dans `screenshots/`, 8 fichiers dans `configs/`, 8 scripts dans `scripts/`, 3 journaux de synthèse dans `logs/`, schéma `schemas/architecture.svg` + PNG 1440 × 1000 |
| Hors périmètre prouvé | Pare-feu, routeur MikroTik, switchs, dashboards et règles d'alerte sont annoncés en conclusion ou en objectifs mais ne figurent dans aucune capture ni commande du corps technique |

## Architecture

![Architecture Graylog : VM srv-test rsyslog UDP 514 vers graylog-srv, Input Rsyslog_Linux, Stream Linux Stream, Index Linux Index, OpenSearch, MongoDB et MongoDB de configuration](schemas/architecture.png)

Source vectorielle : [`schemas/architecture.svg`](schemas/architecture.svg).
Configurations : [`configs/`](configs/) · scripts :
[`scripts/`](scripts/) · journaux de synthèse : [`logs/`](logs/).

```
srv-test 192.168.20.20                          graylog-srv 192.168.20.10
rsyslog (/etc/rsyslog.d/10-graylog.conf)         Graylog 6.1 (:9000)
  *.* @192.168.20.10:514;...                       │ HTTP web (admin)
        │ Syslog UDP 514                          ▼
        └─────────────────────────────────▶ Input Rsyslog_Linux (Syslog UDP :514)
                                                   │ règle match input (gl_source_input)
                                                   ▼
                                            Stream Linux Stream
                                                   │ routage
                                                   ▼
                                            Index Set Linux Index (préfixe linux_index)
                                                   │
                                                   ▼
                                            OpenSearch 2.x (127.0.0.1, nœud unique)
            MongoDB 6.0 (127.0.0.1:27017) ◀── configuration, utilisateurs, streams, règles
```

- **Flux de collecte** : `rsyslog` sur `srv-test` envoie tous les journaux
  (`*.*`) en UDP vers `192.168.20.10:514` au format
  `RSYSLOG_SyslogProtocol23Format`. Graylog reçoit dans l'Input
  `Rsyslog_Linux`, route par la règle `match input` du Stream `Linux Stream`
  vers l'Index Set `Linux Index`, puis stocke et indexe dans OpenSearch.
- **Rôle des composants** : Graylog porte l'interface web, les Inputs, Index
  Sets, Streams et la recherche ; OpenSearch indexe et stocke les journaux ;
  MongoDB conserve la configuration Graylog (et non les journaux) ; Java 17
  exécute Graylog ; rsyslog collecte les événements locaux de `srv-test`.
- **Accès** : navigateur administratif sur `http://192.168.20.10:9000` en
  **HTTP non sécurisé** ; OpenSearch écoute en local avec la sécurité
  désactivée. C'est un montage de laboratoire isolé, pas une architecture de
  production.
- **Cloisonnement des preuves** : les captures montrent les services actifs,
  la configuration de l'Input, de l'Index Set et du Stream, puis les
  recherches horodatées des 4 et 5 juillet 2025.

## Étapes clés

1. **Deux VM Ubuntu Server 22.04 et réseau statique** — création VMware
   (2 vCPU, 8 Go, 100 Go), réseau NAT `Vmnet4`, installation Ubuntu et
   OpenSSH non coché. Configuration Netplan de `graylog-srv`
   (`192.168.20.10/24`) et de `srv-test` (`192.168.20.20/24`) avec route par
   défaut via `192.168.20.2`. Captures 01 à 03 ; configurations
   [`configs/netplan-graylog.yaml`](configs/netplan-graylog.yaml) et
   [`configs/netplan-srv-test.yaml`](configs/netplan-srv-test.yaml) ; script
   [`scripts/01-preparer-hotes-ubuntu.sh`](scripts/01-preparer-hotes-ubuntu.sh) ;
   extrait [`logs/01-extrait-installation-serveur.log`](logs/01-extrait-installation-serveur.log).
2. **Java 17 et MongoDB 6.0** — `sudo apt install openjdk-17-jre-headless -y` ;
   clé GPG `https://www.mongodb.org/static/pgp/server-6.0.asc`, dépôt
   [`configs/mongodb-org-6.0.list`](configs/mongodb-org-6.0.list),
   `apt-key add` (avertissement de dépréciation visible), `apt install -y
   mongodb-org`, puis `systemctl enable --now mongod`. Captures 04 à 06 ;
   script [`scripts/02-installer-java-et-mongodb.sh`](scripts/02-installer-java-et-mongodb.sh).
   Le mémoire télécharge aussi `libssl1.1_1.1.1f-1ubuntu2.24_amd64.deb` sans
   montrer de commande d'installation : cette étape n'est pas reprise.
3. **OpenSearch 2.x** — clé `opensearch.pgp` déarmée dans
   `/usr/share/keyrings/opensearch-keyring`, dépôt
   [`configs/opensearch-2.x.list`](configs/opensearch-2.x.list), installation
   avec un mot de passe admin initial passé par variable d'environnement (non
   publié). Configuration `opensearch.yml` (cluster `graylog`, `node.name:
   ${HOSTNAME}`, `network.host: 127.0.0.1`, `single-node`,
   `action.auto_create_index: false`, sécurité désactivée) et heap JVM 4 Go.
   `opensearch.yml` et `jvm.options` : [`configs/opensearch.yml`](configs/opensearch.yml),
   [`configs/opensearch-jvm.options`](configs/opensearch-jvm.options) ; scripts
   [`scripts/03-installer-opensearch.sh`](scripts/03-installer-opensearch.sh) et
   [`scripts/04-configurer-opensearch.sh`](scripts/04-configurer-opensearch.sh) ;
   captures 07 à 09.
4. **Graylog 6.1 et secrets de configuration** — dépôt
   `graylog-6.1-repository_latest.deb`, `apt install graylog-server -y`.
   Génération de `PASSWORD_SECRET=$(pwgen -N 1 -s 96)` et du SHA-256 du mot de
   passe admin, puis renseignement de `/etc/graylog/server/server.conf` :
   `password_secret`, `root_password_sha2`, `root_username = admin`,
   `http_bind_address = 0.0.0.0:9000`, `http_publish_uri =
   http://192.168.20.10:9000/`. Les figures 16 et 17 du mémoire montrent les
   valeurs réelles (secret et hash) : **elles ne sont pas publiées** ;
   [`configs/graylog-server.conf`](configs/graylog-server.conf) n'affiche que
   des placeholders. Scripts
   [`scripts/05-installer-graylog.sh`](scripts/05-installer-graylog.sh) et
   [`scripts/06-configurer-graylog.sh`](scripts/06-configurer-graylog.sh) ;
   `daemon-reexec`, `enable --now graylog-server` ; captures 10 et 11 ;
   extrait [`logs/02-extrait-configuration-graylog.log`](logs/02-extrait-configuration-graylog.log).
5. **Interface web Graylog** — `http://192.168.20.10:9000`, écran de connexion
   puis accueil « Welcome to Graylog! » avec les menus Search, Streams,
   Alerts, Dashboards, Enterprise, Security et System ; activité récente
   « The stream Linux Stream was created by Administrator ». Captures 12 et 13.
   La capture de création de comptes nominatifs (figure 22) contient noms et
   adresses e-mail de tiers : elle est exclue.
6. **Input Syslog UDP `Rsyslog_Linux`** — System > Inputs, type Syslog UDP,
   titre `Rsyslog_Linux`, nœud `f2f5f37c / graylog`, bind `0.0.0.0`, port
   `514`, options « Allow overriding date » et « Store full message »
   cochées. L'Input est `RUNNING` avec 0 msg/s avant émission. Captures 14 à
   17 ; extrait [`logs/02-extrait-configuration-graylog.log`](logs/02-extrait-configuration-graylog.log).
7. **Index Set et Stream** — System > Indices : Create Index Set `Linux Index`
   (description « Index pours Logs Linux », préfixe `linux_index`). Streams :
   Create stream `Linux Stream` sur `Linux Index`, puis règle `match input`
   sur `Rsyslog_Linux (Syslog UDP)` (`gl_source_input must match input
   Rsyslog_Linux`). Le stream apparaît `Running` à 0 msg/s. Captures 18 à 21.
8. **Client rsyslog sur `srv-test`** — `apt-get install rsyslog`,
   `/etc/rsyslog.d/10-graylog.conf` :
   `*.* @192.168.20.10:514;RSYSLOG_SyslogProtocol23Format` (`@` = UDP,
   `@@` = TCP), puis `systemctl restart rsyslog.service`. Captures 23 et 24 ;
   configuration [`configs/10-graylog.conf`](configs/10-graylog.conf) ; script
   [`scripts/07-configurer-rsyslog-client.sh`](scripts/07-configurer-rsyslog-client.sh).
9. **Réception et recherches de validation** — première recherche sur
   `Linux Stream` le 4 juillet 2025 à 16:45:05 : 0 résultat (capture 22).
   Après émission depuis `srv-test` : `source:srv\-test` renvoie 5 journaux
   le 5 juillet à 12:46:31 ; un test `ssh test@192.168.20.20` avec mauvais mot
   de passe produit `Failed password for test from 192.168.20.1 port 50294
   ssh2` à 12:58:18.450 ; les filtres `message:Failed password AND
   application_name:sshd AND source:srv\-test` et `message:"192.168.20.1"`
   sont testés (captures 25 à 28). Script
   [`scripts/08-tester-collecte-logs.sh`](scripts/08-tester-collecte-logs.sh) ;
   extrait [`logs/03-extrait-client-rsyslog-tests.log`](logs/03-extrait-client-rsyslog-tests.log).

## Résultat prouvé

Le mémoire contient 41 figures ; **28 captures réelles sont publiées** dans
`screenshots/` (figures 4 à 10, 13, 14, 18 à 21, 24 à 27, 29 à 39). Les
captures montrent des services actifs, l'interface Graylog et des recherches
horodatées ; le PDF source n'est pas diffusé.

**Preuves de services actifs (captures terminal) :**

| Service | Capture | Constat |
|---|---|---|
| `mongod.service` | 06 (`screenshots/06-service-mongod-actif.png`) | Actif depuis le 26 juin 2025 13:44:59 UTC ; PID 20106 ; 68,0 Mo ; `mongod --config /etc/mongod.conf` |
| `opensearch.service` | 09 (`screenshots/09-service-opensearch-actif.png`) | Actif depuis le 4 juillet 2025 13:29:18 UTC ; PID 1013 (Java) ; 4,6 Go ; heap JVM réglé dans la capture 08 |
| `graylog-server.service` | 11 (`screenshots/11-service-graylog-server-actif.png`) | Actif depuis le 4 juillet 2025 13:28:37 UTC ; PID 1112 ; 1,2 Go ; 261 tâches |
| `rsyslog.service` (`srv-test`) | 23 (`screenshots/23-service-rsyslog-srv-test.png`) | Actif depuis le 4 juillet 2025 14:27:42 UTC ; PID 943 (`rsyslogd -n -iNONE`) ; 1,8 Mo |
| Interface web Graylog | 12 et 13 | `http://192.168.20.10:9000` (HTTP non sécurisé) ; page d'accueil chargée ; version 6.1.12+23f653e sur Eclipse Adoptium 17.0.15 et Linux 5.15.0-142-generic |

**Configuration Graylog prouvée par les captures :**

| Objet | Constat visible |
|---|---|
| Input | `Rsyslog_Linux`, type Syslog UDP, état `RUNNING`, bind `0.0.0.0`, port `514`, `store_full_message: true`, `number_worker_threads: 2`, `charset_name: UTF-8`, `timezone: NotSet` (captures 14 à 17) |
| Index Set | `Linux Index`, préfixe `linux_index`, description « Index pours Logs Linux » (capture 18) |
| Stream | `Linux Stream` sur `Linux Index` ; règle `match input` = `Rsyslog_Linux (Syslog UDP)` ; état `Running`, 0 msg/s avant émission (captures 19 à 21) |
| Client rsyslog | `*.* @192.168.20.10:514;RSYSLOG_SyslogProtocol23Format` dans `/etc/rsyslog.d/10-graylog.conf` (capture 24) |

**Preuves de collecte et de recherche (interface Graylog, juillet 2025) :**

| Date/heure | Requête / action | Résultat constaté | Capture |
|---|---|---|---|
| 4 juil. 2025 16:45:05 | Stream `Linux Stream`, fenêtre 5 min, sans filtre | 0 résultat ; « Query executed in 54ms » — avant envoi des journaux | 22 |
| 5 juil. 2025 12:46:31 | `source:srv\-test`, fenêtre 5 min | 5 résultats en 11 ms ; lignes source `srv-test` : `Removed session 3.` (12:42:04.443), `session-3.scope: Deactivated successfully.` (12:42:04.442), `pam_unix(sudo:session): session closed for user root` (12:42:04.416), `Session 3 logged out...` (12:42:04.402) | 25 |
| 5 juil. 2025 12:59:05 | Stream `Linux Stream`, fenêtre 2 h, sans filtre | 18 ms ; compteur tronqué en bord de capture (commence par « 3 ») ; graphique multi-barres ; ligne `Failed password for test from 192.168.20.1 port 50294 ssh2` à 12:58:18.450 et `pam_unix(sshd:auth): authentication failure ... user=test` à 12:58:16.278 | 26 |
| 5 juil. 2025 13:01:53 | `message:Failed password AND application_name:sshd AND source:srv\-test` | 2 résultats en 130 ms ; `Failed password ...` (12:58:18.450) **et** une ligne `Accepted password ...` (12:06:46.268) : incohérence à rejouer | 27 |
| 5 juil. 2025 13:10:12 | `message:"192.168.20.1"` | 5 résultats en 17 ms : `Failed password` (12:58:18.450), `pam_unix` failure (12:58:16.278), `Disconnected from user test 192.168.20.1 port 49982` (12:58:07.970), `Received disconnect ...` (12:58:07.961), `Accepted password ...` (12:06:46.268) | 28 |

**Captures publiées (28) :**

| Capture | Ce qu'elle montre |
|---|---|
| ![Installation Ubuntu Server](screenshots/01-installation-ubuntu-server.png) | Figure 4 — console d'installation Ubuntu Server (« Installation du système ») |
| ![Netplan graylog](screenshots/02-configuration-netplan-graylog.png) | Figure 5 — Netplan de `graylog-srv` : `192.168.20.10/24`, passerelle `192.168.20.2`, DNS, DHCP off |
| ![Netplan srv-test](screenshots/03-configuration-netplan-srv-test.png) | Figure 6 — Netplan de `srv-test` : `192.168.20.20/24` |
| ![Installation OpenJDK 17](screenshots/04-installation-openjdk-17.png) | Figure 7 — installation d'`openjdk-17-jre-headless` (19 paquets, 51,1 Mo) |
| ![Dépôt MongoDB 6.0](screenshots/05-depot-mongodb-6.0.png) | Figure 8 — clé GPG `server-6.0.asc`, ajout du dépôt MongoDB 6.0, `apt update` |
| ![Service mongod actif](screenshots/06-service-mongod-actif.png) | Figure 9 — `systemctl status mongod` actif (PID 20106, 68 Mo) |
| ![Clé GPG OpenSearch](screenshots/07-cle-gpg-opensearch.png) | Figure 10 — téléchargement de la clé OpenSearch, keyring et dépôt 2.x |
| ![Options JVM OpenSearch](screenshots/08-options-jvm-opensearch.png) | Figure 13 — `/etc/opensearch/jvm.options` avec `-Xms4g` et `-Xmx4g` |
| ![Service OpenSearch actif](screenshots/09-service-opensearch-actif.png) | Figure 14 — `systemctl status opensearch` actif (PID 1013, 4,6 Go) |
| ![Configuration Graylog server.conf](screenshots/10-configuration-server-conf-graylog.png) | Figure 18 — extrait de `server.conf` : `http_bind_address = 0.0.0.0:9000`, `http_publish_uri` (sans secret) |
| ![Service graylog-server actif](screenshots/11-service-graylog-server-actif.png) | Figure 19 — `systemctl status graylog-server` actif (PID 1112, 1,2 Go) |
| ![Écran de connexion Graylog](screenshots/12-ecran-connexion-graylog.png) | Figure 20 — écran de connexion de Graylog (`192.168.20.10:9000`, champs vides) |
| ![Accueil Graylog](screenshots/13-accueil-graylog.png) | Figure 21 — page d'accueil Graylog, activité récente du stream `Linux Stream` |
| ![Sélection Input Syslog UDP](screenshots/14-selection-input-syslog-udp.png) | Figure 24 — liste des types d'Input, choix `Syslog UDP` |
| ![Création Input rsyslog](screenshots/15-creation-input-rsyslog-linux.png) | Figure 25 — formulaire « Launch new Syslog UDP input » : titre `Rsyslog_Linux`, port 514 |
| ![Options Input](screenshots/16-options-input-store-full-message.png) | Figure 26 — options de l'Input : Store full message, time zone |
| ![Input actif](screenshots/17-input-rsyslog-linux-actif.png) | Figure 27 — Input `Rsyslog_Linux` actif `RUNNING` avec ses paramètres |
| ![Création index set](screenshots/18-creation-index-set-linux.png) | Figure 29 — création de l'Index Set `Linux Index` (préfixe `linux_index`) |
| ![Création stream](screenshots/19-creation-stream-linux.png) | Figure 30 — création du Stream `Linux Stream` rattaché à `Linux Index` |
| ![Règle match input](screenshots/20-regle-stream-match-input.png) | Figure 31 — règle `match input` sur `Rsyslog_Linux (Syslog UDP)` |
| ![Liste des streams](screenshots/21-liste-streams-linux.png) | Figure 32 — liste des Streams avec `Linux Stream` en `Running` |
| ![Recherche stream Linux](screenshots/22-recherche-logs-stream-linux.png) | Figure 33 — première recherche sur `Linux Stream` : 0 résultat à 16:45:05 |
| ![Service rsyslog srv-test](screenshots/23-service-rsyslog-srv-test.png) | Figure 34 — `systemctl status rsyslog` actif sur `srv-test` |
| ![Config rsyslog 10-graylog](screenshots/24-configuration-rsyslog-10-graylog.png) | Figure 35 — nano `/etc/rsyslog.d/10-graylog.conf` avec la ligne d'envoi UDP |
| ![Logs srv-test reçus](screenshots/25-logs-srv-test-recus.png) | Figure 36 — recherche `source:srv\-test` : 5 journaux reçus et horodatés |
| ![Échecs SSH](screenshots/26-filtre-echecs-connexion-ssh.png) | Figure 37 — vue du stream montrant l'échec `Failed password` et les logs de session |
| ![Filtre Failed password](screenshots/27-filtre-ssh-failed-password.png) | Figure 38 — filtre SSH/`Failed password`/`srv-test` : 2 résultats, dont un `Accepted password` incohérent |
| ![Filtre adresse IP source](screenshots/28-filtre-adresse-ip-source.png) | Figure 39 — recherche `message:"192.168.20.1"` : 5 résultats horodatés |

**Éléments écartés de la publication :** figures 1 et 2 (schémas, remplacés par
un schéma vectoriel original) ; figure 3 (chemin Windows contenant un nom de
compte) ; figures 11 et 12 (captures `opensearch.yml` trop courtes, ≤ 281 px de
hauteur, contenu repris dans `configs/opensearch.yml`) ; figure 15 (capture
d'installation Graylog de 252 px de hauteur) ; figures 16 et 17 (secret et hash
réels) ; figure 22 (comptes nominatifs et adresses e-mail) ; figure 23
(463 × 229 px, sous le seuil de lisibilité) ; figure 28 (800 × 285 px, hauteur
insuffisante) ; figures 40 et 41 (planification Microsoft Project et Gantt,
hors périmètre technique et nominatives). Aucun nom d'auteur, de jury ou de
tiers, aucun secret ni hash réel n'est reproduit dans les fichiers texte.

Journaux de synthèse (extraits rédigés, sans secret ni nom de tiers) :

- [`logs/01-extrait-installation-serveur.log`](logs/01-extrait-installation-serveur.log) — VM, Netplan, Java 17, MongoDB 6.0, OpenSearch 2.x.
- [`logs/02-extrait-configuration-graylog.log`](logs/02-extrait-configuration-graylog.log) — Graylog 6.1, interface, Input, Index Set, Stream.
- [`logs/03-extrait-client-rsyslog-tests.log`](logs/03-extrait-client-rsyslog-tests.log) — client rsyslog, recherches, anomalies et limites.

## Problèmes rencontrés

| Problème / constat | Détail dans la source | Traitement dans la fiche |
|---|---|---|
| Secrets et hash exposés dans les captures | Figures 16 et 17 : secret généré, mot de passe admin en clair et hash SHA-256, valeurs réelles dans `server.conf` | Figures exclues ; placeholders dans `configs/graylog-server.conf` et scripts ; aucune valeur réelle dans le dépôt |
| Noms de tiers dans les captures | Figure 3 : chemin utilisateur Windows ; figure 22 : comptes avec noms et e-mails ; figures 40–41 : planification nominative | Captures non publiées ; aucun nom repris dans les textes ; schémas redessinés |
| Captures sous le seuil ou trop courtes | Figures 11–12 (1382 × 251, 1253 × 281), 15 (1253 × 252), 23 (463 × 229), 28 (800 × 285) | Exclues ; le contenu `opensearch.yml` est repris dans les configs |
| Coquille du texte sur la JVM OpenSearch | Le mémoire indique deux fois `-Xms4g` ; la capture 08 montre `-Xms4g` puis `-Xmx4g` | `configs/opensearch-jvm.options` et script 04 retiennent `-Xms4g` / `-Xmx4g` |
| Coquille de commande systemd | Le texte écrit `sudo systemctl deamon-reload` | Corrigé en `daemon-reload` dans le script 04 |
| Paquet `libssl1.1` sans installation | Le mémoire télécharge un `.deb` `libssl1.1` mais ne montre aucune commande `dpkg`/`apt` l'installant | Étape non reprise ; commentaire explicite dans le script 02 |
| `apt-key` déprécié | La capture 05 affiche l'avertissement `apt-key is deprecated` | Comportement fidèle à la source ; migration vers `gpg --dearmor` et `signed-by` possible ensuite |
| Sécurité insuffisante pour la production | Graylog en HTTP clair, OpenSearch sans authentification (`plugins.security.disabled: true`), Mot de passe initial OpenSearch passé en variable d'environnement, aucun TLS pour Syslog UDP | Réservé au laboratoire isolé ; mentionné dans le schéma et l'audit ; pas de secret publié |
| Input/index/stream non testés avant envoi | Le stream est créé à 0 msg/s ; la première recherche (figure 33) renvoie 0 résultat | Capturé et expliqué ; la collecte est prouvée après configuration de rsyslog |
| Anomalie du filtre SSH | Figure 38 : filtre `message:Failed password AND application_name:sshd AND source:srv\-test` renvoie aussi une ligne `Accepted password` | Signalée dans l'audit et l'extrait 03 ; requête à rejouer avant de conclure |
| Requête du texte avec un antislash manquant | Le texte cite `source:srv\test` alors que les captures montrent `source:srv\-test` | Normalisé en `source:srv\-test` dans la fiche et les scripts |
| Compteur tronqué | Figure 37 : le total des résultats est coupé en bord d'image | Signalé ; seules les lignes visibles sont citées |
| Preuves absentes pour les objectifs élargis | Pare-feu, routeur, switchs, dashboards et alertes sont annoncés en conclusion/objectifs mais absents du corps technique et des captures | Déclarés hors périmètre prouvé ; pas de capture inventée |
| Redirecteur unique sans file d'attente | `rsyslog` envoie tout en UDP (`@`) sans TLS, sans spool ni redondance | Limite documentée ; prévoir TCP/TLS et relais de secours en production |
| Redémarrage rsyslog non capturé | La commande `systemctl restart rsyslog.service` est citée mais aucune capture ne la montre ; la preuve est la réception dans Graylog | Consigné ; script 07 fourni pour rejouer |
| Aucune durée globale | Le mémoire ne donne pas de durée de projet ; seules les dates des captures et du document sont disponibles | Aucune durée inventée dans la section suivante |

## Durée et publication

- **Source** : `MEMOIRE Graylog.pdf`, 68 pages, 5 086 616 octets, SHA-256
  `722f44b7d9bdf978d5f9cbaedcc83802eb08a913584dab564a990317494b1f17`, PDF 1.7,
  A4, créé et modifié le 10 juillet 2025 à 20:02 WAT avec Word LTSC. Le PDF
  n'est **pas copié dans le dépôt** : il contient les noms des auteurs, des
  membres du jury et des tiers ainsi que des secrets de laboratoire.
- **Chronologie des preuves** : service `mongod` actif le 26 juin 2025 à
  13:44:59 UTC ; `opensearch` actif le 4 juillet 2025 à 13:29:18 UTC ;
  `graylog-server` actif le 4 juillet 2025 à 13:28:37 UTC ; `rsyslog` actif sur
  `srv-test` le 4 juillet 2025 à 14:27:42 UTC ; première recherche Graylog le
  4 juillet 2025 à 16:45:05 (0 résultat) ; recherches de collecte et de
  filtrage du 5 juillet 2025 entre 12:46:31 et 13:10:12 ; document daté du
  10 juillet 2025. **Aucune durée globale de projet n'est indiquée dans la
  source** : ces dates décrivent seulement la fenêtre des preuves (environ
  9 jours entre le premier service actif et la dernière recherche), pas une
  durée de réalisation attestée.
- **Publication** : fiche créée le **24 décembre 2026** dans `sysadmin-lab`,
  catégorie *Projets personnels & académiques* (`21-projets-personnels`),
  projet `21-15`. 28 captures, 8 configurations, 8 scripts et 3 journaux de
  synthèse sont publiés ; le PDF source ne l'est pas.
- **Auteur de la fiche** : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- **Suite possible** : activer TLS et l'authentification OpenSearch/Graylog
  hors laboratoire, ajouter une file d'attente rsyslog et un relais de secours,
  intégrer réellement pare-feu/routeur/switchs avec captures dédiées, créer des
  dashboards et alertes, rejouer le filtre SSH ambigu et joindre un journal
  d'exécution horodaté ainsi qu'une durée de projet.

Traçabilité détaillée : [`rapport/audit.md`](rapport/audit.md).
