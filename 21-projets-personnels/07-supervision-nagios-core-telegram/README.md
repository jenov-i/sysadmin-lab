# Supervision de services avec Nagios Core et notifications Telegram

## Objectif

Déployer pas à pas une **supervision de services sans agent** avec **Nagios Core
4.5.14** et **Nagios Plugins 2.5** sur Ubuntu Server 22.04 LTS : trois machines
sur un réseau VMware NAT `192.168.99.0/24` (`nagios-srv`, `srv-linux`, `pc-w10`),
douze contrôles actifs (ICMP, SSH, HTTP, HTTPS, DNS, RDP/TCP, disque, charge),
des seuils **OK / WARNING / CRITICAL**, la confirmation **SOFT / HARD** après
trois essais, puis une alerte envoyée sur **Telegram** par un script maison
appelant l’API Bot (`sendMessage`). Cinq scénarios de test (état normal, arrêt
d’Apache, arrêt de Bind9, latence réseau `tc netem`, coupure du poste Windows)
doivent prouver la détection, la notification et le rétablissement.

Ce dossier publie la fiche complète du **Projet de groupe n° 2** (Master 1
Sciences et Technologies du Numérique, option Administration et Supervision des
Réseaux, CFI-CIRAS Brazzaville, 37 pages) : **NGABOMI Riddan, DANDOU Jenovi,
BALLEY Bovice, MBERI Christian**, encadrés par **M. Martial PANGUI**. Le rapport
source est joint dans [`document/`](document/).

## Environnement

| Élément | Détail |
|---|---|
| Cadre | Projet de groupe n° 2 — Master 1 STN, option Administration et Supervision des Réseaux, CFI-CIRAS Brazzaville, rapport de 37 pages |
| Équipe | NGABOMI Riddan, DANDOU Jenovi, BALLEY Bovice, MBERI Christian — enseignant : M. Martial PANGUI |
| Hyperviseur | VMware Workstation `25.0.0.24995812` ; réseau `VMnet9` NAT `192.168.99.0/24`, passerelle `192.168.99.2`, DHCP `192.168.99.128`–`.254` |
| Hôte physique | Debian `192.168.99.1`, navigateur d’administration de l’interface Nagios |
| `nagios-srv` | Ubuntu Server 22.04 LTS, `192.168.99.10/24`, 2 vCPU / 2 Go / 20 Go — Nagios Core 4.5.14, Nagios Plugins 2.5, Apache 2.4.52, interface `/nagios` |
| `srv-linux` | Ubuntu Server 22.04 LTS, `192.168.99.20/24`, 1 vCPU / 1 Go / 20 Go — Apache 2.4.52 (HTTP 80, HTTPS 443), Bind9 9.18.39 (zone `m1.lab`), OpenSSH 22/tcp |
| `pc-w10` | Windows 10 Pro, `192.168.99.30/24`, 2 vCPU / 4 Go / 20 Go — réponse ICMP autorisée au pare-feu, Bureau à distance RDP 3389/tcp |
| Domaine | `m1.lab` — SOA `ns1.m1.lab. admin.m1.lab.`, sérial `2026101401`, A pour `ns1`, `srv-linux`, `nagios-srv`, `pc-w10` |
| Alertes | Bot Telegram `@nagios_m1_g2_bot` créé avec BotFather ; script `notify_telegram.sh` ; jeton et `chat_id` dans `telegram.conf` (mode 600, `nagios:nagios`), jamais dans le dépôt |
| Écart de version | Le tableau du § 2.2 écrit « Ubuntu Server 24.04 LTS » et « pc-win11 / Windows 11 » ; les chapitres 4 à 8, la conclusion, les configurations et les tests utilisent **Ubuntu Server 22.04 LTS** et **pc-w10 / Windows 10 Pro** (écart consigné ci-dessous) |

## Architecture

![Architecture de la supervision Nagios Core + Telegram : réseau VMnet9, trois VM, flux 1 à 5](schemas/architecture.png)

Source vectorielle : [`schemas/architecture.svg`](schemas/architecture.svg).
Extraits de configuration : [`configs/`](configs/) · scripts de reprise :
[`scripts/`](scripts/) · journaux de synthèse : [`logs/`](logs/).

