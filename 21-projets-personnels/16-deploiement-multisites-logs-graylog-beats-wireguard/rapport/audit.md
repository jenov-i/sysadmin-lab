# Rapport d’audit — Déploiement multi-sites de logs centralisés avec Graylog, Beats et WireGuard

Projet `21-16` · *Projets personnels & académiques* · 24 décembre 2026

## Fiche 1 — Contexte et besoin

Le mémoire source (ESGAE 2025-2026, 81 pages) décrit la mise en place d’une
**solution de centralisation de journaux multi-sites** reposant sur Graylog 6.1,
OpenSearch 2.x, MongoDB 6.0, WireGuard, Filebeat et Winlogbeat. Trois machines
virtuelles VMware simulent trois sites : un site central `graylog-srv` (Ubuntu
22.04), un Site A Linux `client-srv` (Ubuntu 22.04) et un Site B Windows
`winserv25` (Windows Server 2025). Chaque site possède son propre réseau
Host-Only (`192.168.20.0/24`, `192.168.40.0/24`, `192.168.30.0/24`) et une
interface NAT pour l’accès Internet.

Le serveur central héberge la pile Graylog/OpenSearch/MongoDB et un tunnel
WireGuard en étoile (`10.10.10.0/24`, UDP 51820). Les agents Beats des sites
distants envoient leurs journaux vers le Beats Input de Graylog sur le port
5044 à travers ce tunnel. Le mémoire décrit ensuite les Streams, dashboards,
alertes et quelques scénarios de tests.

Le besoin documentaire est de conserver la chaîne de preuves réelle (captures,
configurations, scripts, résultats horodatés) **sans publier le mémoire**, qui
contient les noms des auteurs, du jury et de tiers (organigramme, intervenants,
planification) ainsi que des secrets de laboratoire. Le PDF n’est pas copié
dans le dépôt ; aucun nom ni secret réel n’est reproduit dans les fichiers
publiés.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Cadre | Mémoire ESGAE 2025-2026, 81 pages, 4 270 870 octets, SHA-256 `5b98bab55d8b69711c58599e09a9779cd5b4056816144c1ba607259cac73d81c` ; PDF non publié |
| Hyperviseur | VMware Workstation ; interface NAT commune + trois réseaux Host-Only |
| Réseaux Host-Only | Site central `192.168.20.0/24` ; Site A `192.168.40.0/24` ; Site B `192.168.30.0/24` |
| VM `graylog-srv` | Ubuntu 22.04, 4 vCPU, 8 Go de RAM, 80 Go, adresse `192.168.20.10` (texte) ; captures 08/11/12 : `192.168.20.4` |
| VM `client-srv` (Site A) | Ubuntu 22.04, 2 vCPU, 4 Go de RAM, 40 Go, `192.168.40.10` ; journal Filebeat : Ubuntu 24.04.4 LTS |
| VM `winserv25` (Site B) | Windows Server 2025 Standard Evaluation (10.0.26100), 4 vCPU, 6 Go de RAM, 60 Go, `192.168.30.10` |
| Pile centrale | OpenJDK 17, MongoDB 6.0 (`mongod`, 127.0.0.1:27017), OpenSearch 2.x (127.0.0.1, nœud unique, heap 4 Go, sécurité désactivée), Graylog 6.1 (web :9000), WireGuard (UDP 51820) |
| VPN | `10.10.10.0/24` : serveur `.1`, Site A `.2`, Site B `.3` ; clés réelles non publiées |
| Collecte | Beats Input `Beats-Input` `0.0.0.0:5044`, 2 workers, TLS désactivé, UFW 5044/tcp ; Filebeat 9.3.2 (Site A), Winlogbeat 9.3.2 (Site B) |
| Exploitation | Streams `Site-A`, `Site-B`, `Sécurité` ; 4 dashboards ; 3 alertes : décrits dans le texte, sans capture |
| Livrables publiés | `README.md`, ce rapport (10 fiches), 19 captures, 10 configurations, 12 scripts, 3 extraits de synthèse, schéma SVG + PNG 1440 × 1000 |
| Hors périmètre prouvé | Écran du Beats Input, Streams/dashboards/alertes, réception d’événements Site B dans Graylog, tests négatifs WireGuard, durée globale |

## Fiche 3 — Prérequis

