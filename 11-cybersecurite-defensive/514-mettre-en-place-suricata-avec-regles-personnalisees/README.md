# Mettre en place Suricata avec règles personnalisées

## Objectif

Installer un détecteur d'intrusion réseau (IDS) Suricata sur `lab-linux-02` et
lui écrire cinq règles maison qui surveillent le serveur web et SSH de cette
machine. Le projet ne s'arrête pas à « le service démarre » : il montre le
trafic légitime **sans aucune alerte**, puis déclenche chaque règle avec de
vraies requêtes émises depuis `lab-linux-01`, et retrouve la trace des paquets
dans le pcap et dans `eve.json`.

Les règles couvrent des motifs classiques d'attaque web et réseau : ping de
reconnaissance, lecture de `/.env`, scanner Nikto, dépôt Git exposé et
tentatives SSH répétées.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | VMware Workstation 17, réseau `vmnet8` 192.168.99.0/24 |
| Capteur IDS | `lab-linux-02` — Ubuntu 22.04.5 LTS, 192.168.99.12, interface `ens33` |
| Source du trafic de test | `lab-linux-01` — 192.168.99.11, Ubuntu 22.04.5 |
| Autre VM du parc | `lab-linux-03` — 192.168.99.13 (hors test d'alerte) |
| Logiciel | Suricata 1:6.0.4-3, `jq` 1.6, `tcpdump` (déjà présent) |
| Mode | IDS, capture AF_PACKET sur `ens33`, 2 threads |
| Services surveillés | Apache 2.4 sur :80 et OpenSSH sur :22 (déjà en place sur `lab-linux-02`) |
| Règles | 5 règles locales SID 1000001 à 1000005 dans `/etc/suricata/rules/local.rules` |
| Sorties | `/var/log/suricata/eve.json`, `fast.log`, `log.pcap.*`, `stats.log` |
| Accès | SSH par clé (`test`, sudo), scripts lancés depuis le poste d'administration |

## Architecture

![Architecture du capteur Suricata](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg).

Suricata écoute en AF_PACKET sur `ens33` et applique les règles au trafic
destiné à `192.168.99.12`. `lab-linux-01` joue le rôle de source : trafic
légitime d'abord, puis trafic suspect. Les alertes sont écrites en JSON
structure (`eve.json`), en ligne courte (`fast.log`), et les paquets correspondants
restent disponibles dans la capture pcap.

## Étapes clés

1. **État initial** sur les trois VM : Suricata absent, aucun paquet installé,
   Apache et SSH déjà en écoute sur `lab-linux-02`
   ([`scripts/01-etat-initial.sh`](scripts/01-etat-initial.sh),
   [journal 01](logs/01-etat-initial-lab-linux-01.log),
   [journal 02](logs/01-etat-initial-lab-linux-02.log),
   [journal 03](logs/01-etat-initial-lab-linux-03.log)).
2. **Installation** de `suricata` et `jq` sur `lab-linux-02`, avec réessai si
   le verrou dpkg est tenu par `unattended-upgrades`
   ([`scripts/02-installer-suricata.sh`](scripts/02-installer-suricata.sh),
   [journal 02](logs/02-installation-suricata.log)).
3. **Règles et configuration** : dépôt de `local.rules`, adaptation de
   `suricata.yaml` (HOME_NET, interface `ens33`, `local.rules` seul, `pcap-log`
   actif), validation `suricata -T -v`, démarrage du service
   ([`configs/local.rules`](configs/local.rules),
   [`scripts/03-configurer-suricata.sh`](scripts/03-configurer-suricata.sh),
   [journal 03](logs/03-configuration-suricata.log)).
4. **Test des règles** : remise à zéro des journaux (archivés), deux requêtes
   légitimes, puis ping, `/.env`, User-Agent Nikto, `/.git/config` et 7
   connexions SSH en moins de 10 s depuis `lab-linux-01`
   ([`scripts/04-tester-regles.sh`](scripts/04-tester-regles.sh),
   [journal 04](logs/04-test-regles.log)).
5. **Synthèse des alertes** : comptage par règle, dernier événement de chaque
   règle, types d'événements, statistiques moteur, `fast.log`
   ([`scripts/05-verifier-alertes.sh`](scripts/05-verifier-alertes.sh),
   [journal 05](logs/05-verification-alertes.log)).
6. **Vérification finale** : service, version, configuration active,
   compteurs sans perte, lecture des paquets de test dans le pcap
   ([`scripts/06-verification-finale.sh`](scripts/06-verification-finale.sh),
   [journal 06](logs/06-verification-finale.log)).

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![service](screenshots/01-suricata-actif.png) | Suricata 6.0.4 actif sur `lab-linux-02`, `ens33` en 192.168.99.12/24, HOME_NET `192.168.99.0/24`, interface et `local.rules` actifs, fichiers de sortie créés |
| ![règles](screenshots/02-regles-personnalisees.png) | Les 5 règles locales chargées avec SID, classification et conditions |
| ![fast.log](screenshots/03-alertes-fast-log.png) | Les 7 alertes de la campagne de test : 3 ping, 1 `/.env`, 1 Nikto, 1 `.git/config`, 1 SSH répété, avec priorité et flux |
| ![eve.json](screenshots/04-alertes-eve-json.png) | Les mêmes alertes en JSON structuré (horodatage, SID, priorité, source → destination) et la diversité des événements journalisés |
| ![pcap](screenshots/05-capture-pcap.png) | Compteurs : 5 378 paquets noyau, **0 perte**, 7 alertes ; les requêtes ICMP et les SYN SSH du test sont relus dans le pcap |
| ![config](screenshots/06-controle-configuration.png) | `suricata -T -v` : 5 règles chargées, 0 échec, 0 avertissement ; diff exact avec la configuration d'origine |

**Mesures relevées (campagne du 17/12/2026 à 15:42)**

| Trafic | Attendu | Observé |
|---|---|---|
| 2 GET légitimes (`/` et `/index.html`) | 0 alerte | **0 alerte** |
| `ping -c 3` vers .12 | 3 alertes SID 1000001 | 3 alertes |
| `GET /.env` (404) | 1 alerte SID 1000002 | 1 alerte |
| `GET /` avec `User-Agent: Nikto/2.5.0` | 1 alerte SID 1000003 | 1 alerte |
| `GET /.git/config` (404) | 1 alerte SID 1000005 | 1 alerte |
| 7 SYN vers .12:22 en < 10 s | 1 alerte SID 1000004 (seuil 5/10 s) | 1 alerte |
| Total | 7 alertes | **7 alertes** |
| Pertes noyau | 0 | **0** (`kernel_drops: 0`) |

Les règles ciblent explicitement `192.168.99.12` : le bruit de fond du parc
(par exemple les pings de `keepalived` de `.12` vers `.11`, autre projet) ne
déclenche pas ces règles. La règle SSH exclut le poste d'administration
`192.168.99.1` pour ne pas alerter sur les scripts eux-mêmes.

Journaux détaillés :

- [État initial — lab-linux-01](logs/01-etat-initial-lab-linux-01.log), [02](logs/01-etat-initial-lab-linux-02.log), [03](logs/01-etat-initial-lab-linux-03.log)
- [Installation de Suricata](logs/02-installation-suricata.log)
- [Configuration et règles](logs/03-configuration-suricata.log)
- [Campagne de test](logs/04-test-regles.log)
- [Synthèse des alertes](logs/05-verification-alertes.log)
- [Vérification finale](logs/06-verification-finale.log)

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| Installation impossible pendant plusieurs minutes : `Could not get lock /var/lib/dpkg/lock-frontend` | `unattended-upgrades` mis en route au démarrage des VM tenait le verrou | Boucle de 15 essais espacés de 20 s dans le script d'installation ; le paquet s'installe dès que le verrou est libéré |
| Première version des règles trop large (`-> $HOME_NET`) : alertes ICMP parasites | `keepalived` sur `.12` pingue `.11` toutes les secondes par rafales ; le capteur voit son propre trafic sortant | Ciblage explicite de `192.168.99.12` dans les 5 règles |
| La règle SSH aurait pu alerter sur les connexions SSH du poste d'admin | Chaque appel de script ouvre une session SSH vers `.12` | Exclusion de la source `192.168.99.1` dans la règle 1000004 |
| Avertissement `SC_WARN_POOR_RULE: SYN-only ... w/o direction specified` | Règle avec `flags:S` sans direction de flux | Ajout de `flow:to_server,not_established` ; `suricata -T` charge alors sans avertissement |
| `pcap-log` écrivait dans `log.pcap.<epoch>` et non `pcap/suricata.pcap` | Comportement de Suricata 6 (rotation horodatée) | Scripts adaptés pour lire le fichier le plus récent via `ls -t log.pcap*` |

## Durée et publication

- Durée : environ 45 minutes (démarrage des VM, attente du verrou dpkg,
  configuration, test, captures et schéma).
- Date de publication : 17 décembre 2026.
- Auteur : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- Suite possible : compléter avec le jeu de règles ET Open via
  `suricata-update`, activer EVE JSON vers Wazuh/Graylog (SIEM déjà en place ou à
  brancher), et passer Suricata en mode IPS (NFQUEUE) sur un VLAN dédié.