```
                    Internet / API Telegram (HTTPS 443)
                    https://api.telegram.org — sendMessage
                                  ▲  3          │ 4
                                  │             ▼
   Réseau VMnet9 NAT 192.168.99.0/24        Téléphone administrateur
   ┌──────────────────────────────┐         (chat Telegram)
   │ 192.168.99.2  passerelle NAT │
   │                              │
   │  nagios-srv  .10             │  flux 1 : ICMP, SSH, HTTP, HTTPS, DNS
   │  Nagios Core 4.5.14          │ ───────────────►  srv-linux  .20
   │  Plugins 2.5 · Apache 2.4.52 │                   Apache · Bind9 · SSH
   │  notify_telegram.sh          │  flux 2 : ICMP, RDP 3389
   │                              │ ───────────────►  pc-w10  .30
   │                              │                   Windows 10 Pro
   │  hôte Debian .1 ── flux 5 ──►│  (console web :80/nagios)
   └──────────────────────────────┘
```

- **Flux 1 et 2 — contrôles actifs** : Nagios interroge les cibles sans agent
  (plugins `check_ping`, `check_ssh`, `check_http`, `check_dns`, `check_tcp`,
  `check_local_disk`, `check_local_load`) et reçoit un code retour 0 à 3.
- **Flux 3 — notification** : sur changement d’état confirmé HARD, Nagios appelle
  `notify_telegram.sh`, qui poste `sendMessage` vers `api.telegram.org` via la
  passerelle NAT `192.168.99.2` (HTTPS 443).
- **Flux 4 — livraison** : l’API Bot délivre le message dans le chat Telegram de
  l’administrateur.
- **Flux 5 — console** : l’hôte Debian consulte `http://192.168.99.10/nagios`
  avec le compte `nagiosadmin`.

## Étapes clés

1. **Réseau et machines virtuelles** — création du réseau `VMnet9` NAT
   `192.168.99.0/24` (passerelle `.2`, DHCP `.128`–`.254`) et des trois VM,
   adresses statiques hors plage DHCP. Captures `03` et `05` ; scripts
   [`scripts/01-preparer-nagios-srv.sh`](scripts/01-preparer-nagios-srv.sh) et
   [`scripts/02-preparer-srv-linux.sh`](scripts/02-preparer-srv-linux.sh).
2. **`nagios-srv` : système et réseau** — nom d’hôte, fuseau
   `Africa/Brazzaville`, Netplan `ens33` en `192.168.99.10/24` avec route par
   défaut via `.2`, DNS `.2` et `1.1.1.1`, cloud-init désactivé ; contrôles
   passerelle, Internet, résolution et accès HTTPS à `api.telegram.org`.
   Fichier : [`configs/netplan-nagios-srv.yaml`](configs/netplan-nagios-srv.yaml) ;
   captures `06` et `07`.
3. **Hôtes supervisés** — côté `srv-linux` : Netplan
   [`configs/netplan-srv-linux.yaml`](configs/netplan-srv-linux.yaml), Apache
   avec `ssl-cert` et site `default-ssl`, Bind9 avec
   [`configs/bind-named.conf.local`](configs/bind-named.conf.local) et la zone
   [`configs/bind-db.m1.lab`](configs/bind-db.m1.lab), validations
   `named-checkconf` / `named-checkzone` / `dig`. Côté `pc-w10` : IP statique
   `192.168.99.30`, RDP activé, règle PowerShell ICMPv4
   [`scripts/08-pare-feu-pc-w10.ps1`](scripts/08-pare-feu-pc-w10.ps1).
   Captures `08` à `10`.
4. **Installation de Nagios Core et des plugins** — compilation de Nagios Core
   4.5.14 depuis les sources, dépendances (dont `curl`, `jq`,
   `bind9-dnsutils`), modules Apache `rewrite`/`cgi`, compte web `nagiosadmin`
   créé par `htpasswd` (saisie interactive, aucun mot de passe publié), service
   `nagios` actif et version `4.5.14` ; compilation des plugins 2.5 et tests
   manuels (`check_ping`, `check_ssh`, `check_http`, `check_http -S`,
   `check_dns`, `check_tcp`). Scripts :
   [`scripts/03-installer-nagios-core.sh`](scripts/03-installer-nagios-core.sh),
   [`scripts/04-installer-plugins-nagios.sh`](scripts/04-installer-plugins-nagios.sh) ;
   captures `11` à `14`.
