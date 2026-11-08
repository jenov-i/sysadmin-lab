# Rapport d’audit — Supervision de services avec Nagios Core et notifications Telegram

Projet `21-07` · *Projets personnels & académiques* · 22 décembre 2026, refondu le 23 décembre 2026

## Fiche 1 — Contexte et besoin

Le rapport de projet de groupe n° 2 décrit, étape par étape, la mise en place
d’une supervision de services avec **Nagios Core 4.5.14** et **Nagios Plugins
2.5** sur Ubuntu Server 22.04 LTS, complétée par un script de notification
**Telegram** appelant l’API Bot (`sendMessage`). Le besoin est double : déployer
une supervision sans agent de trois machines VMware, avec des contrôles et des
seuils explicites, et prouver la chaîne complète détection → notification →
rétablissement par des scénarios de panne simulée. Le rapport est un travail
d’équipe du Master 1 STN (option Administration et Supervision des Réseaux,
CFI-CIRAS Brazzaville) : NGABOMI Riddan, DANDOU Jenovi, BALLEY Bovice, MBERI
Christian, encadrés par M. Martial PANGUI.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Cadre | Projet de groupe n° 2 — Master 1 Sciences et Technologies du Numérique, option Administration et Supervision des Réseaux, CFI-CIRAS Brazzaville, 37 pages |
| Équipe | NGABOMI Riddan, DANDOU Jenovi, BALLEY Bovice, MBERI Christian |
| Enseignant | M. Martial PANGUI |
| Hyperviseur | VMware Workstation `25.0.0.24995812` ; réseau `VMnet9` NAT `192.168.99.0/24`, passerelle `.2`, DHCP `.128`–`.254` |
| `nagios-srv` | Ubuntu Server 22.04 LTS, `192.168.99.10/24`, 2 vCPU / 2 Go / 20 Go ; Nagios Core 4.5.14, plugins 2.5, Apache 2.4.52 |
| `srv-linux` | Ubuntu Server 22.04 LTS, `192.168.99.20/24`, 1 vCPU / 1 Go / 20 Go ; Apache 2.4.52 (HTTP/HTTPS), Bind9 9.18.39 (`m1.lab`), OpenSSH |
| `pc-w10` | Windows 10 Pro, `192.168.99.30/24`, 2 vCPU / 4 Go / 20 Go ; ICMP autorisé, RDP 3389/tcp |
| Hôte physique | Debian `192.168.99.1`, navigateur vers `http://192.168.99.10/nagios` |
| Alertes | Bot Telegram `@nagios_m1_g2_bot` ; `notify_telegram.sh` ; `telegram.conf` en mode 600 (`nagios:nagios`) |
| Livrables publiés | `README.md`, ce rapport, DOCX source et PDF de rendu dans `document/`, 37 captures de pages, 1 schéma SVG/PNG, 11 fichiers de configuration, 8 scripts, 3 journaux de synthèse |
| Hors périmètre | Supervision avec agent (NRPE/NCPA), métriques CPU/mémoire distantes, historique graphique, haute disponibilité, HTTPS sur l’interface web |
| Secrets | Jeton BotFather flouté dans le rapport ; aucun jeton, `chat_id` ou mot de passe recopié dans les fichiers texte, configurations, scripts ou journaux ; dépôt privé |

## Fiche 3 — Prérequis

1. VMware Workstation 25 avec un réseau NAT `VMnet9` en `192.168.99.0/24`,
   passerelle `192.168.99.2`, plage DHCP `.128`–`.254` laissant libres `.10`,
   `.20` et `.30`.
2. Trois VM : deux Ubuntu Server 22.04 LTS (`nagios-srv`, `srv-linux`) et un
   poste Windows 10 Pro (`pc-w10`), avec accès Internet via le NAT pour
   `apt`, les sources Nagios et l’API Telegram.
