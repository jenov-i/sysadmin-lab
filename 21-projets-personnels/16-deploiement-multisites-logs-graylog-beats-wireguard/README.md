# Déploiement multi-sites de logs centralisés avec Graylog, Beats et WireGuard

## Objectif

Mettre en place une **collecte centralisée de journaux multi-sites** en
laboratoire virtualisé : trois machines virtuelles VMware Workstation sur trois
réseaux Host-Only distincts, reliées par un **VPN WireGuard** en étoile autour
d'un serveur central `graylog-srv`. Le site central héberge **Java 17, MongoDB
6.0, OpenSearch 2.x, Graylog 6.1 et WireGuard** ; le Site A (`client-srv`,
Ubuntu 22.04) collecte ses journaux Linux avec **Filebeat 9.3.2** ; le Site B
(`winserv25`, Windows Server 2025) collecte les événements Windows avec
**Winlogbeat 9.3.2**. Les deux agents envoient leurs logs à travers le tunnel
WireGuard (`10.10.10.0/24`) vers le **Beats Input** de Graylog sur
`0.0.0.0:5044`, avec TLS désactivé puisque le transport est chiffré par
WireGuard.

La fiche s'appuie sur un mémoire de **81 pages** (ESGAE, 2025-2026). Le PDF
source **n'est pas publié** : il contient les noms des auteurs, du jury et de
tiers (organigramme, intervenants, planification) ainsi que des secrets de
laboratoire (secret Graylog, hash du mot de passe administrateur, clés
WireGuard). Seules **19 captures sélectionnées**, **10 configurations**,
**12 scripts** (10 bash et 2 PowerShell) et **3 extraits de synthèse** sont
publiés, avec les valeurs sensibles masquées ou remplacées par des placeholders.

## Environnement

| Élément | Détail |
|---|---|
| Source | Mémoire ESGAE 2025-2026, 81 pages, 4 270 870 octets, SHA-256 `5b98bab55d8b69711c58599e09a9779cd5b4056816144c1ba607259cac73d81c`. Non copié dans le dépôt |
| Cadre | Mémoire ESGAE 2025-2026 sur le déploiement multi-sites d'une solution de logs centralisée avec Graylog et Beats ; auteurs, jury et tiers non reproduits |
| Hyperviseur | VMware Workstation, réseau NAT commun pour Internet + trois réseaux Host-Only par site ; captures 01 pour les VM |
| Réseaux Host-Only | Site central `192.168.20.0/24` ; Site A Linux `192.168.40.0/24` ; Site B Windows `192.168.30.0/24` |
| VM `graylog-srv` | Ubuntu 22.04, 4 vCPU, 8 Go de RAM, 80 Go, Host-Only `192.168.20.10` (le texte) ; les captures 08, 11 et 12 affichent `192.168.20.4` — écart documenté |
| VM `client-srv` (Site A) | Ubuntu 22.04, 2 vCPU, 4 Go de RAM, 40 Go, Host-Only `192.168.40.10` ; le journal Filebeat de la capture 14 indique Ubuntu 24.04.4 LTS — écart documenté |
| VM `winserv25` (Site B) | Windows Server 2025 Standard Evaluation (build 10.0.26100), 4 vCPU, 6 Go de RAM, 60 Go, Host-Only `192.168.30.10` |
| Java | OpenJDK 17 JRE headless (`openjdk-17-jre-headless`) pour Graylog |
| MongoDB | 6.0 (`mongodb-org`), dépôt `jammy/mongodb-org/6.0`, service `mongod`, écoute `127.0.0.1:27017` |
| OpenSearch | 2.x, dépôt `artifacts.opensearch.org`, `opensearch.yml` : cluster `graylog`, `node.name: ${HOSTNAME}`, `network.host: 127.0.0.1`, nœud unique, `action.auto_create_index: false`, `plugins.security.disabled: true` ; heap JVM `-Xms4g` / `-Xmx4g` |
| Graylog | 6.1, dépôt `graylog-6.1-repository_latest.deb`, service `graylog-server`, web `http://192.168.20.10:9000` (texte) / `http://192.168.20.4:9000` (capture 08), `root_username = admin`, `http_bind_address = 0.0.0.0:9000`, `root_email` vide |
| Secrets Graylog | `password_secret` généré par `pwgen -N 1 -s 96` et `root_password_sha2` (SHA-256 du mot de passe admin) : **valeurs réelles non publiées**, placeholders dans `configs/graylog-server.conf` et masquage sur la capture 06 |
| VPN WireGuard | Réseau `10.10.10.0/24` : serveur `10.10.10.1/24` (UDP 51820, `PostUp`/`PostDown` ip_forward), Site A `10.10.10.2/24`, Site B `10.10.10.3/24`, `PersistentKeepalive = 25` ; clés réelles non publiées (placeholders et masquage captures 09 à 12) |
| Collecte Beats | Beats Input `Beats-Input`, bind `0.0.0.0`, port `5044`, 2 worker threads, TLS désactivé ; UFW `allow 5044/tcp` ; décrit par le texte (p. 46–47), sans capture de l'écran Input |
| Agents | Filebeat 9.3.2 sur Site A (`filebeat.inputs` filestream, champs `site-A`/`ubuntu`/`filebeat`, sortie `10.10.10.1:5044`) ; Winlogbeat 9.3.2 sur Site B (journaux Security, System, Application, PowerShell/Operational, Sysmon/Operational, champs `site-B`/`windows-server`/`winlogbeat`, même sortie) |
| Exploitation Graylog | Streams `Site-A`, `Site-B`, `Sécurité` (`EventID:4624` / `4625`), 4 dashboards et 3 alertes décrits dans le texte (p. 56–61) : **aucune capture** fournie |
| Livrables publiés | `README.md`, `rapport/audit.md` (10 fiches), 19 captures dans `screenshots/`, 10 fichiers dans `configs/`, 12 scripts dans `scripts/`, 3 extraits de synthèse dans `logs/`, schéma `schemas/architecture.svg` + PNG 1440 × 1000 |
| Hors périmètre prouvé | Capture du Beats Input, Streams/Dashboards/Alertes, réception d'événements Site B dans Graylog, tests négatifs du VPN, durée globale de projet |