1. VMware Workstation avec au moins trois réseaux virtuels Host-Only
   (`192.168.20.0/24`, `192.168.40.0/24`, `192.168.30.0/24`) et un accès NAT
   pour l’installation des paquets.
2. Trois VM : `graylog-srv` (4 vCPU, 8 Go, 80 Go), `client-srv` (2 vCPU,
   4 Go, 40 Go), `winserv25` (4 vCPU, 6 Go, 60 Go). Les adresses Host-Only
   `.10` sont configurées sur chaque site.
3. Accès Internet temporaire pour `apt`, les dépôts MongoDB 6.0, OpenSearch
   2.x, Graylog 6.1, Elastic 8.x et le téléchargement du client WireGuard
   Windows.
4. Ports et flux : `9000/TCP` pour l’interface web Graylog ; `5044/TCP` pour le
   Beats Input ; `51820/UDP` pour WireGuard ; `127.0.0.1:27017` pour MongoDB et
   le port local d’OpenSearch ; `5044/TCP` en sortie depuis les sites distants
   via le tunnel.
5. Secrets : générer un `password_secret` de 96 caractères (`pwgen -N 1 -s 96`)
   et le hash SHA-256 du mot de passe admin ; générer des paires de clés
   WireGuard par machine ; choisir un mot de passe initial OpenSearch. **Aucune
   valeur réelle n’est publiée** : placeholders dans les configs, variables
   d’environnement dans les scripts, masquage sur les captures.
6. Sécurité : montage de laboratoire isolé. Graylog est en HTTP clair,
   OpenSearch a `plugins.security.disabled: true`, Beats utilise TLS désactivé
   et MongoDB est supposé local sans authentification décrite.

## Fiche 4 — Architecture et flux

- **Trois sites** : Site A Linux (`client-srv`, `192.168.40.10`), Site central
  (`graylog-srv`, `192.168.20.10` selon le texte / `.4` sur les captures 08,
  11 et 12), Site B Windows (`winserv25`, `192.168.30.10`).
- **Réseau VPN** : WireGuard `10.10.10.0/24`, serveur `10.10.10.1/24` en écoute
  UDP 51820, peers Site A `10.10.10.2/24` et Site B `10.10.10.3/24`,
  `AllowedIPs = 10.10.10.0/24` côté clients et `/32` côté serveur,
  `PersistentKeepalive = 25`. Le serveur active `ip_forward` via `PostUp` et
  `PostDown` et ouvre `51820/udp` dans UFW.
- **Flux de collecte** : Filebeat 9.3.2 lit `/var/log/syslog`, `auth.log`,
  `kern.log`, `*.log` sur `client-srv` et Winlogbeat 9.3.2 lit les journaux
  d’événements Windows sur `winserv25`. Les deux envoient en `output.logstash`
  vers `["10.10.10.1:5044"]` à travers le tunnel WireGuard. Graylog reçoit dans
  le Beats Input `Beats-Input` (`0.0.0.0:5044`, 2 workers, TLS désactivé).
- **Traitement dans Graylog** : les Streams `Site-A`, `Site-B` et `Sécurité`
  sont décrits comme filtres de routage ; les Index Sets alimentent OpenSearch
  2.x sur `127.0.0.1` ; MongoDB 6.0 stocke la configuration Graylog
  (utilisateurs, streams, index sets, réglages) et non les journaux.
- **Interface web** : `http://192.168.20.10:9000` dans le texte,
  `http://192.168.20.4:9000` sur la capture 08, en HTTP non sécurisé.
- **Traçabilité** : schéma original dans
  [`../schemas/architecture.svg`](../schemas/architecture.svg) et
  [`../schemas/architecture.png`](../schemas/architecture.png) ; captures
  terminal et web dans `screenshots/` ; extraits de synthèse dans `logs/`.

```
Site A — client-srv 192.168.40.10                Site central — graylog-srv 192.168.20.10/file .4
Filebeat 9.3.2 · tunnel 10.10.10.2/24            Graylog 6.1 web :9000 · Beats Input :5044
  │ output.logstash 10.10.10.1:5044               │ Streams → Index Sets → OpenSearch 2.x (127.0.0.1)
  └────────── WireGuard UDP 51820 ───────────────▶│ MongoDB 6.0 (127.0.0.1:27017) : configuration
                                                  │ WireGuard serveur 10.10.10.1/24
Site B — winserv25 192.168.30.10                  │
Winlogbeat 9.3.2 · tunnel 10.10.10.3/24           │
  └────────── WireGuard UDP 51820 ───────────────▶┘
```