3. Paquets de compilation et dépendances (`autoconf`, `gcc`, `make`,
   `libssl-dev`, `libgd-dev`, `apache2`, `php`, `libapache2-mod-php`, `curl`,
   `jq`, `bind9-dnsutils`, `snmp`, `gettext`, etc.) ; côté `srv-linux` :
   `apache2`, `ssl-cert`, `bind9`, `bind9-utils`, `bind9-dnsutils`,
   `openssh-server`.
4. Un bot Telegram créé avec `@BotFather`, un jeton d’API et un `chat_id` de
   chat privé ou de groupe, conservés dans `/usr/local/nagios/etc/telegram.conf`
   (mode 600, propriétaire `nagios`).
5. Les sources figées `nagios-4.5.14.tar.gz` et
   `nagios-plugins-2.5.tar.gz` ; l’empreinte SHA-256 doit être relevée au
   journal du projet.
6. Un compte web `nagiosadmin` créé par `htpasswd` avec saisie interactive du
   mot de passe, jamais présent dans le rapport.
7. Aucune donnée personnelle réelle, aucun secret de production.

## Fiche 4 — Architecture et flux

- **Un serveur de supervision (`nagios-srv`, `.10`)** exécute Nagios Core
  4.5.14 et ses plugins ; Apache expose l’interface web
  `http://192.168.99.10/nagios` (authentification de base).
- **Deux cibles supervisées sans agent** : `srv-linux` (`.20`) pour ICMP, SSH,
  HTTP, HTTPS et DNS ; `pc-w10` (`.30`) pour ICMP et RDP 3389.
- **Flux 1 et 2 — contrôles actifs** : Nagios lance les plugins toutes les
  minutes (`check_interval 1`), avec nouvel essai chaque minute
  (`retry_interval 1`) et trois essais avant l’état HARD
  (`max_check_attempts 3`). Codes retour : 0 OK, 1 WARNING, 2 CRITICAL,
  3 UNKNOWN.
- **Flux 3 — notification HTTPS** : à chaque changement d’état confirmé HARD
  (options hôte `d,u,r`, service `w,u,c,r`), Nagios appelle
  `notify_telegram.sh`, qui envoie un message à `https://api.telegram.org`
  (`sendMessage`) via la passerelle NAT `.2`. Report possible toutes les
  30 minutes (`notification_interval 30`), période 24x7.
- **Flux 4 — livraison** : l’API Bot dépose le message dans le chat Telegram
  de l’administrateur.
- **Flux 5 — console** : l’hôte physique Debian (`.1`) consulte l’interface
  web sur le port 80.
- **Intégration DNS** : Bind9 sur `srv-linux` sert la zone `m1.lab` ; le
  contrôle DNS personnalisé `m1_check_dns` vérifie la résolution de
  `srv-linux.m1.lab` vers `192.168.99.20` avec seuils 1 s / 3 s.
- Schéma publié : [`../schemas/architecture.svg`](../schemas/architecture.svg)
  et [`../schemas/architecture.png`](../schemas/architecture.png), reconstitué à
  partir de la Figure 1 du rapport. Extraits :
  [`../configs/`](../configs/), scripts : [`../scripts/`](../scripts/).

```
                      Internet / API Telegram (HTTPS 443)
                                  ▲ flux 3       │ flux 4
                                  │              ▼
   Réseau VMnet9 NAT 192.168.99.0/24        Téléphone administrateur
   ┌──────────────────────────────┐
   │ nagios-srv .10               │ ── flux 1 ──► srv-linux .20
   │ Nagios Core 4.5.14           │               Apache · Bind9 · SSH
   │ Plugins 2.5 · Apache 2.4.52  │ ── flux 2 ──► pc-w10 .30
   │ notify_telegram.sh           │               Windows 10 Pro
   │ hôte Debian .1 ── flux 5 ───►│  (console web :80/nagios)
   └──────────────────────────────┘
```

## Fiche 5 — Réseau, hôtes et préparation

- **Réseau VMware** : `VMnet9` NAT `192.168.99.0/24`, masque
  `255.255.255.0`, passerelle `.2`, DHCP `.128`–`.254`. Le § 3, étape 2,
  mentionne à tort `192.168.100.0` ; la Figure 2 et les fichiers Netplan
  confirment `192.168.99.0/24` (écart en fiche 9).