## Architecture

![Architecture multi-sites : Site A Filebeat et Site B Winlogbeat via WireGuard 10.10.10.0/24 vers graylog-srv, Beats Input 5044, OpenSearch 2.x et MongoDB 6.0](schemas/architecture.png)

Source vectorielle : [`schemas/architecture.svg`](schemas/architecture.svg).
Configurations : [`configs/`](configs/) · scripts : [`scripts/`](scripts/) ·
extraits de synthèse : [`logs/`](logs/).

```
Site A — client-srv (Ubuntu)                 Site central — graylog-srv (Ubuntu)              Site B — winserv25 (Windows)
192.168.40.10 · 10.10.10.2/24                192.168.20.10 (captures : .4) · 10.10.10.1/24   192.168.30.10 · 10.10.10.3/24
Filebeat 9.3.2                               Graylog 6.1 (web :9000)                         Winlogbeat 9.3.2
  │ UDP/TCP 5044 via tunnel                    ├─ Beats Input « Beats-Input » 0.0.0.0:5044     │
  └──── WireGuard UDP 51820 ─────────────────▶ │    2 workers · TLS désactivé                   │
                                               ├─ Streams Site-A / Site-B / Sécurité            │
                                               ├─ Index Sets → OpenSearch 2.x (127.0.0.1)       │
                                               └─ MongoDB 6.0 (127.0.0.1:27017, config)         │
                          ◀──────────────────── WireGuard UDP 51820 ─────────────────────────────┘
```

- **Trois sites simulés** : le central (`192.168.20.0/24`), le Site A Linux
  (`192.168.40.0/24`) et le Site B Windows (`192.168.30.0/24`) disposent chacun
  d'une interface NAT et d'une interface Host-Only. Les adresses VPN sont
  attribuées en `10.10.10.1`, `.2` et `.3` sur `/24`.
- **Flux de collecte** : Filebeat lit `/var/log/syslog`, `/var/log/auth.log`,
  `/var/log/kern.log` et `/var/log/*.log` sur `client-srv` et ajoute les champs
  `site-A`, `ubuntu`, `filebeat` ; Winlogbeat lit les journaux d'événements
  Windows sur `winserv25` et ajoute `site-B`, `windows-server`, `winlogbeat`.
  Les deux agents utilisent `output.logstash: ["10.10.10.1:5044"]` à travers
  le tunnel WireGuard.
- **Rôle des composants** : Graylog porte l'Input Beats, l'interface web, les
  Streams, Index Sets, dashboards et alertes ; OpenSearch 2.x stocke et indexe
  les journaux sur `127.0.0.1` ; MongoDB 6.0 conserve la configuration Graylog
  (utilisateurs, streams, index sets), pas les journaux eux-mêmes ; Java 17
  exécute Graylog ; WireGuard chiffre le transport entre les sites distants et
  le site central.
- **Cloisonnement des preuves** : les captures montrent les VM, les services
  actifs, les configurations masquées, l'activation WireGuard avec handshakes,
  les tests Filebeat/Winlogbeat et une recherche Graylog à 9 résultats. Les
  Streams, dashboards et alertes sont uniquement décrits par le texte du
  mémoire ; le schéma ci-dessus les représente comme **déclarés** et non comme
  des écrans prouvés.