5. **Bot Telegram et script de notification** — création du bot avec BotFather
   (`@nagios_m1_g2_bot`), jeton flouté dans le rapport, `telegram.conf` en mode
   600, script [`configs/notify_telegram.sh`](configs/notify_telegram.sh)
   (icônes et libellés par état, message HTML, POST `sendMessage`, journal
   `telegram.log` avec code HTTP et test `"ok": true`), test manuel et preuve
   de réception. Modèle sans secret :
   [`configs/telegram.conf.exemple`](configs/telegram.conf.exemple) ; script de
   test : [`scripts/06-tester-notification-telegram.sh`](scripts/06-tester-notification-telegram.sh) ;
   captures `15` à `19`.
6. **Configuration de la supervision** — répertoire dédié
   `/usr/local/nagios/etc/servers/` activé par `cfg_dir`, `localhost.cfg`
   commenté, contact `telegram-admin` et groupe `telegram-admins`, modèles
   `m1-host` / `m1-service` (24x7, contrôle et nouvel essai toutes les minutes,
   3 essais, notification toutes les 30 minutes, options `d,u,r` et `w,u,c,r`),
   trois hôtes et douze services. Fichiers :
   [`configs/commands-m1.cfg`](configs/commands-m1.cfg),
   [`configs/contacts-m1.cfg`](configs/contacts-m1.cfg),
   [`configs/templates-m1.cfg`](configs/templates-m1.cfg),
   [`configs/hosts-m1.cfg`](configs/hosts-m1.cfg),
   [`configs/services-m1.cfg`](configs/services-m1.cfg) ; déploiement et
   validation : [`scripts/05-deployer-configuration.sh`](scripts/05-deployer-configuration.sh) ;
   captures `20` à `26`.
7. **Tableaux de bord** — après 2 à 3 minutes de contrôles, consultation de la
   vue tactique et du détail des services (états, dernière vérification, numéro
   d’essai, sortie du plugin). Captures `27` et `28`.
8. **Scénarios de test** — état de référence et notification personnalisée
   (scénario 1) ; arrêt puis redémarrage d’Apache (HTTP/HTTPS `CRITICAL`, puis
   `RECOVERY`) ; arrêt puis redémarrage de Bind9 (DNS `CRITICAL`, puis
   `RECOVERY`) ; latence `tc netem delay 300ms` puis `700ms` (PING `WARNING`
   puis `CRITICAL`, puis retour `OK`) ; déconnexion réseau de `pc-w10` (hôte
   `DOWN` et services `CRITICAL`, puis `UP`). Captures `29` à `36` ; contrôle
   global : [`scripts/07-verifier-supervision.sh`](scripts/07-verifier-supervision.sh).

## Résultat prouvé

Le rapport de 37 pages (pagination imprimée 1 à 36, couverture non numérotée)
est publié dans [`document/`](document/) sous ses deux formes : le DOCX source
fourni par l’auteur et l’export PDF ONLYOFFICE 9.3.1.8 qui a servi aux rendus.
Les **37 captures** ci-dessous sont des **rendus fidèles de pages entières du
PDF** à 120 dpi (993 × 1404 px), et non des recréations. Elles reprennent les
copies d’écran imprimées dans le rapport (BotFather avec jeton flouté, interface
Nagios, terminal, journal, messages Telegram). Aucun jeton ni `chat_id` réel
n’est recopié dans les fichiers texte, configurations, scripts ou journaux.