## Fiche 5 — VM, réseaux et pile centrale

- **VMware et réseaux (p. 24–29, figure 3 = capture 01)** : capture 01 montre
  l’arborescence PROJET avec SITE CENTRAL / Graylog-srv, SITE A / Filebeat et
  SITE B / Winlogbeat (903 × 417 px). Le texte précise trois VM avec NAT et
  Host-Only, les tailles 8/4/6 Go de RAM, 4/2/4 vCPU, 80/40/60 Go de disque et
  les adresses `192.168.20.10`, `192.168.40.10`, `192.168.30.10`.
- **Prérequis et Java 17 (p. 29–30)** : `sudo apt update && sudo apt upgrade -y` ;
  `sudo apt install curl lsb-release ca-certificates gnupg2 pwgen` ;
  `sudo apt install openjdk-17-jre-headless -y`. Script
  [`../scripts/01-preparer-graylog-srv.sh`](../scripts/01-preparer-graylog-srv.sh).
- **MongoDB 6.0 (p. 30–31, figure 4 = capture 02)** : clé `server-6.0.asc` via
  `apt-key add` (déprécié, avertissement visible), dépôt
  [`../configs/mongodb-org-6.0.list`](../configs/mongodb-org-6.0.list),
  installation `mongodb-org`, `systemctl enable --now mongod`. Un paquet
  `libssl1.1` est téléchargé sans commande d’installation montrée : étape non
  reprise. Capture 02 : service actif depuis le 1er juin 2026 17:33:16 WAT,
  PID 1903, 329,6 Mo, `/usr/bin/mongod --config /etc/mongod.conf`.
- **OpenSearch 2.x (p. 31–35, figures 5 à 7 = captures 03 à 05)** : clé
  `opensearch.pgp` déarmée dans `/usr/share/keyrings/opensearch-keyring`,
  dépôt [`../configs/opensearch-2.x.list`](../configs/opensearch-2.x.list),
  installation avec `OPENSEARCH_INITIAL_ADMIN_PASSWORD` fourni par
  l’environnement. Configuration
  [`../configs/opensearch.yml`](../configs/opensearch.yml) :
  `cluster.name: graylog`, `node.name: ${HOSTNAME}`,
  `network.host: 127.0.0.1`, `discovery.type: single-node`,
  `action.auto_create_index: false`, `plugins.security.disabled: true`.
  [`../configs/opensearch-jvm.options`](../configs/opensearch-jvm.options) :
  `-Xms4g` / `-Xmx4g`. La capture 05 montre l’échec initial
  `start operation timed out` à 17:46:47 WAT, puis `systemctl restart opensearch`
  et un service actif depuis 17:48:15 WAT, PID 4177, 4,4 Go, 63 tâches.
  Scripts [`../scripts/02-installer-opensearch.sh`](../scripts/02-installer-opensearch.sh)
  et [`../scripts/03-configurer-opensearch.sh`](../scripts/03-configurer-opensearch.sh) ;
  extrait [`../logs/01-extrait-installation-serveur.log`](../logs/01-extrait-installation-serveur.log).
- **Graylog 6.1 (p. 35–39, figures 8 à 10 = captures 06 à 08)** : dépôt
  `graylog-6.1-repository_latest.deb`, `dpkg -i`, `apt install graylog-server`.
  Le PDF expose en clair le secret `password_secret`, le mot de passe admin et
  son hash SHA-256 : ces valeurs sont absentes du dépôt. La capture 06 publiée
  les remplace par `<SECRET_GENERE_PAR_PWGEN_96_CARACTERES>` et
  `<HASH_SHA256_DU_MOT_DE_PASSE_ADMIN>`. Configuration publiée :
  [`../configs/graylog-server.conf`](../configs/graylog-server.conf)
  (`root_username = admin`, `http_bind_address = 0.0.0.0:9000`,
  `http_publish_uri = http://192.168.20.10:9000/`, `root_email` vide). Capture
  07 : `graylog-server.service` actif depuis 17:33:16 WAT, PID 1897, 725,9 Mo.
  Capture 08 : page de connexion sur `http://192.168.20.4:9000/welcome`, champ
  `admin`, mot de passe en points. Scripts
  [`../scripts/04-installer-graylog.sh`](../scripts/04-installer-graylog.sh) et
  [`../scripts/05-configurer-graylog.sh`](../scripts/05-configurer-graylog.sh).