- **`nagios-srv`** : nom d’hôte `nagios-srv`, fuseau `Africa/Brazzaville`,
  cloud-init réseau désactivé (`99-disable-network-config.cfg`), Netplan
  [`../configs/netplan-nagios-srv.yaml`](../configs/netplan-nagios-srv.yaml) :
  `ens33`, `dhcp4: false`, `192.168.99.10/24`, route par défaut via
  `192.168.99.2`, DNS `192.168.99.2` et `1.1.1.1`, fichier en mode 600.
  Contrôles : pings `.2` et `1.1.1.1`, `getent hosts api.telegram.org`,
  code HTTP de `https://api.telegram.org` (Figure 3, capture `07`).
- **`srv-linux`** : Netplan
  [`../configs/netplan-srv-linux.yaml`](../configs/netplan-srv-linux.yaml)
  (`192.168.99.20/24`) ; installation d’Apache, `ssl-cert`, Bind9 et OpenSSH ;
  page d’accueil HTML « srv-linux - Projet 2 supervision » ; activation de
  `ssl` et du site `default-ssl` avec certificat auto-signé (Figure 4 « site »,
  capture `08`).
- **Zone DNS `m1.lab`** :
  [`../configs/bind-named.conf.local`](../configs/bind-named.conf.local) et
  [`../configs/bind-db.m1.lab`](../configs/bind-db.m1.lab) — SOA
  `ns1.m1.lab. admin.m1.lab.`, sérial `2026101401`, refresh 604800, retry
  86400, expire 2419200, cache négatif 604800 ; NS `ns1.m1.lab.` ; A `ns1` et
  `srv-linux` → `.20`, `nagios-srv` → `.10`, `pc-w10` → `.30`. Validations
  `named-checkconf`, `named-checkzone`, `dig`, écoute des ports 22, 53, 80,
  443 (Figure 4 « DNS », capture `10` — même numéro de figure que la précédente).
- **`pc-w10`** : IP statique `192.168.99.30/24`, passerelle et DNS `.2`,
  Bureau à distance activé, règle PowerShell d’autorisation ICMPv4 Echo
  (type 8) publiée dans
  [`../scripts/08-pare-feu-pc-w10.ps1`](../scripts/08-pare-feu-pc-w10.ps1) ;
  contrôle du port 3389 en écoute. Le texte parle par endroits de Windows 11
  et de `pc-win11` alors que la VM configurée est `pc-w10` sous Windows 10 Pro
  (écart en fiche 9).
- **Scripts de reprise** :
  [`../scripts/01-preparer-nagios-srv.sh`](../scripts/01-preparer-nagios-srv.sh),
  [`../scripts/02-preparer-srv-linux.sh`](../scripts/02-preparer-srv-linux.sh) ;
  extrait : [`../logs/01-extrait-reseau-installation.log`](../logs/01-extrait-reseau-installation.log).

## Fiche 6 — Nagios Core, plugins et configuration de la supervision

- **Installation de Nagios Core 4.5.14** : dépendances listées au chapitre 6
  (dont `curl`, `jq` et `bind9-dnsutils`), téléchargement de
  `nagios-4.5.14.tar.gz` depuis les releases GitHub, `sha256sum`,
  `./configure --with-httpd-conf=/etc/apache2/sites-enabled`, `make all`,
  `install-groups-users`, ajout de `www-data` au groupe `nagios`, `make install`,
  `install-daemoninit`, `install-commandmode`, `install-config`,
  `install-webconf`, activation de `rewrite` et `cgi`, redémarrage d’Apache.
  Compte `nagiosadmin` créé par `htpasswd -c` (saisie interactive). Service
  `nagios` activé au démarrage ; version relevée `Nagios Core 4.5.14`
  (Figures 5 et 6, capture `12`) ; interface web joignable (Figure 7,
  capture `13`). Script :
  [`../scripts/03-installer-nagios-core.sh`](../scripts/03-installer-nagios-core.sh).