| Capture | Ce que la page documente |
|---|---|
| ![Couverture](screenshots/01-couverture.png) | Page 1 — couverture CFI-CIRAS, Master 1 STN, option Administration et Supervision des Réseaux, Projet de groupe n° 2, auteurs et enseignant |
| ![Introduction et objectifs](screenshots/02-introduction-objectifs.png) | Page 2 — chapitre 1 (contexte, objectifs), début du chapitre 2 et versions figées (VMware 25, Ubuntu 22.04 LTS, Nagios Core 4.5.14, plugins 2.5) |
| ![Plan d’adressage et architecture](screenshots/03-plan-adressage-architecture.png) | Page 3 — § 2.2 plan d’adressage des trois VM et de la passerelle, Figure 1 (architecture, flux 1 à 5), début du tableau des hôtes et services ; le tableau § 2.2 indique 24.04 LTS et pc-win11 (écart) |
| ![Hôtes, services et seuils](screenshots/04-hotes-services-seuils.png) | Page 4 — tableau des contrôles et seuils (WARNING/CRITICAL), § 2.5 méthode sans agent et codes retour 0–3, début du chapitre 3 ; l’étape 2 indique `192.168.100.0` (écart) |
| ![Réseau VMnet9](screenshots/05-reseau-vmnet9.png) | Page 5 — fin de la procédure VMware, Figure 2 : réseau VMnet9 `192.168.99.0/24`, passerelle `.2`, plage DHCP `.128`–`.254` |
| ![Installation de nagios-srv](screenshots/06-installation-nagios-srv.png) | Page 6 — chapitre 4 : nom d’hôte, fuseau `Africa/Brazzaville`, début du Netplan statique `192.168.99.10/24` |
| ![Réseau de nagios-srv](screenshots/07-reseau-nagios-srv.png) | Page 7 — Figure 3 : configuration réseau et accès Internet de `nagios-srv` (passerelle, Internet, `api.telegram.org`), début du chapitre 5 et du Netplan de `srv-linux` |
| ![Services de srv-linux](screenshots/08-services-srv-linux.png) | Page 8 — Netplan `srv-linux` `.20`, installation Apache/SSL/Bind9/SSH, page de test, Figure 4 « Validation de la disponibilité du site » |
| ![Zone DNS m1.lab](screenshots/09-zone-dns-m1-lab.png) | Page 9 — fichier de zone `db.m1.lab` (SOA, NS, A), `named-checkconf`, `named-checkzone`, redémarrage de Bind9 et tests `dig` |
| ![Validation DNS](screenshots/10-validation-dns.png) | Page 10 — Figure 4 « Validation de la zone DNS m1.lab » (même numéro que la figure de la page 8), § 5.2 poste `pc-w10` : IP `.30`, RDP, pare-feu ICMP PowerShell |
| ![Dépendances Nagios Core](screenshots/11-dependances-nagios-core.png) | Page 11 — chapitre 6 : dépendances, téléchargement et compilation de Nagios Core 4.5.14, installation du service et compte web `nagiosadmin` |
| ![Nagios Core actif](screenshots/12-nagios-core-actif.png) | Page 12 — Figures 5 et 6 : service `nagios` actif et version installée `Nagios Core 4.5.14` |
| ![Interface web Nagios](screenshots/13-interface-web-nagios.png) | Page 13 — Figure 7 : interface web `http://192.168.99.10/nagios` ; chapitre 7 : téléchargement et compilation des plugins 2.5 |
| ![Tests des plugins](screenshots/14-tests-plugins.png) | Page 14 — tests manuels `check_http`, `check_http -S`, `check_dns`, `check_tcp` et Figure 8 : sorties OK des plugins avant intégration |
| ![Création du bot Telegram](screenshots/15-creation-bot-telegram.png) | Page 15 — chapitre 8 : création du bot avec BotFather, Figure 9 (captures 10 à 13, jeton flouté) et début de la configuration sécurisée |
| ![Script de notification](screenshots/16-script-notify-telegram.png) | Page 16 — § 8.2 `telegram.conf` en mode 600 et lecture du `chat_id` via `getUpdates` ; début de `notify_telegram.sh` |
| ![Script de notification (suite)](screenshots/17-script-notify-telegram-suite.png) | Page 17 — corps du script : correspondance état → icône/libellé, titre service ou hôte, construction du message Telegram |
| ![Script de notification (fin)](screenshots/18-script-notify-telegram-fin.png) | Page 18 — appel `curl` vers `sendMessage`, contrôle du code HTTP 200 et de `"ok": true`, journalisation ; droits 750 et commande de test manuel |
| ![Test manuel Telegram](screenshots/19-test-manuel-telegram.png) | Page 19 — Figure 10 : message de test reçu sur Telegram ; début du chapitre 9 et organisation des fichiers de configuration |
| ![Organisation de la configuration](screenshots/20-organisation-config-nagios.png) | Page 20 — § 9.1 activation de `cfg_dir=/usr/local/nagios/etc/servers` et commentaire de `localhost.cfg`, § 9.2 relecture des commandes par défaut, début de `commands-m1.cfg` |
| ![Commandes personnalisées](screenshots/21-commandes-personnalisees.png) | Page 21 — fin de `commands-m1.cfg` (commande `m1_check_dns`) et § 9.4 `contacts-m1.cfg` (`telegram-admin`, `telegram-admins`) |
| ![Modèles d’hôte et de service](screenshots/22-modeles-hotes-services.png) | Page 22 — § 9.5 règles de contrôle et de notification, modèle `m1-host` et début de `templates-m1.cfg` |
| ![Déclaration des hôtes](screenshots/23-declaration-hotes.png) | Page 23 — fin de `templates-m1.cfg`, § 9.6 et `hosts-m1.cfg` : `nagios-srv`, `srv-linux`, `pc-w10`, groupe `m1-lab` |
| ![Services de nagios-srv](screenshots/24-services-nagios-srv.png) | Page 24 — `services-m1.cfg` : SSH, interface web HTTP, espace disque racine et charge système de `nagios-srv` |
| ![Services srv-linux et pc-w10](screenshots/25-services-srv-linux-pc.png) | Page 25 — services DNS de `srv-linux` (`m1_check_dns`), PING et RDP 3389 de `pc-w10`, § 9.7 validation et redémarrage |
| ![Validation de la configuration](screenshots/26-validation-configuration-nagios.png) | Page 26 — Figure 11 : validation `nagios -v` (attendu : 0 avertissement, 0 erreur) ; chapitre 10 et vues des tableaux de bord |
| ![Vue tactique](screenshots/27-vue-tactique.png) | Page 27 — Figure 12 : vue tactique (nombre d’hôtes UP, services OK/WARNING/CRITICAL) |
| ![Détail des services](screenshots/28-detail-services.png) | Page 28 — Figure 13 : détail de tous les services supervisés ; chapitre 11 et début du scénario 1 |
| ![État de référence](screenshots/29-etat-reference.png) | Page 29 — scénario 1 : résultat attendu et Figure 14 : état de référence, tous les services OK |
| ![Panne Apache](screenshots/30-panne-apache.png) | Page 30 — scénario 2 : arrêt d’Apache, passage CRITICAL SOFT puis HARD, Figure 15 : détection de la panne HTTP/HTTPS |
| ![Alertes Telegram Apache](screenshots/31-alertes-telegram-apache.png) | Page 31 — Figures 16 et 17 : alertes Telegram CRITICAL pour HTTP et HTTPS, puis notifications de retour à l’état normal |
| ![Journal du scénario Apache](screenshots/32-journal-scenario-apache.png) | Page 32 — Figure 18 : journal Nagios (SOFT → HARD → notification → OK) et début du scénario 3 (arrêt de Bind9) |
| ![Panne DNS](screenshots/33-panne-dns.png) | Page 33 — scénario 3 : résultat attendu et Figure 19 : détection de la panne DNS sur `srv-linux` |
| ![Alertes Telegram DNS](screenshots/34-alertes-telegram-dns.png) | Page 34 — Figure 20 : alerte et retour à la normale du service DNS ; scénario 4 : latence `tc netem` 300 ms puis 700 ms (WARNING puis CRITICAL) |
| ![Indisponibilité de pc-w10](screenshots/35-indisponibilite-pc-w10.png) | Page 35 — scénario 5 : coupure réseau de `pc-w10`, passage DOWN et Figure 23 : détection de l’hôte indisponible (les figures 21 et 22 sont absentes du rapport) |
| ![Notifications pc-w10](screenshots/36-notifications-pc-w10.png) | Page 36 — Figure 24 : notifications d’hôte sur Telegram ; chapitre 12 : résultats, limites et sécurité |
| ![Analyse et conclusion](screenshots/37-analyse-limites-conclusion.png) | Page 37 — améliorations proposées, conclusion et webographie |