## Étapes clés

1. **Trois VM et réseaux Host-Only** — création des VM `graylog-srv`
   (4 vCPU, 8 Go, 80 Go), `client-srv` (2 vCPU, 4 Go, 40 Go) et `winserv25`
   (4 vCPU, 6 Go, 60 Go) sous VMware Workstation ; réseaux Host-Only
   `192.168.20.0/24`, `192.168.40.0/24`, `192.168.30.0/24` avec adresses
   `.10` sur chaque site, en plus du NAT pour Internet. Capture 01.
2. **Java 17 et MongoDB 6.0** — `sudo apt update && sudo apt upgrade -y`,
   `sudo apt install curl lsb-release ca-certificates gnupg2 pwgen`, puis
   `sudo apt install openjdk-17-jre-headless -y`. Dépôt MongoDB 6.0
   (`configs/mongodb-org-6.0.list`), clé `server-6.0.asc` ajoutée avec
   `apt-key` (déprécié, avertissement visible dans la source), installation de
   `mongodb-org`, puis `systemctl enable --now mongod`. Le mémoire télécharge
   aussi `libssl1.1` sans montrer d'installation : étape non reprise dans les
   scripts. Captures 02 ; script
   [`scripts/01-preparer-graylog-srv.sh`](scripts/01-preparer-graylog-srv.sh).
   `mongod` est actif depuis le **1er juin 2026 17:33:16 WAT** (PID 1903,
   329,6 Mo).
3. **OpenSearch 2.x** — clé `opensearch.pgp` déarmée dans
   `/usr/share/keyrings/opensearch-keyring`, dépôt
   `configs/opensearch-2.x.list`, installation avec le mot de passe admin
   initial passé par variable d'environnement (non publié). Configuration
   `configs/opensearch.yml` et heap 4 Go dans `configs/opensearch-jvm.options`.
   Le premier démarrage échoue sur un timeout systemd à **17:46:47 WAT** ;
   après `systemctl restart opensearch`, le service est actif depuis
   **17:48:15 WAT** (PID 4177, 4,4 Go, 63 tâches). Captures 03 à 05 ; scripts
   [`scripts/02-installer-opensearch.sh`](scripts/02-installer-opensearch.sh) et
   [`scripts/03-configurer-opensearch.sh`](scripts/03-configurer-opensearch.sh) ;
   extrait [`logs/01-extrait-installation-serveur.log`](logs/01-extrait-installation-serveur.log).
4. **Graylog 6.1 et secrets** — dépôt `graylog-6.1-repository_latest.deb`,
   `sudo dpkg -i`, `apt update`, `apt install graylog-server -y`. Génération de
   `PASSWORD_SECRET=$(pwgen -N 1 -s 96)` et du hash SHA-256 du mot de passe
   admin ; renseignement de `/etc/graylog/server/server.conf` : `password_secret`,
   `root_password_sha2`, `root_username = admin`, `http_bind_address =
   0.0.0.0:9000`, `http_publish_uri = http://192.168.20.10:9000/`. La capture
   06 publiée masque le secret et le hash par des placeholders ; le mot de passe
   réel affiché dans le PDF n'est pas reproduit. `systemctl daemon-reexec` puis
   `enable --now graylog-server` : service actif depuis **17:33:16 WAT**
   (PID 1897, 725,9 Mo). Captures 06 et 07 ; config
   [`configs/graylog-server.conf`](configs/graylog-server.conf) ; scripts
   [`scripts/04-installer-graylog.sh`](scripts/04-installer-graylog.sh) et
   [`scripts/05-configurer-graylog.sh`](scripts/05-configurer-graylog.sh).
5. **Interface web Graylog** — capture 08 sur
   `http://192.168.20.4:9000/welcome` : écran de connexion « Welcome to
   Graylog », utilisateur `admin` prérempli et mot de passe masqué en points.
   Aucun identifiant réel n'est publié. Capture 07 pour le service actif.
6. **WireGuard côté serveur** — installation de `wireguard`, génération de
   `server_private.key` / `server_public.key`, `wg0.conf` avec
   `Address = 10.10.10.1/24`, `ListenPort = 51820`, `PostUp`/`PostDown`
   d'ip_forward et deux peers (`10.10.10.2/32` Site A, `10.10.10.3/32`
   Site B). Activation `wg-quick up wg0`, `systemctl enable wg-quick@wg0`,
   `ufw allow 51820/udp`. Capture 09 (configuration, clés masquées) et
   capture 10 (`wg show` : clés publiques masquées, `private key: (hidden)`,
   handshakes actifs à 17:59). Config
   [`configs/wireguard-wg0-serveur.conf`](configs/wireguard-wg0-serveur.conf) ;
   script [`scripts/06-configurer-wireguard-serveur.sh`](scripts/06-configurer-wireguard-serveur.sh).