- **Nagios Plugins 2.5** : compilation avec
  `--with-nagios-user=nagios --with-nagios-group=nagios` ; vérification de
  `check_ping`, `check_ssh`, `check_http`, `check_dns`, `check_tcp`,
  `check_disk`, `check_load` ; tests manuels (HTTP, HTTPS, DNS, TCP 3389)
  avant intégration (Figure 8, capture `14`). Script :
  [`../scripts/04-installer-plugins-nagios.sh`](../scripts/04-installer-plugins-nagios.sh).
- **Organisation des fichiers** : sauvegarde de `nagios.cfg`, création de
  `/usr/local/nagios/etc/servers/`, activation de
  `cfg_dir=/usr/local/nagios/etc/servers`, commentaire de
  `cfg_file=/usr/local/nagios/etc/objects/localhost.cfg` pour éviter le doublon
  avec la définition `nagios-srv`. Script de déploiement :
  [`../scripts/05-deployer-configuration.sh`](../scripts/05-deployer-configuration.sh).
- **Commandes et contacts** :
  [`../configs/commands-m1.cfg`](../configs/commands-m1.cfg)
  (`notify-host-by-telegram`, `notify-service-by-telegram`, `m1_check_dns`) ;
  [`../configs/contacts-m1.cfg`](../configs/contacts-m1.cfg) — contact
  `telegram-admin` (modèle `generic-contact`, e-mail `root@localhost`) et
  groupe `telegram-admins`.
- **Modèles** : [`../configs/templates-m1.cfg`](../configs/templates-m1.cfg) —
  `m1-host` (contrôle `check-host-alive`, période 24x7, `check_interval 1`,
  `retry_interval 1`, `max_check_attempts 3`, notification toutes les
  30 minutes, options `d,u,r`) et `m1-service` (options `w,u,c,r`), tous deux
  rattachés à `telegram-admins` et marqués `register 0`.
- **Hôtes et services** :
  [`../configs/hosts-m1.cfg`](../configs/hosts-m1.cfg) — `nagios-srv` `.10`,
  `srv-linux` `.20`, `pc-w10` `.30`, groupe `m1-lab` ;
  [`../configs/services-m1.cfg`](../configs/services-m1.cfg) — 12 services :
  `nagios-srv` (SSH `check_ssh!-t 10`, interface web HTTP `check_http!-w 1 -c 3`,
  disque racine `check_local_disk!20%!10%!/`, charge
  `check_local_load!5.0,4.0,3.0!10.0,6.0,4.0`), `srv-linux` (PING
  `100.0,20%` / `500.0,60%`, SSH, HTTP, HTTPS, DNS `m1_check_dns`), `pc-w10`
  (PING, RDP TCP 3389).
- **Validation** : `chown -R nagios:nagios`, puis
  `/usr/local/nagios/bin/nagios -v /usr/local/nagios/etc/nagios.cfg` ; le
  rapport annonce comme résultat attendu « Total Warnings: 0 » et « Total
  Errors: 0 », illustré par la Figure 11 (capture `26`), suivi du redémarrage
  de `nagios`.

## Fiche 7 — Bot Telegram et script de notification

- **Création du bot** : conversation avec `@BotFather`, `/newbot`, nom affiché
  « Nagios M1 Groupe 2 », nom d’utilisateur `@nagios_m1_g2_bot` (écrit
  `{{nagios_m1_g2_bot}}` dans le texte du rapport). Le jeton d’API est un
  secret ; la capture du rapport (image 12, Figure 9, page 15) le montre
  volontairement flouté. Les captures BotFather sont horodatées du
  20 octobre 2026 (12:24 à 12:29). Un message `/start` est envoyé au bot pour
  obtenir le `chat_id`.
- **Configuration sécurisée** :
  [`../configs/telegram.conf.exemple`](../configs/telegram.conf.exemple)
  (modèle à chevrons, sans secret) ; le fichier réel est créé vide avec
  `install -m 600 -o nagios -g nagios`, puis renseigné avec `BOT_TOKEN` et
  `CHAT_ID`. Le `chat_id` est lu via `getUpdates` et `jq` sans écrire le jeton
  dans la commande ; les valeurs réelles ne figurent pas dans les livrables.