## Fiche 6 — WireGuard multi-sites et gestion des secrets

- **Serveur central (p. 39–42, figures 11 et 12 = captures 09 et 10)** :
  installation `wireguard`, génération de `server_private.key` et
  `server_public.key`, `wg0.conf` avec `Address = 10.10.10.1/24`,
  `ListenPort = 51820`, `PostUp`/`PostDown` pour `ip_forward`, peer Site A
  `10.10.10.2/32`, peer Site B `10.10.10.3/32`. Capture 09 : clé privée et
  deux clés publiques remplacées par des placeholders. Capture 10 : `wg show`
  affiche `private key: (hidden)`, listening port 51820, peers avec handshakes
  actifs (21 s et 1 min 58 s), transferts 554,22 KiB / 14,48 KiB et
  260,82 KiB / 17,11 KiB ; clés publiques masquées. Script
  [`../scripts/06-configurer-wireguard-serveur.sh`](../scripts/06-configurer-wireguard-serveur.sh) ;
  config [`../configs/wireguard-wg0-serveur.conf`](../configs/wireguard-wg0-serveur.conf).
- **Site A (p. 42–43, figure 13 = capture 11)** : génération de la paire
  `siteA_*`, configuration `Address = 10.10.10.2/24`, peer serveur, endpoint
  `192.168.20.X:51820` dans le texte et `192.168.20.4:51820` sur la capture,
  `AllowedIPs = 10.10.10.0/24`, keepalive 25. Capture 11 : handshake 1 min 20 s,
  clés masquées. Config
  [`../configs/wireguard-wg0-site-a.conf`](../configs/wireguard-wg0-site-a.conf) ;
  script [`../scripts/07-configurer-wireguard-site-a.sh`](../scripts/07-configurer-wireguard-site-a.sh).
- **Site B (p. 43–46, figure 14 = capture 12)** : client WireGuard Windows,
  génération PowerShell de `siteB_private.key` / `siteB_public.key`, tunnel
  « graylog » saisi dans l’interface graphique : `Address = 10.10.10.3/24`,
  endpoint `192.168.20.4:51820` visible, `AllowedIPs = 10.10.10.0/24`,
  keepalive 25, état « Activée ». Capture 12 : clé privée et clés publiques
  masquées. Config
  [`../configs/wireguard-wg0-site-b.conf`](../configs/wireguard-wg0-site-b.conf) ;
  script [`../scripts/08-generer-cles-wireguard-site-b.ps1`](../scripts/08-generer-cles-wireguard-site-b.ps1).
- **Preuves et limites** : handshakes et transferts prouvent un tunnel établi
  des deux côtés. Les pings `10.10.10.1` / `10.10.10.2` annoncés par le texte
  ne sont pas capturés ; aucun test négatif n’est fourni. L’adresse du serveur
  diverge entre texte (`192.168.20.10` / `192.168.20.X`) et captures
  (`192.168.20.4`) ; elle est laissée en variable dans les scripts.
  Extrait [`../logs/02-extrait-vpn-wireguard.log`](../logs/02-extrait-vpn-wireguard.log).

## Fiche 7 — Beats Input et Filebeat sur le Site A

- **Beats Input (p. 46–47, figure 15 non publiée)** : tableau des paramètres
  `Title = Beats-Input`, `Bind address = 0.0.0.0`, `Port = 5044`,
  `No. of worker threads = 2`, `TLS = Désactivé (VPN assure le chiffrement)`,
  statut `Running`. Pare-feu : `sudo ufw allow 5044/tcp`, `sudo ufw reload`,
  `sudo ufw status`. Aucune image de cet écran n’est disponible ; la réception
  Filebeat et le test Winlogbeat en sont les preuves fonctionnelles. Script
  [`../scripts/11-ouvrir-firewall-beats-input.sh`](../scripts/11-ouvrir-firewall-beats-input.sh).