7. **WireGuard Site A et Site B** — Site A : génération de la paire locale,
   `Address = 10.10.10.2/24`, peer serveur avec `Endpoint = 192.168.20.X:51820`
   dans le texte et `192.168.20.4:51820` dans la capture 11, `AllowedIPs =
   10.10.10.0/24`, keepalive 25 ; handshake actif à 18:06. Site B : clés
   générées en PowerShell, tunnel saisi dans l'application Windows
   `Address = 10.10.10.3/24`, `Endpoint = 192.168.20.4:51820` sur la capture
   12, état « Activée » ; clés privée et publiques masquées. Configs
   [`configs/wireguard-wg0-site-a.conf`](configs/wireguard-wg0-site-a.conf),
   [`configs/wireguard-wg0-site-b.conf`](configs/wireguard-wg0-site-b.conf) ;
   scripts [`scripts/07-configurer-wireguard-site-a.sh`](scripts/07-configurer-wireguard-site-a.sh)
   et [`scripts/08-generer-cles-wireguard-site-b.ps1`](scripts/08-generer-cles-wireguard-site-b.ps1) ;
   extrait [`logs/02-extrait-vpn-wireguard.log`](logs/02-extrait-vpn-wireguard.log).
8. **Beats Input et pare-feu** — dans Graylog, System > Inputs > Beats >
   Launch new input : titre `Beats-Input`, bind `0.0.0.0`, port `5044`,
   2 workers, TLS désactivé ; statut attendu `Running`. Côté serveur,
   `sudo ufw allow 5044/tcp` et `sudo ufw reload`. Aucune capture de cet écran
   n'est publiée ; la réception réelle par Filebeat (capture 17) et le test de
   sortie Winlogbeat (capture 19) en sont les preuves fonctionnelles. Script
   [`scripts/11-ouvrir-firewall-beats-input.sh`](scripts/11-ouvrir-firewall-beats-input.sh).
9. **Filebeat 9.3.2 sur le Site A** — clé GPG Elastic, dépôt 8.x, installation
   `filebeat`, `filebeat version`. La capture 13 montre `filebeat.inputs` avec
   `type: filestream`, `paths` (`syslog`, `auth.log`, `kern.log`, `*.log`),
   `fields` (`site-A`, `ubuntu`, `filebeat`), `fields_under_root: true` et un
   parser `multiline` (`pattern: '^[[:space:]]'`, `negate: false`,
   `match: after`) ; le texte de la page 48 écrivait `type: log` et
   `multiline.*` : la forme capturée est retenue dans
   [`configs/filebeat.yml`](configs/filebeat.yml). Sortie
   `output.logstash` vers `10.10.10.1:5044`, journalisation dans
   `/var/log/filebeat`. Captures 14 à 16 : `filebeat test config -e`,
   `filebeat test output`, service `filebeat` actif depuis **18:03:26 WAT**
   (PID 1316, 269,1 Mo) ; version 9.3.2 et build visibles dans les journaux.
   Script [`scripts/09-installer-filebeat-site-a.sh`](scripts/09-installer-filebeat-site-a.sh).
10. **Winlogbeat 9.3.2 sur le Site B** — configuration
    `C:\winlogbeat\winlogbeat.yml` (capture 18) : Security avec les EventID
    4624, 4625, 4634, 4648, 4720, 4726, 4740 et `ignore_older: 72h`, System
    (critical/error/warning), Application (error/warning),
    Microsoft-Windows-PowerShell/Operational (4103, 4104) et
    Microsoft-Windows-Sysmon/Operational (information) ; `name: winserv25`,
    `tags: ["windows", "site-b"]`, champs `site-B`, `windows-server`,
    `winlogbeat`, sortie `10.10.10.1:5044`. Le texte cite « Windows PowerShell »
    et Applications sans les sous-journaux détaillés : la capture 18 est
    retenue et les compléments sont commentés dans
    [`configs/winlogbeat.yml`](configs/winlogbeat.yml). Test config et test
    output OK (capture 19, 18:35 UTC ; TLS WARN car TLS désactivé), installation
    du service Windows et règle de pare-feu sortante « Winlogbeat outbound ».
    Script [`scripts/10-installer-winlogbeat-site-b.ps1`](scripts/10-installer-winlogbeat-site-b.ps1).