- **Script** : [`../configs/notify_telegram.sh`](../configs/notify_telegram.sh)
  (copie opérationnelle installée en 750, `nagios:nagios` dans
  `/usr/local/nagios/libexec/`). Il vérifie la lisibilité de la configuration et
  la présence de `BOT_TOKEN` / `CHAT_ID`, lit huit arguments (type, type de
  notification, hôte, état, adresse, sortie, date, service), choisit une icône
  et un libellé selon l’état (NORMAL, AVERTISSEMENT, CRITIQUE,
  INCONNU/INJOIGNABLE), construit un message avec titre `ALERTE SERVICE` ou
  `ALERTE HÔTE`, puis appelle `sendMessage` en POST avec `chat_id`, `text` et
  `parse_mode=HTML` (`--connect-timeout 5`, `--max-time 15`). Il journalise
  `SUCCESS: ... -> HTTP 200` si le code HTTP vaut 200 et que la réponse contient
  `"ok": true`, sinon `ERROR: ...` et sort avec le code 2.
- **Commandes Nagios** : `notify-host-by-telegram` et
  `notify-service-by-telegram` transmettent les macros `$NOTIFICATIONTYPE$`,
  `$HOSTNAME$`, `$HOSTSTATE$`/`$SERVICESTATE$`, `$HOSTADDRESS$`,
  `$HOSTOUTPUT$`/`$SERVICEOUTPUT$`, `$LONGDATETIME$` et `$SERVICEDESC$`.
- **Test manuel** :
  [`../scripts/06-tester-notification-telegram.sh`](../scripts/06-tester-notification-telegram.sh)
  vérifie les droits 600 et lance le script en tant que `nagios` avec les
  arguments `SERVICE PROBLEM srv-linux CRITICAL 192.168.99.20 "Test manuel du
  script" ... HTTP`. Le rapport attend un message « 🔴 NAGIOS PROBLEM » et une
  ligne `HTTP 200` ; la Figure 10 (page 19, capture `19`) montre le message reçu
  dans Telegram, horodaté du 20 octobre 2026 vers 12:50. Le script produit
  toutefois le titre « ALERTE SERVICE » avec l’état « CRITIQUE » (écart en
  fiche 9).
- Extrait de synthèse :
  [`../logs/02-extrait-bot-telegram-script.log`](../logs/02-extrait-bot-telegram-script.log).

## Fiche 8 — Scénarios, résultats et preuves

Le rapport présente dix tableaux de bord et scénarios aux chapitres 10 et 11.
Les preuves publiées sont les **rendus fidèles des 37 pages** du PDF
(120 dpi, 993 × 1404 px), listés avec leur légende dans le README. Les copies
d’écran internes montrent l’interface Nagios, des terminaux, le journal Nagios
et des conversations Telegram datées du 20 octobre 2026.

| Scénario | Manipulation | Comportement documenté | Preuve |
|---|---|---|---|
| 1 — État normal et notification personnalisée | Notification personnalisée depuis la page du service `srv-linux – HTTP` | Tous les hôtes UP et services OK ; message CUSTOM reçu dans Telegram | Figures 12–14 (captures `27`–`29`) ; captures Telegram |
| 2 — Panne Apache | `sudo systemctl stop apache2` sur `srv-linux`, puis `start` | HTTP et HTTPS passent CRITICAL en SOFT (1/3, 2/3) puis HARD (3/3), sortie « Connection refused » ; alertes Telegram CRITICAL ; retour OK et messages RECOVERY | Figures 15–18 (captures `30`–`32`) |
| 3 — Panne DNS | `sudo systemctl stop bind9` sur `srv-linux`, puis `start` | Service DNS CRITICAL (SOFT puis HARD) ; alerte Telegram puis message RECOVERY ; autres services OK | Figures 19–20 (captures `33`–`34`) |
| 4 — Latence réseau | `tc qdisc add ... netem delay 300ms`, puis `change ... 700ms`, puis `del` | PING passe WARNING (RTA > 100 ms) puis CRITICAL (RTA > 500 ms), puis retour OK ; une notification par changement confirmé ; HTTP/HTTPS/DNS peuvent aussi passer WARNING | Décrit page 34 ; aucune figure dédiée |
| 5 — Hôte indisponible | Déconnexion de la carte réseau de `pc-w10` dans VMware ou extinction | Hôte `pc-w10` DOWN (SOFT puis HARD), services CRITICAL ; notification d’hôte DOWN puis UP/RECOVERY après rétablissement | Figures 23–24 (captures `35`–`36`) |