Valeurs et constats imprimés dans le rapport (copies d’écran des pages
ci-dessus ; il s’agit de constats documentés, pas de journaux d’exécution
fournis séparément) :

| Élément | Valeur documentée |
|---|---|
| Versions | VMware Workstation `25.0.0.24995812`, Ubuntu Server `22.04 LTS`, Nagios Core `4.5.14`, Nagios Plugins `2.5`, Apache `2.4.52`, Bind9 `9.18.39`, Windows 10 Pro |
| Adressage | `nagios-srv` `.10`, `srv-linux` `.20`, `pc-w10` `.30`, passerelle NAT `.2`, hôte Debian `.1`, DHCP `.128`–`.254`, réseau `192.168.99.0/24` |
| Zone `m1.lab` | SOA `ns1.m1.lab. admin.m1.lab.`, sérial `2026101401`, NS `ns1.m1.lab.`, A `.20` / `.10` / `.30` |
| Contrôles déclarés | 12 services : `nagios-srv` (SSH, HTTP, disque `/`, charge), `srv-linux` (PING, SSH, HTTP, HTTPS, DNS), `pc-w10` (PING, RDP 3389) |
| Seuils | PING WARNING > 100 ms ou perte > 20 %, CRITICAL > 500 ms ou perte > 60 % ; HTTP/HTTPS/DNS WARNING > 1 s, CRITICAL > 3 s ou erreur ; disque < 20 % / < 10 % ; charge 5,0/4,0/3,0 et 10,0/6,0/4,0 |
| Cadence | `check_interval 1`, `retry_interval 1`, `max_check_attempts 3`, `notification_interval 30`, période 24x7 ; délai théorique maximal de détection ~3 minutes |
| Service Nagios | Figures 5 et 6 : service actif, version `Nagios Core 4.5.14` ; Figure 7 : interface web accessible ; Figure 11 : validation de configuration |
| Bot Telegram | `@nagios_m1_g2_bot`, captures BotFather horodatées du 20 octobre 2026 (12:24 à 12:29), jeton flouté |
| Preuve Telegram | Figure 10 : message de test reçu (capture du 20 octobre 2026 vers 12:50) ; captures des scénarios entre 15:04 et 15:37 |
| Scénarios | Apache HTTP/HTTPS `CRITICAL` (« Connection refused ») puis `RECOVERY` ; Bind9 DNS `CRITICAL` puis `RECOVERY` ; PING `WARNING` puis `CRITICAL` puis `OK` ; `pc-w10` `DOWN` puis `UP` |
| Statut de preuve | Copies d’écran et commandes du rapport ; **aucun journal d’exécution horodaté n’est joint**. Les journaux publiés sont des extraits de synthèse du rapport |