11. **Recherche de validation dans Graylog** — capture 17 (1er juin 2026,
    horloge locale 18:31 WAT, interface en UTC 17:31:18) : requête
    `filebeat_site:site\-A`, fenêtre 5 minutes, tous les streams, **9 résultats**
    en 559 ms ; lignes `sysstat-collect`, `CRON` (anacron) et
    `update-notifier`. Le texte annonçait `site:site-A` ; l'écart de nom de
    champ est documenté. Script de test :
    [`scripts/12-tester-collecte-beats.sh`](scripts/12-tester-collecte-beats.sh) ;
    extrait [`logs/03-extrait-collecte-beats-recherches.log`](logs/03-extrait-collecte-beats-recherches.log).
12. **Streams, dashboards et alertes (déclarés)** — le mémoire décrit les
    Streams `Site-A`, `Site-B` et `Sécurité` (`EventID:4624` / `4625`), quatre
    dashboards (global, Site A, Site B, sécurité) et trois alertes
    (`EventID:4625`, `message:*error* OR message:*failed*`, variation anormale
    du volume) avec notification dans l'interface, enregistrement dans un
    stream dédié ou notification externe (e-mail/webhook). Aucune capture ni
    seuil chiffré ne sont fournis : ces éléments ne sont pas comptés comme
    prouvés visuellement.

## Résultat prouvé

Le mémoire contient 26 figures ; **19 captures réelles sont publiées** dans
`screenshots/` (figures 3 à 14 et 17 à 23), toutes ≥ 800 × 400 px (capture 01
comprise : 903 × 417 px). Les valeurs sensibles des captures
06, 09, 10, 11 et 12 ont été remplacées par des placeholders sur fond opaque et
vérifiées visuellement. Le PDF source n'est pas diffusé.

**Preuves de services actifs (captures terminal) :**

| Service | Capture | Constat |
|---|---|---|
| `mongod.service` | 02 (`screenshots/02-service-mongodb-actif.png`) | Actif depuis le 1er juin 2026 17:33:16 WAT ; PID 1903 ; 329,6 Mo (pic 353,4 Mo) ; `/usr/bin/mongod --config /etc/mongod.conf` |
| `opensearch.service` | 05 (`screenshots/05-redemarrage-opensearch-actif.png`) | Échec `start operation timed out` à 17:46:47 WAT, puis après `systemctl restart opensearch` actif depuis 17:48:15 WAT ; PID 4177 (Java) ; 4,4 Go ; 63 tâches |
| `graylog-server.service` | 07 (`screenshots/07-service-graylog-actif.png`) | Actif depuis le 1er juin 2026 17:33:16 WAT ; PID 1897 ; 725,9 Mo (pic 743,3 Mo) ; 129 tâches |
| `filebeat.service` (Site A) | 16 (`screenshots/16-service-filebeat-actif.png`) | Actif depuis le 1er juin 2026 18:03:26 WAT ; PID 1316 ; 269,1 Mo ; version 9.3.2 dans les journaux (capture 14) |
| `winlogbeat` (Site B) | 19 (`screenshots/19-test-winlogbeat-connexion.png`) | `test config -e` : Config OK ; `test output` : logstash 10.10.10.1:5044, dial up OK, TLS WARN, talk to server OK (1er juin 2026 18:35 UTC) |

**Preuves WireGuard :**

| Capture | Constat visible |
|---|---|
| 09 | `wg0.conf` serveur : `Address = 10.10.10.1/24`, `ListenPort = 51820`, `PostUp`/`PostDown` ip_forward, peers Site A `10.10.10.2/32` et Site B `10.10.10.3/32` ; clé privée et clés publiques remplacées par des placeholders |
| 10 | `wg show` serveur (17:59) : interface `wg0`, clé publique masquée, `private key: (hidden)`, listening port 51820 ; peer A `10.10.10.2/32` handshake il y a 21 s, 554,22 KiB reçus / 14,48 KiB envoyés ; peer B `10.10.10.3/32` handshake il y a 1 min 58 s, 260,82 KiB reçus / 17,11 KiB envoyés |
| 11 | `wg show` Site A (18:06) : `Address 10.10.10.2/24`, listening port 41309, peer serveur endpoint `192.168.20.4:51820`, handshake il y a 1 min 20 s, keepalive 25 s ; clés masquées |
| 12 | Application WireGuard Windows (Site B) : tunnel « graylog » activé, `Address = 10.10.10.3/24`, `Endpoint = 192.168.20.4:51820`, `AllowedIPs = 10.10.10.0/24`, `PersistentKeepalive = 25` ; clé privée et clés publiques masquées |

**Preuves de collecte et de recherche :**