- **Résultats d’ensemble** : la vue tactique et le détail des services
  (Figures 12 et 13) précèdent les scénarios ; le journal Nagios du scénario 2
  (Figure 18) montre la succession SOFT → HARD → notification → retour à OK.
  Le délai théorique maximal de détection est d’environ **3 minutes**
  (3 essais × 1 minute).
- **Niveau de preuve** : les copies d’écran prouvent la réception des messages
  Telegram, l’état des services et la validation de configuration. Les
  sorties de terminal et le journal Nagios sont ceux imprimés dans le rapport ;
  **aucun journal d’exécution horodaté séparé n’est joint**. Les trois fichiers
  de `logs/` sont des extraits de synthèse du rapport.
- **Écarts de numérotation** : Figure 4 en double (site web page 8 et DNS
  page 10) ; figures 21 et 22 absentes (passage de 20 à 23).

## Fiche 9 — Sécurité, limites et problèmes

- **Sécurité mise en place** : `telegram.conf` en mode 600 (`nagios:nagios`),
  jeton hors du script ; script exécuté avec le compte `nagios` (moindre
  privilège) ; contrôle HTTP 200 et `"ok": true` avant de considérer l’envoi
  réussi ; interface web protégée par authentification de base ; pare-feu
  limité aux ports nécessaires ; réseau de laboratoire NAT.
- **Limites reconnues par le rapport** : supervision sans agent (pas de CPU ni
  de mémoire des hôtes distants), pas d’historique graphique ni de découverte
  automatique, configuration manuelle, alertes multiples en cas de panne d’hôte
  sans dépendances, dépendance à Internet et à Telegram, serveur de
  supervision unique (point de défaillance), interface web en HTTP.
- **Améliorations proposées** : NRPE ou NCPA, PNP4Nagios ou NagiosGraph,
  dépendances entre hôtes et services, seconde voie de notification (e-mail),
  HTTPS sur l’interface, configuration versionnée dans Git.

| Problème / écart | Détail | Précautions |
|---|---|---|
| Systèmes et poste divergents | § 2.2 : Ubuntu Server 24.04 LTS et `pc-win11` / Windows 11 ; § 2.1, chapitres 4–8, conclusion, configurations et captures : Ubuntu Server 22.04 LTS et `pc-w10` / Windows 10 Pro ; le résultat attendu du scénario 5 cite encore `pc-win11` | Retenir 22.04 LTS et `pc-w10`, corriger le tableau et le scénario 5 |
| Sous-réseau | § 3 étape 2 : `192.168.100.0` ; Figure 2, § 2.2 et Netplan : `192.168.99.0/24` | Retenir `192.168.99.0/24` |
| Numérotation des figures | Figure 4 utilisée deux fois ; figures 21–22 absentes | Renuméroter et corriger les renvois |
| Format du message | Texte annoncé « en texte brut » mais script en `parse_mode=HTML` avec balises `<b>`, `<pre>`, `<i>` | Choisir un mode unique et échapper les caractères si HTML |
| Libellé du test | Attendu « 🔴 NAGIOS PROBLEM », script produisant « ALERTE SERVICE » / état « CRITIQUE » | Aligner le texte ou le script |
| Nom du bot | Texte `{{nagios_m1_g2_bot}}`, capture `@nagios_m1_g2_bot` | Retirer les accolades |
| Jeton dans l’URL `curl` | Visible brièvement dans la liste des processus | Utiliser un fichier de configuration `curl` (`-K`) sur un serveur partagé ; révoquer via BotFather en cas de fuite |
| Ancienne fiche / portfolio | Annonçaient Ubuntu 24.04 et `pc-win11` | Remplacés par la fiche fondée sur le rapport |
| Renvois « § 12 » | Le rapport parle de § 12 alors qu’il s’agit du chapitre 12 | Harmoniser la numérotation |