Journaux de synthèse (extraits rédigés à partir du rapport, sans secret ni
chemin local) :

- [`logs/01-extrait-reseau-installation.log`](logs/01-extrait-reseau-installation.log) — versions, adressage, Netplan, zone DNS, installation de Nagios Core et des plugins, validation.
- [`logs/02-extrait-bot-telegram-script.log`](logs/02-extrait-bot-telegram-script.log) — BotFather, fichier `telegram.conf`, fonctionnement du script, test manuel et preuve de réception.
- [`logs/03-extrait-scenarios-tests.log`](logs/03-extrait-scenarios-tests.log) — tableaux de bord, cinq scénarios, limites, sécurité et conclusion.

## Problèmes rencontrés

| Problème | Écart constaté dans le rapport | Correctif ou précaution |
|---|---|---|
| Systèmes et poste divergents | Le tableau du § 2.2 indique « Ubuntu Server 24.04 LTS » pour les deux serveurs et « pc-win11 / Windows 11 » ; le § 2.1, les chapitres 4 à 8, la conclusion, les configurations et les captures utilisent Ubuntu Server 22.04 LTS et `pc-w10` sous Windows 10 Pro. Le résultat attendu du scénario 5 parle encore de `pc-win11` | Retenir Ubuntu 22.04 LTS et `pc-w10` (valeurs effectivement configurées et testées) ; corriger le tableau § 2.2 et le texte du scénario 5 avant diffusion |
| Sous-réseau incohérent | Le § 3, étape 2, demande de fixer « Subnet IP = 192.168.100.0 » ; le § 2.2, la Figure 2 et tous les fichiers Netplan utilisent `192.168.99.0/24` | Retenir `192.168.99.0/24` ; vérifier `vmnetcfg` avant de lancer les VM |
| Numérotation des figures | « Figure 4 » désigne à la fois la validation du site web (page 8) et la validation de la zone DNS (page 10) ; après Figure 20, les figures 21 et 22 sont absentes et la numérotation reprend à Figure 23 | Renuméroter les figures et mettre à jour les renvois du texte |
| Format du message Telegram | Le § 8.3 annonce un message « envoyé en texte brut pour éviter tout problème d’interprétation » ; le script transmet `parse_mode=HTML` avec des balises `<b>`, `<pre>`, `<i>` | Choisir un seul mode : soit retirer `parse_mode` et les balises, soit assumer le HTML et échapper les caractères spéciaux de la sortie plugin |
| Libellé attendu du test | Le § 8.4 attend un message « 🔴 NAGIOS PROBLEM » ; le script construit le titre « ALERTE SERVICE », l’état « CRITIQUE » et les champs Hôte / Service / Détails | Aligner la description sur le message réellement produit, ou adapter le script |
| Nom du bot | Le § 8.1 écrit le nom d’utilisateur entre doubles accolades `{{nagios_m1_g2_bot}}` ; la capture BotFather montre `@nagios_m1_g2_bot` | Retirer les accolades dans le texte et consigner le nom réel sans le jeton |
| Jeton visible dans les processus | Le chapitre 12 reconnaît que le jeton figure dans l’URL de l’appel `curl` et reste brièvement visible dans la liste des processus | Le rapport recommande un fichier de configuration `curl` (`-K`) sur un serveur partagé ; conserver `telegram.conf` en 600 et révoquer le jeton via BotFather en cas de fuite |
| Ancienne fiche et portfolio | L’ancienne fiche et le portfolio annonçaient Ubuntu 24.04 et `pc-win11` | Remplacés par la présente fiche fondée sur le rapport ; les valeurs réellement déployées sont Ubuntu 22.04 LTS et `pc-w10` |
| Renvois de section | Le § 2.5 et la conclusion renvoient au « § 12 » alors que le rapport numérote des chapitres 1 à 12 | Harmoniser la numérotation (chapitre 12) |