| Élément | Constat visible | Capture |
|---|---|---|
| Filebeat configuration | `filebeat.yml` : filestream, 4 chemins de logs, champs `site-A`/`ubuntu`/`filebeat`, parser multiline | 13 |
| Filebeat test config | `filebeat test config -e` : journal JSON Filebeat 9.3.2, fichier `/etc/filebeat/filebeat.yml`, `Config OK` | 14 et 15 |
| Filebeat service | actif depuis 18:03:26 WAT, PID 1316, 269,1 Mo | 16 |
| Recherche Graylog | `filebeat_site:site\-A`, fenêtre 5 minutes, 9 résultats en 559 ms à 17:31:18 UTC ; événements sysstat, CRON/anacron, update-notifier | 17 |
| Winlogbeat configuration | `winlogbeat.yml` : Security/System/Application/PowerShell/Sysmon, `name: winserv25`, tags, `fields site: site-b`, `ignore_older: 72h` | 18 |
| Winlogbeat test | `test config -e` Config OK ; `test output` vers 10.10.10.1:5044 OK avec TLS WARN | 19 |

**Captures publiées (19) :**

| Capture | Ce qu'elle montre |
|---|---|
| ![VMware machines virtuelles](screenshots/01-vmware-machines-virtuelles.png) | Figure 3 — VMware Workstation : onglets Graylog-srv, Filebeat, Winlogbeat et arborescence PROJET / SITE CENTRAL / SITE A / SITE B (903 × 417 px) |
| ![Service mongod actif](screenshots/02-service-mongodb-actif.png) | Figure 4 — `systemctl status mongod.service` actif depuis le 1er juin 2026 17:33:16 WAT, PID 1903, 329,6 Mo |
| ![Configuration opensearch.yml](screenshots/03-configuration-opensearch-yml.png) | Figure 5 — nano `/etc/opensearch/opensearch.yml` : `cluster.name: graylog`, `node.name: ${HOSTNAME}` |
| ![Configuration jvm.options](screenshots/04-configuration-jvm-heap-4go.png) | Figure 6 — nano `/etc/opensearch/jvm.options` : `-Xms4g` et `-Xmx4g` (heap 4 Go) |
| ![Redémarrage OpenSearch actif](screenshots/05-redemarrage-opensearch-actif.png) | Figure 7 — échec timeout de `opensearch.service` à 17:46:47 WAT, puis `systemctl restart opensearch` et service actif à 17:48:15 WAT, PID 4177, 4,4 Go |
| ![Configuration Graylog server.conf](screenshots/06-configuration-graylog-server-conf.png) | Figure 8 — nano `/etc/graylog/server/server.conf` : `password_secret` et `root_password_sha2` remplacés par des placeholders, `root_username = admin`, `root_email` vide |
| ![Service Graylog actif](screenshots/07-service-graylog-actif.png) | Figure 9 — `systemctl status graylog-server` actif depuis le 1er juin 2026 17:33:16 WAT, PID 1897, 725,9 Mo |
| ![Connexion interface Graylog](screenshots/08-connexion-interface-graylog.png) | Figure 10 — page de connexion Graylog sur `http://192.168.20.4:9000/welcome`, utilisateur `admin`, mot de passe en points |
| ![Configuration WireGuard serveur](screenshots/09-configuration-wireguard-serveur.png) | Figure 11 — nano `/etc/wireguard/wg0.conf` : adresses, port 51820, ip_forward, deux peers ; clé privée et deux clés publiques masquées |
| ![État tunnel WireGuard serveur](screenshots/10-etat-tunnel-wireguard-serveur.png) | Figure 12 — `sudo wg show` : interface wg0, port 51820, handshakes de Site A et Site B, endpoints 192.168.20.1:64908 et :64980 ; clés publiques masquées |
| ![État tunnel WireGuard Site A](screenshots/11-etat-tunnel-wireguard-site-a.png) | Figure 13 — `sudo wg show` sur client-srv : handshake vers 192.168.20.4:51820, keepalive 25 s ; clés masquées |
| ![Configuration WireGuard Site B](screenshots/12-configuration-wireguard-site-b.png) | Figure 14 — application WireGuard Windows : tunnel « graylog » activé, `10.10.10.3/24`, endpoint 192.168.20.4:51820 ; clé privée et clés publiques masquées |
| ![Configuration filebeat.yml](screenshots/13-configuration-filebeat-yml.png) | Figure 17 — nano `/etc/filebeat/filebeat.yml` : filestream, chemins de logs, champs site-A/ubuntu/filebeat, parser multiline |
| ![Test configuration Filebeat](screenshots/14-test-configuration-filebeat.png) | Figure 18 — `filebeat test config -e` : journal JSON Filebeat 9.3.2, configuration `/etc/filebeat/filebeat.yml` |
| ![Résultat test configuration Filebeat](screenshots/15-test-configuration-filebeat-resultat.png) | Figure 19 — fin du test de configuration : « Config OK » et avertissement pipeline Logstash non configuré |
| ![Service Filebeat actif](screenshots/16-service-filebeat-actif.png) | Figure 20 — `systemctl status filebeat.service` actif depuis 18:03:26 WAT, PID 1316, 269,1 Mo |
| ![Recherche logs Graylog Site A](screenshots/17-recherche-logs-graylog-site-a.png) | Figure 21 — Graylog Search `filebeat_site:site\-A` : 9 résultats en 559 ms à 17:31:18 UTC ; événements sysstat, CRON, update-notifier |
| ![Configuration winlogbeat.yml](screenshots/18-configuration-winlogbeat-yml.png) | Figure 22 — Bloc-notes `C:\winlogbeat\winlogbeat.yml` : journaux Security/System/Application/PowerShell/Sysmon, `name: winserv25`, tags, `fields site: site-b` |
| ![Test Winlogbeat connexion](screenshots/19-test-winlogbeat-connexion.png) | Figure 23 — PowerShell `winlogbeat test config -e` (Config OK) et `test output` vers 10.10.10.1:5044 (TLS WARN, talk to server OK) |