## Fiche 10 — Traçabilité

- **Document source** : `Rapport_Projet2_Nagios_Telegram_Groupe2.docx`,
  27 713 116 octets, SHA-256
  `f784beaa433a8e6032caa9d64ff2b0475748689d8b30eac06358cbf564b1fb38`,
  créé le 14 octobre 2026 14:40:32 UTC, modifié le 23 octobre 2026
  08:59:48 UTC, titre « Projet 2 – Supervision avec Nagios Core et Telegram »,
  auteur « Groupe 2 – M1 ASR » ; copie publiée dans
  [`../document/Rapport_Projet2_Nagios_Telegram_Groupe2.docx`](../document/Rapport_Projet2_Nagios_Telegram_Groupe2.docx).
- **Export PDF de rendu** : `Rapport_Projet2_Nagios_Telegram_Groupe2.pdf`,
  9 338 575 octets, SHA-256
  `42b6f377931d324e9f37f7a7644e21c780c279268a0e68f3b66d71d3578869b5`,
  37 pages, ONLYOFFICE 9.3.1.8, créé le 20 octobre 2026 17:50:53 WAT, modifié
  le 6 novembre 2026 19:39:44 WAT ; texte identique au DOCX hors en-têtes et
  pieds de page répétés ; copie publiée dans
  [`../document/Rapport_Projet2_Nagios_Telegram_Groupe2.pdf`](../document/Rapport_Projet2_Nagios_Telegram_Groupe2.pdf).
- **Auteurs du rapport** : NGABOMI Riddan, DANDOU Jenovi, BALLEY Bovice,
  MBERI Christian — Master 1 Sciences et Technologies du Numérique, option
  Administration et Supervision des Réseaux, CFI-CIRAS Brazzaville ; enseignant
  M. Martial PANGUI.
- **Captures** : 37 rendus de pages entières du PDF à 120 dpi (993 × 1404 px),
  nommés `01-…` à `37-…` dans `screenshots/`. La pagination imprimée va de 1
  à 36 (couverture non numérotée). Les copies d’écran internes portent des
  dates du 20 octobre 2026 ; le jeton BotFather est flouté dans le rapport.
- **Configurations** : 11 fichiers dans `configs/` — Netplan `nagios-srv` et
  `srv-linux`, `named.conf.local`, `db.m1.lab`, `commands-m1.cfg`,
  `contacts-m1.cfg`, `templates-m1.cfg`, `hosts-m1.cfg`, `services-m1.cfg`,
  `notify_telegram.sh`, `telegram.conf.exemple`.
- **Scripts** : 8 scripts dans `scripts/` — 7 scripts bash de préparation,
  installation, déploiement, test et vérification (syntaxe contrôlée par
  `bash -n`), et 1 script PowerShell pour le pare-feu ICMPv4 de `pc-w10`.
- **Journaux** : 3 extraits de synthèse dans `logs/` (réseau/installation,
  bot/script, scénarios/tests) ; ce sont des extraits rédigés à partir du
  rapport, pas des journaux d’exécution. Aucun fichier de provenance séparé
  n’est conservé.
- **Remplacement de l’ancienne fiche** : l’ancienne fiche s’appuyait sur le
  portfolio et un PDF de 37 pages sans exploiter les configurations ni les
  captures ; elle est remplacée par la présente fiche fondée sur le DOCX fourni
  par l’auteur et son export PDF. Aucun jeton, `chat_id`, mot de passe ou chemin
  local n’est publié dans les fichiers texte.