- **Installation de Filebeat (p. 47–48, figure 16 exclue)** : clé GPG Elastic,
  dépôt 8.x, `apt install filebeat -y`, `filebeat version`. La capture 16
  (1282 × 327 px) est exclue pour hauteur insuffisante ; la version **9.3.2**
  et le build `45ad74566f...` sont visibles dans le journal de la capture 14.
- **Configuration Filebeat (p. 48–49, figure 17 = capture 13)** : la capture
  montre `type: filestream`, `enabled: true`, `paths` (`/var/log/syslog`,
  `auth.log`, `kern.log`, `*.log`), `fields` (`site-A`, `ubuntu`, `filebeat`),
  `fields_under_root: true`, `parsers: - multiline` (`pattern:
  '^[[:space:]]'`, `negate: false`, `match: after`). Le texte écrit
  `type: log` et `multiline.*` : écart documenté, la forme capturée est retenue
  dans [`../configs/filebeat.yml`](../configs/filebeat.yml) avec un `id`
  explicite. Sortie `output.logstash.hosts: ["10.10.10.1:5044"]` ; journal
  `/var/log/filebeat`, `keepfiles: 7`, `permissions: 0644`. Le module
  `system` optionnel du texte (p. 49–50) n’a pas de capture et n’est pas
  repris.
- **Tests et service (p. 50–51, figures 18 à 20 = captures 14 à 16)** :
  captures 14 et 15 : `sudo filebeat test config -e` puis `filebeat test
  output`, journal JSON montrant Filebeat 9.3.2, hôte `client-srv`, Ubuntu
  24.04.4 LTS (écart avec le texte 22.04), adresses `192.168.30.10` et
  `10.10.10.2`, et « Config OK ». La sortie comporte un avertissement sur les
  pipelines d’ingestion non configurés pour Logstash, sans échec. Capture 16 :
  service actif depuis le 1er juin 2026 18:03:26 WAT, PID 1316, 269,1 Mo.
  Script [`../scripts/09-installer-filebeat-site-a.sh`](../scripts/09-installer-filebeat-site-a.sh).

## Fiche 8 — Winlogbeat, recherche Graylog et résultats

- **Winlogbeat (p. 52–56, figures 22 et 23 = captures 18 et 19)** : le texte
  liste Security, System, Application et Windows PowerShell, puis les commandes
  PowerShell `test config -e`, `test output`, `install-service-winlogbeat.ps1`,
  `Start-Service`, `Set-Service -StartupType Automatic`, lecture de
  `C:\ProgramData\winlogbeat\logs\winlogbeat`, recherche d’`ERROR` et création
  de la règle pare-feu sortante « Winlogbeat outbound » pour
  `C:\winlogbeat\winlogbeat.exe`. La capture 18 détaille `winlogbeat.event_logs`
  (Security avec `event_id: "4624,4625,4634,4648,4720,4726,4740"`,
  `ignore_older: 72h` ; System `level: critical, error, warning` ; Application
  `level: error, warning` ; Microsoft-Windows-PowerShell/Operational
  `event_id: "4103,4104"` ; Microsoft-Windows-Sysmon/Operational
  `level: information`), `name: winserv25`, `tags: ["windows", "site-b"]`,
  `fields: site: site-b`. La sortie n’est pas visible dans la capture 18 mais
  provient du texte (`hosts: ["10.10.10.1:5044"]`) et du test de la capture 19.
  Configuration publiée : [`../configs/winlogbeat.yml`](../configs/winlogbeat.yml) ;
  script [`../scripts/10-installer-winlogbeat-site-b.ps1`](../scripts/10-installer-winlogbeat-site-b.ps1).
- **Preuve de test (capture 19, 1er juin 2026 18:35 UTC)** : `Config OK` après
  `.\winlogbeat.exe test config -e`, puis `test output` : logstash
  `10.10.10.1:5044`, parse host OK, DNS lookup OK (10.10.10.1), dial up OK,
  **TLS WARN secure connection disabled**, talk to server OK. Le journal
  système indique Winlogbeat 9.3.2, Windows Server 2025 Standard Evaluation
  (10.0.26100) et l’hôte `WIN-GFSD7P78E99`.