**Éléments écartés de la publication :**

- Figure 1 (organigramme nominatif), figures 24 à 26 (intervenants,
  planification, diagramme de Gantt nominatifs et hors périmètre technique) :
  non publiées.
- Figure 2 (schéma d'architecture générique) : remplacée par le schéma
  vectoriel original [`schemas/architecture.svg`](schemas/architecture.svg).
- Figure 15 (options du Beats Input) : aucune image exploitable ou publiée ;
  les paramètres sont repris du tableau du mémoire dans le README, les configs
  et les scripts.
- Figure 16 (installation/version Filebeat, 1282 × 327 px) : exclue car hauteur
  < 400 px ; la version 9.3.2 est prouvée par les captures 14 et 15.
- Les valeurs réelles de `password_secret`, `root_password_sha2`, du mot de
  passe admin, des clés WireGuard privées/publiques et du mot de passe initial
  OpenSearch ne figurent dans aucun fichier publié.

Extraits de synthèse (rédigés, sans secret ni nom de tiers) :

- [`logs/01-extrait-installation-serveur.log`](logs/01-extrait-installation-serveur.log) — VM, réseaux, Java 17, MongoDB 6.0, OpenSearch 2.x, Graylog 6.1.
- [`logs/02-extrait-vpn-wireguard.log`](logs/02-extrait-vpn-wireguard.log) — plan d'adressage, configuration serveur, Site A et Site B, handshakes, écarts d'adresse.
- [`logs/03-extrait-collecte-beats-recherches.log`](logs/03-extrait-collecte-beats-recherches.log) — Beats Input, Filebeat, Winlogbeat, recherche Graylog et limites Streams/Dashboards/Alertes.

## Problèmes rencontrés

| Problème / constat | Détail dans la source | Traitement dans la fiche |
|---|---|---|
| Secrets exposés dans le PDF | Figure 8 : `password_secret` et `root_password_sha2` réels ; page 38 : mot de passe admin en clair ; p. 32 : mot de passe initial OpenSearch ; figures 11 à 14 : clés WireGuard | PDF non publié ; capture 06 masquée par placeholders ; captures 09 à 12 masquées ; configs avec placeholders ; scripts avec variables d'environnement |
| Noms de tiers | Organigramme nominatif (figure 1), intervenants/planification/Gantt (figures 24 à 26) | Exclus de la publication ; aucun nom repris dans les textes ou le schéma |
| Adresse du serveur contradictoire | Le texte indique `192.168.20.10` (et `192.168.20.X` pour l'endpoint) ; les captures 08, 11 et 12 montrent `192.168.20.4` (web et endpoint) | Écart documenté ; configurations avec variables/commentaires ; aucune valeur inventée |
| Échec du premier démarrage OpenSearch | Capture 05 : `start operation timed out`, `Failed with result 'timeout'` à 17:46:47 WAT | Signalé ; le script 03 rappelle le `systemctl restart opensearch` qui rend le service actif à 17:48:15 WAT |
| Type d'input Filebeat divergent | Texte p. 48 : `type: log` et `multiline.*` ; capture 13 : `type: filestream` et `parsers: - multiline` | Forme capturée retenue dans `configs/filebeat.yml` avec `id` explicite ; écart commenté |
| Détail Winlogbeat divergent | Texte p. 53 : Security/System/Application/Windows PowerShell ; capture 18 : Security, System, Application, PowerShell/Operational, Sysmon/Operational, niveaux, `ignore_older`, `name`, `tags` | Capture 18 retenue ; sortie non visible sur la capture, reprise du texte et commentée dans `configs/winlogbeat.yml` |
| Champ de recherche divergent | Texte p. 52 : `site:site-A` ; capture 17 : `filebeat_site:site\-A` | Écart signalé ; la requête réellement capturée est citée sans la corriger |
| OS du Site A divergent | Texte : Ubuntu 22.04 ; journal Filebeat capture 14 : Ubuntu 24.04.4 LTS (Noble) | Écart documenté ; les scripts restent génériques pour Ubuntu |
| TLS désactivé côté Beats | Capture 19 : `TLS WARN secure connection disabled` ; le texte justifie TLS désactivé car WireGuard chiffre le transport | Signalé ; acceptable en labo uniquement, activer TLS Beats en production |
| Aucune capture du Beats Input | Figure 15 non publiée/absente des images extraites ; paramètres donnés par tableau | Décrit comme déclaré ; preuve fonctionnelle par réception Filebeat et test Winlogbeat |
| Streams, dashboards et alertes non capturés | Pages 56 à 61 : texte détaillé, aucune figure ni seuil chiffré | Déclarés hors preuve visuelle ; aucune capture inventée |
| Réception Site B non capturée | Aucune recherche Graylog `site:site-B` ou `EventID:4624/4625` dans les captures | Limite explicite ; seule la chaîne de test Windows est prouvée |
| Capture Filebeat version trop courte | Figure 16 : 1282 × 327 px (< 400 px de hauteur) | Exclue ; version 9.3.2 prouvée par les journaux des captures 14 et 15 |
| Sécurité insuffisante pour la production | HTTP clair, OpenSearch sans authentification (`plugins.security.disabled: true`), Beats TLS off, MongoDB local sans auth décrite, clés privées sur disque | Labo isolé uniquement ; évolutions listées en conclusion |
| `apt-key` déprécié et `libssl1.1` | Avertissement `apt-key is deprecated` visible ; paquet `libssl1.1` téléchargé sans commande d'installation | Script 01 reprend `apt-key` (fidèle à la source) et commente l'absence d'installation de `libssl1.1` |
| Aucune durée globale | Le mémoire ne donne pas de durée de projet ; seules les captures du 1er juin 2026 sont horodatées | Aucune durée inventée ; fenêtre des preuves indiquée ci-dessous |

## Durée et publication

- **Source** : mémoire ESGAE 2025-2026, **81 pages**, 4 270 870 octets,
  SHA-256 `5b98bab55d8b69711c58599e09a9779cd5b4056816144c1ba607259cac73d81c`.
  Le PDF n'est **pas copié dans le dépôt** : il contient des noms d'auteurs, de
  jury et de tiers ainsi que des secrets de laboratoire.
- **Chronologie des preuves** (toutes datées du **1er juin 2026**) :
  `mongod` et `graylog-server` actifs à 17:33:16 WAT ; échec OpenSearch à
  17:46:47 WAT puis service actif à 17:48:15 WAT ; interface web visitée à
  17:55 ; configuration WireGuard serveur à 17:57 ; handshakes `wg show`
  serveur à 17:59 ; Site A à 18:06 ; test Filebeat et service actif à
  18:03:26–18:15 ; configuration Winlogbeat à 18:33 ; test Winlogbeat à
  18:35 UTC ; recherche Graylog à 17:31:18 UTC (18:31 WAT), soit 9 résultats.
  **Aucune durée globale de projet n'est indiquée dans la source** : la fenêtre
  observée entre le premier service actif (17:33 WAT) et la dernière preuve
  (18:35 UTC / 18:35 WAT) est d'environ une heure le même jour, ce qui décrit
  seulement l'exécution des captures, pas une durée de réalisation attestée.
- **Publication** : fiche créée le **24 décembre 2026** dans `sysadmin-lab`,
  catégorie *Projets personnels & académiques* (`21-projets-personnels`),
  projet `21-16`. 19 captures, 10 configurations, 12 scripts et 3 extraits de
  synthèse sont publiés ; le PDF source ne l'est pas.
- **Auteur de la fiche** : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- **Suite possible** : activer TLS Beats et l'authentification OpenSearch,
  remplacer HTTP par HTTPS, automatiser la génération et la rotation des clés
  WireGuard, ajouter des captures des Streams/dashboards/alertes et de la
  réception Site B, documenter des seuils d'alerte et des tests négatifs,
  joindre un journal d'exécution horodaté et une durée de projet.

Traçabilité détaillée : [`rapport/audit.md`](rapport/audit.md).