## Durée et publication

- **Source** : `Rapport_Projet2_Nagios_Telegram_Groupe2.docx`, 27 713 116 octets,
  SHA-256 `f784beaa433a8e6032caa9d64ff2b0475748689d8b30eac06358cbf564b1fb38`,
  créé le 14 octobre 2026, modifié le 23 octobre 2026, titre « Projet 2 –
  Supervision avec Nagios Core et Telegram », auteur « Groupe 2 – M1 ASR » ;
  copie publiée dans
  [`document/Rapport_Projet2_Nagios_Telegram_Groupe2.docx`](document/Rapport_Projet2_Nagios_Telegram_Groupe2.docx).
- **Export PDF de rendu** : `Rapport_Projet2_Nagios_Telegram_Groupe2.pdf`,
  9 338 575 octets, SHA-256
  `42b6f377931d324e9f37f7a7644e21c780c279268a0e68f3b66d71d3578869b5`,
  37 pages, ONLYOFFICE 9.3.1.8, créé le 20 octobre 2026 17:50:53 WAT, modifié
  le 6 novembre 2026 19:39:44 WAT ; texte identique au DOCX hors en-têtes et
  pieds de page répétés ; copie publiée dans
  [`document/Rapport_Projet2_Nagios_Telegram_Groupe2.pdf`](document/Rapport_Projet2_Nagios_Telegram_Groupe2.pdf).
  Les copies d’écran internes portent des dates du 20 octobre 2026 (BotFather
  12:24–12:29, test manuel vers 12:50, scénarios 15:04–15:37).
- **Durée d’exécution** : non renseignée dans le rapport ; aucune durée globale
  n’est avancée. Seul le délai théorique maximal de détection est documenté
  (~3 minutes = 3 essais à 1 minute). La refonte de cette fiche (extraction des
  configurations, scripts, journaux, 37 rendus de pages et schéma) a été
  réalisée le 23 décembre 2026.
- **Publication** : fiche publiée le 22 décembre 2026 dans `sysadmin-lab`,
  catégorie *Projets personnels & académiques* (`21-projets-personnels`), puis
  refondue le 23 décembre 2026 sur la base du rapport d’équipe fourni.
- **Auteur de la fiche** : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou) ;
  le projet source est un travail de groupe à quatre auteurs cités ci-dessus,
  encadré par M. Martial PANGUI.
- **Suite possible** : ajouter les dépendances entre hôtes et services pour
  réduire le bruit, NRPE/NCPA pour les métriques internes, PNP4Nagios ou
  NagiosGraph pour l’historique, HTTPS sur l’interface web, une seconde voie de
  notification et une configuration versionnée dans Git.