- **Recherche Graylog (p. 52, figure 21 = capture 17)** : le texte annonce
  `site:site-A` ; la capture montre `filebeat_site:site\-A`, fenêtre
  5 minutes, 9 résultats en 559 ms, horodatés 17:31:18 UTC (18:31 WAT sur
  l’horloge du poste). Les messages visibles concernent `sysstat-collect`,
  `CRON` (anacron) et `update-notifier`. Le nom de champ diffère de celui
  utilisé par le texte ; l’écart est signalé et aucune autre requête n’est
  extrapolée.
- **Streams, dashboards et alertes (p. 56–61)** : le texte décrit trois
  Streams (`Site-A`, `Site-B`, `Sécurité` avec `EventID:4624` et `4625`),
  quatre dashboards (global, Site A, Site B, sécurité avec filtre
  `EventID:4624 OR EventID:4625`) et trois alertes (`EventID:4625`,
  `message:*error* OR message:*failed*`, variation anormale du volume de logs),
  avec actions de notification (interface, stream dédié, e-mail/webhook selon
  configuration). **Aucune capture, aucun seuil chiffré, aucune preuve de
  déclenchement** ne sont fournis : ces éléments sont déclarés, pas prouvés.
- **Absence de preuve de réception Site B** : aucune capture Graylog
  `site:site-B`, `EventID:4624` ou `EventID:4625` n’est publiée ; le test de
  sortie Winlogbeat prouve la connexion au Beats Input, pas l’indexation
  d’événements Windows. Script de test
  [`../scripts/12-tester-collecte-beats.sh`](../scripts/12-tester-collecte-beats.sh) ;
  extrait [`../logs/03-extrait-collecte-beats-recherches.log`](../logs/03-extrait-collecte-beats-recherches.log).

## Fiche 9 — Sécurité, limites et problèmes

- **Secrets de laboratoire** : le PDF affiche en clair le secret Graylog de
  96 caractères, le mot de passe administrateur, son hash SHA-256, le mot de
  passe initial OpenSearch et les clés WireGuard privées/publiques. Aucun de
  ces valeurs n’est reproduit dans le dépôt : placeholders dans les configs,
  variables d’environnement dans les scripts, masquage opaque et vérifié
  visuellement dans les captures 06, 09, 10, 11 et 12.
- **Données personnelles** : organigramme nominatif (figure 1), intervenants
  et planification/Gantt (figures 24 à 26) ; le PDF n’est pas publié et aucune
  capture nominative n’est reprise.
- **Exposition réseau** : Graylog en HTTP clair, OpenSearch sans
  authentification (`plugins.security.disabled: true`), Beats Input avec TLS
  désactivé (justifié par WireGuard mais visible en `TLS WARN` dans la capture
  19), MongoDB local sans authentification décrite, clés privées WireGuard
  stockées sur disque (`chmod 600`). Ce montage convient à un laboratoire isolé.
- **Écarts documentés** : adresse centrale `192.168.20.10`/`X` dans le texte
  contre `192.168.20.4` sur les captures ; Ubuntu 22.04 annoncé contre 24.04.4
  LTS dans le journal Filebeat ; `type: log` contre `filestream` ; `site:site-A`
  contre `filebeat_site:site\-A` ; Winlogbeat texte simplifié contre capture 18
  détaillée ; capture 16 trop courte (1282 × 327 px) exclue ; Beats Input non
  capturé.
- **Échec OpenSearch** : le premier démarrage échoue à 17:46:47 WAT ; le
  redémarrage explicite est la preuve du dépannage. Aucun diagnostic root cause
  n’est fourni par la source.
- **Limites de preuve** : les Streams, dashboards, alertes et tests négatifs
  VPN ne sont pas capturés ; aucune durée globale n’est indiquée ; les journaux
  `logs/` sont des extraits de synthèse clairement libellés, pas des journaux
  d’exécution bruts.

| Problème / écart | Détail dans la source | Traitement ou précaution |
|---|---|---|
| Secret, mot de passe et hash exposés | Figures 8, 10, p. 32 et 38 | PDF non publié ; capture 06 masquée ; configs et scripts sans valeur réelle |
| Clés WireGuard exposées | Figures 11 à 14 | Captures 09 à 12 masquées ; configs en placeholders ; clés non publiées |
| Noms de tiers | Figures 1, 24 à 26 | Exclus ; aucun nom repris dans les textes et le schéma |
| Adresse serveur contradictoire | Texte : `.10` / `.X` ; captures : `192.168.20.4` | Écart consigné ; scripts en variable ; aucune adresse inventée |
| Échec initial OpenSearch | Capture 05 : timeout à 17:46:47 WAT | Signalé ; restart documenté ; script 03 reproduit l’étape |
| Filebeat filestream vs log | Capture 13 vs texte p. 48 | Forme capturée retenue ; écart commenté |
| Winlogbeat enrichi sur capture | Capture 18 vs texte p. 53 | Capture retenue ; sortie reprise du texte et signalée |
| Champ de recherche divergent | `site:site-A` vs `filebeat_site:site\-A` | Requête capturée citée telle quelle |
| Beats Input non capturé | Figure 15 absente des images | Décrit d’après le tableau ; preuves fonctionnelles 17 et 19 |
| Streams, dashboards, alertes sans capture | Pages 56 à 61 | Déclarés hors preuve visuelle ; aucun écran inventé |
| Réception Site B non capturée | Aucune recherche Windows dans Graylog | Limite explicite ; seule la sortie Winlogbeat est prouvée |
| Capture version Filebeat trop courte | Figure 16 : 1282 × 327 px | Exclue ; version 9.3.2 visible dans les captures 14 et 15 |
| Sécurité de laboratoire | HTTP, OpenSearch sans auth, TLS Beats off | Documenté ; évolutions proposées en conclusion |
| Aucune durée globale | Seules les captures du 1er juin 2026 sont horodatées | Aucune durée inventée ; fenêtre des preuves indiquée |

## Fiche 10 — Traçabilité

- **Document de référence** : mémoire ESGAE 2025-2026, 81 pages, 4 270 870
  octets, SHA-256 `5b98bab55d8b69711c58599e09a9779cd5b4056816144c1ba607259cac73d81c`.
  Non copié dans le dépôt ; aucune copie dans `document/`.
- **Captures (19 fichiers dans `screenshots/`)** : `01-vmware-machines-virtuelles.png`
  à `19-test-winlogbeat-connexion.png`, correspondant aux figures 3 à 14 et 17
  à 23. Résolutions : 903 × 417 px pour la capture 01, puis 1273 × 498 px à
  1663 × 882 px pour les autres ; toutes ≥ 800 px de large et ≥ 400 px de
  haut. Masquages vérifiés visuellement sur les captures 06, 09, 10, 11 et 12.
- **Configurations (10 fichiers dans `configs/`)** :
  `mongodb-org-6.0.list`, `opensearch-2.x.list`, `opensearch.yml`,
  `opensearch-jvm.options`, `graylog-server.conf`, `wireguard-wg0-serveur.conf`,
  `wireguard-wg0-site-a.conf`, `wireguard-wg0-site-b.conf`,
  `filebeat.yml`, `winlogbeat.yml`. Aucun secret réel.
- **Scripts (12 fichiers dans `scripts/`)** : dix scripts bash
  (`01-preparer-graylog-srv.sh` à `07-configurer-wireguard-site-a.sh`,
  `09-installer-filebeat-site-a.sh`, `11-ouvrir-firewall-beats-input.sh`,
  `12-tester-collecte-beats.sh`) vérifiés par `bash -n` (OK), et deux scripts
  PowerShell (`08-generer-cles-wireguard-site-b.ps1`,
  `10-installer-winlogbeat-site-b.ps1`) relus statiquement. Les secrets passent
  par des variables d’environnement ou des clés générées localement.
- **Extraits de synthèse (3 fichiers dans `logs/`)** :
  `01-extrait-installation-serveur.log`, `02-extrait-vpn-wireguard.log`,
  `03-extrait-collecte-beats-recherches.log`. Ce sont des synthèses rédigées,
  pas des journaux bruts.
- **Schéma** : `schemas/architecture.svg` (thème sombre bleu nuit / ambre /
  cyan, distinct des fiches précédentes) rendu en PNG 1440 × 1000 via Chromium
  headless et vérifié visuellement.
- **Publication** : fiche `21-16` publiée le 24 décembre 2026 dans
  `sysadmin-lab`, catégorie *Projets personnels & académiques*
  (`21-projets-personnels`). Le PDF source reste hors dépôt. Contrôles :
  `python3 tools/check_projects.py 16-deploiement --strict` (0 erreur,
  0 avertissement) et `python3 bin/verifier_catalogue.py` (catalogue cohérent).
