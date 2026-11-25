# Sauvegarde et restauration centralisées avec Bacula et NAS OpenMediaVault

## Objectif

Mettre en place une **chaîne de sauvegarde et de restauration centralisée** en
laboratoire virtualisé : **Bacula** (Director, Storage Daemon, File Daemon et
console) sauvegarde les données d'un serveur client vers un **NAS
OpenMediaVault** monté en NFS sur le serveur Bacula, puis le projet prouve que
la **sauvegarde Full/Incrémentale** et la **restauration sélective** d'un
fichier fonctionnent réellement.

La fiche s'appuie sur le mémoire **LP-ASR 2025-2026** « Mise en place d'un
système de sauvegarde et de restauration des fichiers via Bacula dans un NAS à
l'ESGAE » (**73 pages**, 2 570 231 octets, SHA-256
`039a5a3987e00217061c0910e2ae650290ce1079aec75a214199bd64c26cd211`). Le PDF
source **n'est pas publié** : il contient les noms des auteurs en pied de page,
des dédicaces et remerciements nominatifs, un tableau d'intervenants nominatif,
des mots de passe en clair dans le texte et dans cinq figures, ainsi que des UUID
de disques locaux. Une **version anonymisée du mémoire** est publiée dans
[`document/rapport-bacula-nas-anonymise.pdf`](document/rapport-bacula-nas-anonymise.pdf)
(73 pages, 2 834 566 octets, SHA-256
`5bb2b6078eaf5f87351378df89102a141c5d8e75ad0e4853bcfb246fbc40b5bd`), accompagnée
de **32 captures assainies**, **9 configurations**, **4 scripts**, **3 extraits
de synthèse** et d'un schéma original.

## Environnement

| Élément | Détail |
|---|---|
| Source | Mémoire LP-ASR 2025-2026, 73 pages, 2 570 231 octets, SHA-256 `039a5a3987e00217061c0910e2ae650290ce1079aec75a214199bd64c26cd211` ; PDF source non publié, version anonymisée dans `document/` |
| Cadre | Mémoire de licence professionnelle ; noms des auteurs, dédicaces, remerciements et intervenants retirés |
| Hyperviseur | VMware Workstation, réseau NAT VMnet4 `192.168.20.0/24`, passerelle `192.168.20.2`, DNS `8.8.8.8` |
| `bacula-srv` | Ubuntu Server 22.04 LTS — 2 vCPU, 3 Go, 50 Go — `192.168.20.10` : Director (9101), Storage Daemon (9103), File Daemon local (9102), `bconsole`, MariaDB 10.11.14 |
| `nas-srv` | OpenMediaVault — 2 vCPU, 4 Go, disques 20 Go + 100 Go (`/dev/sdb`) — `192.168.20.20` : ext4 label `bacula-data`, dossier partagé `bacula-backup`, export NFS réservé à `192.168.20.10` |
| `client-srv` | Ubuntu Server 22.04 LTS — 2 vCPU, 3 Go, 50 Go — `192.168.20.30` : File Daemon `client-server-fd` (9102) |
| Logiciels | Bacula 9.6 Community (Director, Storage, File, Console), MariaDB 10.11.14, OpenMediaVault, `nfs-common`, UFW |
| Réseau et ports | TCP 9101 (Director), 9102 (File Daemon), 9103 (Storage Daemon), NFS 2049 ; UFW sur `client-srv` : 9102 autorisé depuis `192.168.20.10` |
| Secrets | Mots de passe Director/Storage/File/console et base MariaDB, mot de passe par défaut OMV : **masqués dans le PDF anonymisé et les captures**, variables d'environnement dans `configs/` et `scripts/` |
| Livrables publiés | `README.md`, `rapport/audit.md` (10 fiches), PDF anonymisé, 32 captures, 9 configurations, 4 scripts, 3 extraits de synthèse, schéma SVG + PNG 1440 × 1000 |

## Architecture

![Architecture de la sauvegarde Bacula vers le NAS OpenMediaVault : bacula-srv 192.168.20.10, nas-srv 192.168.20.20 en NFS, client-srv 192.168.20.30](schemas/architecture.png)

Source vectorielle : [`schemas/architecture.svg`](schemas/architecture.svg).
Configurations : [`configs/`](configs/) · scripts : [`scripts/`](scripts/) ·
extraits de synthèse : [`logs/`](logs/) · mémoire anonymisé :
[`document/rapport-bacula-nas-anonymise.pdf`](document/rapport-bacula-nas-anonymise.pdf).

```
Réseau NAT VMware 192.168.20.0/24 (VMnet4)

┌───────────────────────────────┐        NFS (2049)        ┌──────────────────────────────┐
│ bacula-srv — 192.168.20.10    │◄────────────────────────►│ nas-srv — 192.168.20.20      │
│ Ubuntu Server 22.04           │  /mnt/nas-backups        │ OpenMediaVault               │
│ Director (9101)               │  /export/backups         │ /dev/sdb ext4 bacula-data    │
│ Storage Daemon (9103)         │                          │ partage bacula-backup        │
│ File Daemon local (9102)      │                          │ client NFS : 192.168.20.10   │
│ bconsole · MariaDB 10.11.14   │                          └──────────────────────────────┘
└───────────────┬───────────────┘
                │ TCP 9102 — sauvegarde / restauration
                ▼
┌───────────────────────────────┐
│ client-srv — 192.168.20.30    │
│ Ubuntu Server 22.04           │
│ File Daemon client-server-fd  │
│ FileSet : /srv/data, /etc, /home │
└───────────────────────────────┘
```

- **Trois rôles séparés** : `bacula-srv` orchestre et stocke, `nas-srv` porte le
  stockage NFS, `client-srv` expose les données à sauvegarder via son File
  Daemon. Le Director et le Storage Daemon partagent la même VM `bacula-srv`.
- **Stockage sur le NAS** : le disque de 100 Go `/dev/sdb` est formaté en ext4
  avec le label `bacula-data` ; le dossier partagé `bacula-backup` est exporté
  en NFS (`rw,sync,no_subtree_check,no_root_squash`) uniquement vers
  `192.168.20.10`. Sur `bacula-srv`, il est monté en `/mnt/nas-backups` et le
  Storage Daemon écrit dans `/mnt/nas-backups` (`Device NAS-Device`).
- **Catalogue** : base MariaDB `bacula`, utilisateur `bacula@localhost` ; le
  Director s'y connecte et sauvegarde aussi son propre catalogue
  (`FS-Catalog`, `/var/lib/bacula`) après chaque cycle.
- **Schéma** : [`schemas/architecture.svg`](schemas/architecture.svg) et
  [`schemas/architecture.png`](schemas/architecture.png) (1440 × 1000), thème
  bleu nuit / cyan / vert émeraude, sans aucun nom de personne ni secret.

## Étapes clés

1. **Installation des VM** — trois machines sous VMware Workstation :
   `bacula-srv` et `client-srv` (Ubuntu Server 22.04, 2 vCPU, 3 Go, 50 Go),
   `nas-srv` (OpenMediaVault, 2 vCPU, 4 Go, disques 20 Go + 100 Go), toutes sur
   le réseau NAT VMnet4. La figure 6 du mémoire, trop petite (194 × 142 px),
   est écartée des captures publiées.
2. **Adressage statique** — `192.168.20.10/24` pour `bacula-srv` via Netplan
   (`/etc/netplan/00-installer-config.yaml`, interface `ens33`, passerelle
   `192.168.20.2`, DNS `8.8.8.8`), `192.168.20.20/24` pour le NAS dans
   l'interface web OMV, `192.168.20.30/24` pour `client-srv`. Fichier
   [`configs/netplan-bacula-server.yaml`](configs/netplan-bacula-server.yaml) ;
   tests de connectivité par `ping`. Captures 03 à 05.
3. **NAS OpenMediaVault** — détection de `/dev/sdb` (100 Go), création du
   système de fichiers ext4 label `bacula-data` et montage, création du dossier
   partagé `bacula-backup`, activation du serveur NFS et export vers
   `192.168.20.10` uniquement. Captures 07 à 09 ; fichier
   [`configs/openmediavault-nas.md`](configs/openmediavault-nas.md).
4. **Montage NFS sur bacula-srv** — installation de `nfs-common`, test de
   montage et d'écriture (`/mnt/test-nas`), puis montage permanent dans
   `/etc/fstab` sur `/mnt/nas-backups`. La capture 19 montre
   `192.168.20.20:/export/backups` (98 Go, 183 Mo utilisés) ; le texte du mémoire
   cite aussi le chemin interne OMV
   `/srv/dev-disk-by-label-bacula-data/backups` (écart documenté). Fichier
   [`configs/fstab-montage-nfs.fstab`](configs/fstab-montage-nfs.fstab) ; script
   [`scripts/03-monter-nas-nfs.sh`](scripts/03-monter-nas-nfs.sh).
5. **Base MariaDB** — installation de `mariadb-server` et `mariadb-client`,
   `mysql_secure_installation`, création de la base `bacula` (`utf8mb4`) et de
   l'utilisateur `bacula@localhost`, puis vérification par
   `SHOW DATABASES;` et `SELECT User, Host FROM mysql.user`. Les mots de passe
   (root MariaDB et utilisateur `bacula`) sont masqués ; scripts
   [`scripts/01-preparer-bacula-server.sh`](scripts/01-preparer-bacula-server.sh)
   et
   [`scripts/02-initialiser-base-bacula.sh`](scripts/02-initialiser-base-bacula.sh) ;
   capture 11.
6. **Installation de Bacula** — `bacula-director-mysql`, `bacula-storage`,
   `bacula-console`, `bacula-client` ; assistant `dbconfig-common` (base
   configurée pour le Director) ; initialisation du schéma par les scripts
   `create_mysql_database`, `make_mysql_tables` et `grant_mysql_privileges` ;
   services `bacula-director`, `bacula-sd` et `bacula-fd` actifs et `enabled`
   depuis le 27 juin 2026. Captures 10 et 12 à 14.
7. **Configuration Bacula** — `bacula-dir.conf` (Director, catalogue, Storage
   `nas-storage`, clients `bacula-server-fd` et `client-server-fd`, FileSets
   `FS-ClientData` et `FS-Catalog`, planification `WeeklyCycle`, pools `Full` /
   `Incremental` / `Scratch`, jobs de sauvegarde, de restauration et de
   catalogue, console `bacula-mon`), `bacula-sd.conf` (`NAS-Device` sur
   `/mnt/nas-backups`), `bacula-fd.conf` sur les deux serveurs, `bconsole.conf`.
   Secrets en variables `${...}`. Captures 15 à 18 et 20 ; fichiers
   [`configs/bacula-dir.conf`](configs/bacula-dir.conf),
   [`configs/bacula-sd.conf`](configs/bacula-sd.conf),
   [`configs/bacula-fd-serveur.conf`](configs/bacula-fd-serveur.conf),
   [`configs/bacula-fd-client.conf`](configs/bacula-fd-client.conf) et
   [`configs/bconsole.conf`](configs/bconsole.conf) ; script
   [`scripts/04-verifier-services-bacula.sh`](scripts/04-verifier-services-bacula.sh).
8. **Politique de sauvegarde** — `WeeklyCycle` : Full le dimanche à 02:00 et
   Incrémental du lundi au samedi à 02:00 ; sauvegarde du catalogue le dimanche
   à 02:10 (`WeeklyCycleAfterBackup`). Pools : `Full` (rétention 30 jours,
   5 Go/volume, 10 volumes max, préfixe `Full-`) et `Incremental` (rétention
   14 jours, 2 Go/volume, 20 volumes max, préfixe `Incr-`), `Scratch` pour les
   volumes de travail. Rétention client : 60 jours pour les fichiers, 6 mois
   pour les jobs, `AutoPrune = yes`.
9. **Client `client-srv`** — installation de `bacula-client`, configuration du
   File Daemon `client-server-fd` (`192.168.20.30`), redémarrage et activation,
   ouverture UFW TCP 9102 depuis `192.168.20.10` uniquement. Capture 20 ;
   fichier [`configs/bacula-fd-client.conf`](configs/bacula-fd-client.conf) et
   [`configs/ports-pare-feu.md`](configs/ports-pare-feu.md).
10. **Tests de sauvegarde** — `status client=client-server-fd` (Director vers
    client), `status dir`, `status storage=nas-storage`, puis
    `run job=Backup-client-server level=Full` : job terminé avec « Backup OK »,
    visible dans `list jobs`. Captures 21 à 26 ; extrait
    [`logs/02-extrait-configuration-tests.log`](logs/02-extrait-configuration-tests.log).
11. **Restauration sélective** — `restore` → sauvegarde la plus récente →
    `client-server-fd` → `cd srv/data/documents` → `mark rapport-1.txt` →
    `done` → `yes` : « Restore OK ». Les procédures de restauration d'un dossier
    (`markdir photos`, `Where` déplaçable vers `/tmp/restore-photos`) et de
    restauration complète (`mark *`, `Where=/`, `Replace=Always` ou dossier
    temporaire) sont documentées dans le mémoire. Captures 27 à 30.
12. **Évaluation et planning** — cinq phases (analyse, conception, mise en œuvre
    de l'infrastructure virtuelle, déploiement Bacula, essais et validation) ;
    planning Microsoft Project du **06/02/2026 au 07/07/2026** ; estimation des
    charges : serveur HP ProLiant ML30 G10 à 960 000 FCFA et main-d'œuvre
    900 000 FCFA (2 personnes × 15 jours). Captures 31 et 32 ; extrait
    [`logs/03-extrait-evaluation-limites.log`](logs/03-extrait-evaluation-limites.log).

## Résultat prouvé

Le mémoire contient 32 figures et 2 captures de planning (Microsoft Project et
diagramme de Gantt). La figure 6 (VM, 194 × 142 px) est écartée ; les figures 20
et 21 sont assemblées en une capture ; les 30 autres figures et les 2 captures
de planning donnent **32 captures réelles** publiées dans `screenshots/`, toutes
≥ 800 × 400 px (largeur 1400 px). Les secrets visibles sur les figures 16, 17,
18, 19 et 22 et les UUID des disques locaux de la figure 21 ont été masqués sur
fond opaque et vérifiés visuellement. Le PDF source n'est pas diffusé ; sa
version anonymisée est publiée dans `document/`.

**Preuves de services et de configuration :**

| Élément | Capture | Constat visible |
|---|---|---|
| Serveur équipé | 01 à 05 | Contexte et architecture réseau de l'ESGAE, organigrammes par acronymes, architecture Bacula + NAS |
| Interface OMV | 06 | Page de connexion OpenMediaVault sur `http://192.168.20.20` |
| Disques OMV | 07 | `/dev/sdb` détecté (100 Go) dans l'interface OMV |
| Système de fichiers | 08 | Création/montage du système de fichiers ext4 du NAS |
| Partage NFS | 09 | Dossier partagé `bacula-backup` exporté en NFS vers `192.168.20.10` |
| MariaDB | 10, 11 | `mariadb.service` actif depuis le 27/06/2026 07:41:01 UTC ; bases `bacula`, `mysql`, `information_schema`, `performance_schema`, `sys` ; utilisateur `bacula@localhost` |
| Services Bacula | 12 à 14 | `bacula-director` (27/06/2026 07:42:53 UTC), `bacula-sd` (07:40:58 UTC) et `bacula-fd` (07:40:57 UTC) actifs et `enabled` |
| Configuration Director | 15 | `bacula-dir.conf` : `DIRport = 9101`, `Catalog MyCatalog`, `dbname = bacula`, `dbuser = bacula`, `dbaddress = localhost` ; `Password` et `dbpassword` remplacés par `[masqué]` |
| Configuration Storage | 16 | `bacula-sd.conf` : `SDport = 9103`, `Archive Device = /mnt/nas-backups`, `Media Type = File` ; mots de passe `[masqué]` |
| Configuration File Daemons | 17, 20 | `bacula-fd.conf` du serveur (`bacula-server-fd`, `192.168.20.10`) et du client (`client-server-fd`, `192.168.20.30`) ; mots de passe `[masqué]` |
| Configuration console | 18 | `bconsole.conf` : `DIRport = 9101`, `address = 192.168.20.10` ; mot de passe `[masqué]` |
| Montage NFS | 19 | `df -h /mnt/nas-backups` : `192.168.20.20:/export/backups` 98G, 183M utilisés ; ligne `/etc/fstab` avec `rw,sync,hard,intr,timeo=14,_netdev` ; UUID masqués |
| Connectivité Bacula | 21 à 23 | Director → client `client-server-fd`, `status dir`, connexion du Storage Daemon au NAS |
| Sauvegarde | 24 à 26 | Lancement de `run job=Backup-client-server level=Full`, message de sauvegarde réussie, `list jobs` avec le job terminé |
| Restauration | 27 à 30 | Sélection du job/client, marquage de `rapport-1.txt`, paramètres du job `RestoreFiles` (`Where = /`), message « Restore OK » |
| Planification | 31, 32 | Microsoft Project et diagramme de Gantt du 06/02/2026 au 07/07/2026 |

**Captures publiées (32) :**

| Capture (fichier) | Figure source | Ce qu'elle montre |
|---|---|---|
| ![Missions de l'ESGAE](screenshots/01-missions-esgae.png)<br>`01-missions-esgae.png` | Figure 1 | Missions, objectifs et valeurs de l'ESGAE |
| ![Organigramme de l'ESGAE](screenshots/02-organigramme-esgae.png)<br>`02-organigramme-esgae.png` | Figure 2 | Organigramme général de l'ESGAE (acronymes de fonctions, sans nom de personne) |
| ![Architecture réseau de l'ESGAE](screenshots/03-architecture-reseau-esgae.png)<br>`03-architecture-reseau-esgae.png` | Figure 3 | Architecture réseau de l'ESGAE |
| ![Organigramme du personnel informatique](screenshots/04-organigramme-personnel-informatique.png)<br>`04-organigramme-personnel-informatique.png` | Figure 4 | Organigramme du personnel informatique (acronymes) |
| ![Architecture de la solution Bacula + NAS](screenshots/05-architecture-solution-bacula-nas.png)<br>`05-architecture-solution-bacula-nas.png` | Figure 5 | Architecture de la solution : Bacula, NAS et client |
| ![Interface web OpenMediaVault](screenshots/06-interface-web-openmediavault.png)<br>`06-interface-web-openmediavault.png` | Figure 7 | Interface web OpenMediaVault (`192.168.20.20`) |
| ![Disques détectés dans OMV](screenshots/07-omv-disques-detectes.png)<br>`07-omv-disques-detectes.png` | Figure 8 | OMV : `/dev/sdb` (100 Go) détecté |
| ![Système de fichiers ext4 OMV](screenshots/08-omv-systeme-fichiers-ext4.png)<br>`08-omv-systeme-fichiers-ext4.png` | Figure 9 | OMV : création et montage du système de fichiers ext4 |
| ![Dossier partagé NFS OMV](screenshots/09-omv-dossier-partage-nfs.png)<br>`09-omv-dossier-partage-nfs.png` | Figure 10 | OMV : dossier partagé `bacula-backup` et service NFS client `192.168.20.10` |
| ![Service MariaDB actif](screenshots/10-service-mariadb-actif.png)<br>`10-service-mariadb-actif.png` | Figure 11 | `mariadb.service` actif (MariaDB 10.11.14) |
| ![Base et utilisateur Bacula](screenshots/11-base-utilisateur-bacula.png)<br>`11-base-utilisateur-bacula.png` | Figure 12 | `SHOW DATABASES;` et `SELECT User, Host` : base `bacula`, utilisateur `bacula@localhost` |
| ![Service bacula-director actif](screenshots/12-service-bacula-director.png)<br>`12-service-bacula-director.png` | Figure 13 | `bacula-director.service` actif |
| ![Service bacula-sd actif](screenshots/13-service-bacula-sd.png)<br>`13-service-bacula-sd.png` | Figure 14 | `bacula-sd.service` actif |
| ![Service bacula-fd actif](screenshots/14-service-bacula-fd.png)<br>`14-service-bacula-fd.png` | Figure 15 | `bacula-fd.service` actif |
| ![Configuration bacula-dir.conf](screenshots/15-configuration-bacula-dir.png)<br>`15-configuration-bacula-dir.png` | Figure 16 | `bacula-dir.conf` ; mots de passe `[masqué]` |
| ![Configuration bacula-sd.conf](screenshots/16-configuration-bacula-sd.png)<br>`16-configuration-bacula-sd.png` | Figure 17 | `bacula-sd.conf` ; mots de passe `[masqué]` |
| ![Configuration bacula-fd.conf serveur](screenshots/17-configuration-bacula-fd-serveur.png)<br>`17-configuration-bacula-fd-serveur.png` | Figure 18 | `bacula-fd.conf` sur `bacula-srv` ; mots de passe `[masqué]` |
| ![Configuration bconsole.conf](screenshots/18-configuration-bconsole.png)<br>`18-configuration-bconsole.png` | Figure 19 | `bconsole.conf` ; mot de passe `[masqué]` |
| ![Montage NFS du NAS](screenshots/19-montage-nas-df-et-fstab.png)<br>`19-montage-nas-df-et-fstab.png` | Figures 20 + 21 (composite) | `df -h` et `/etc/fstab` ; UUID masqués |
| ![Configuration bacula-fd.conf client](screenshots/20-configuration-bacula-fd-client.png)<br>`20-configuration-bacula-fd-client.png` | Figure 22 | `bacula-fd.conf` sur `client-srv` ; mots de passe `[masqué]` |
| ![Test de connectivité Director vers Client](screenshots/21-test-connectivite-director-client.png)<br>`21-test-connectivite-director-client.png` | Figure 23 | `status client=client-server-fd` : connexion réussie |
| ![État du Director](screenshots/22-etat-director.png)<br>`22-etat-director.png` | Figure 24 | `status dir` dans `bconsole` |
| ![Connexion du Storage Daemon au NAS](screenshots/23-test-connexion-storage-nas.png)<br>`23-test-connexion-storage-nas.png` | Figure 25 | `status storage=nas-storage` : connexion au NAS |
| ![Lancement de la sauvegarde](screenshots/24-lancement-sauvegarde.png)<br>`24-lancement-sauvegarde.png` | Figure 26 | `run job=Backup-client-server level=Full` |
| ![Sauvegarde réussie](screenshots/25-sauvegarde-reussie.png)<br>`25-sauvegarde-reussie.png` | Figure 27 | Message de sauvegarde réussie |
| ![Liste des jobs exécutés](screenshots/26-liste-jobs-executes.png)<br>`26-liste-jobs-executes.png` | Figure 28 | `list jobs` : job de sauvegarde terminé |
| ![Restauration : sélection du job](screenshots/27-restauration-selection-fichier.png)<br>`27-restauration-selection-fichier.png` | Figure 29 | `restore` : sélection du job et du client |
| ![Restauration : marquage du fichier](screenshots/28-restauration-configuration-job.png)<br>`28-restauration-configuration-job.png` | Figure 30 | Sélection de `rapport-1.txt` et paramètres `RestoreFiles` |
| ![Restauration : destination](screenshots/29-restauration-modification-destination.png)<br>`29-restauration-modification-destination.png` | Figure 31 | Paramètres de restauration (`Where`, `Replace`) |
| ![Restauration réussie](screenshots/30-restauration-ok.png)<br>`30-restauration-ok.png` | Figure 32 | Message « Restore OK » |
| ![Planification Microsoft Project](screenshots/31-planification-ms-project.png)<br>`31-planification-ms-project.png` | p. 68 (planning) | Planning des tâches Microsoft Project, 06/02/2026 → 07/07/2026 |
| ![Diagramme de Gantt](screenshots/32-diagramme-gantt.png)<br>`32-diagramme-gantt.png` | p. 68 (Gantt) | Diagramme de Gantt du projet |

**Documents et ressources :**

- Mémoire anonymisé : [`document/rapport-bacula-nas-anonymise.pdf`](document/rapport-bacula-nas-anonymise.pdf)
  (73 pages ; noms, dédicaces, remerciements, tableau des intervenants et
  secrets retirés ; figures 16, 17, 18, 19, 21 et 22 remplacées par leurs
  versions assainies).
- Rapport d'audit détaillé : [`rapport/audit.md`](rapport/audit.md).
- Configurations : [`configs/`](configs/) (9 fichiers).
- Scripts : [`scripts/`](scripts/) (4 scripts bash vérifiés par `bash -n`).
- Extraits de synthèse : [`logs/01-extrait-installation-configuration.log`](logs/01-extrait-installation-configuration.log),
  [`logs/02-extrait-configuration-tests.log`](logs/02-extrait-configuration-tests.log),
  [`logs/03-extrait-evaluation-limites.log`](logs/03-extrait-evaluation-limites.log).
- Provenance : [`logs/00-source.txt`](logs/00-source.txt).

**Limites et hors périmètre prouvé :**

- Aucune capture de la restauration d'un dossier complet ni de la restauration
  complète du client : seules les procédures sont décrites dans le mémoire ;
  la preuve visuelle publiée porte sur la restauration sélective du fichier
  `rapport-1.txt` (captures 27 à 30).
- Les volumes et les jobs incrémentaux ne sont pas photographiés en détail :
  `list jobs` montre le job de sauvegarde et la planification Full/Incrémentale
  est définie dans les fichiers de configuration.
- Le chiffrement des sauvegardes, la haute disponibilité et un plan de reprise
  externalisé ne sont pas traités ; le laboratoire est mono-site en NAT VMware.

## Problèmes rencontrés

| Problème / constat | Détail dans la source | Traitement dans la fiche |
|---|---|---|
| Secrets exposés dans le mémoire | Mots de passe Director, Storage, File, console et base MariaDB dans les figures 16, 17, 18, 19, 22 et le texte (p. 37, 41-56) ; mot de passe par défaut OMV p. 37 | PDF source non publié ; PDF anonymisé dans `document/` (texte et images redactés) ; captures 15 à 18 et 20 masquées par `[masqué]` ; configs en variables `${...}` ; scripts sans secret en dur |
| Noms d'auteurs et de tiers | Noms en pied de page sur les 73 pages ; dédicaces et remerciements p. i-ii ; tableau des intervenants nominatif p. 60-61 | PDF anonymisé : pieds de page vidés, pages i-ii remplacées par une mention, cellules du tableau remplacées par `[anonymisé]` ; aucun nom dans les textes, captures ou le schéma |
| UUID de disques locaux | Figure 21 : `/etc/fstab` expose les UUID des volumes système | Lignes masquées sur la capture 19 et dans le PDF anonymisé |
| Chemin NFS contradictoire | Texte p. 33 et 48 : `192.168.20.20:/srv/dev-disk-by-label-bacula-data/backups` ; capture `df -h` et `/etc/fstab` : `192.168.20.20:/export/backups` | Écart signalé ; la ligne fstab publiée reprend celle visible en capture (`/export/backups`), même partage `bacula-backup` |
| Figure 6 trop petite | Capture VMware 194 × 142 px, sous le seuil de publication | Écartée des captures ; les caractéristiques des VM sont reprises dans le README et l'audit |
| Figures sous 400 px de haut | Figures 13, 14, 19, 20, 21, 23, 26 et suivantes courtes ; figures 20 et 21 séparées | Bandeau de légende ajouté sous chaque capture ; figures 20 et 21 assemblées en une capture composite (19) |
| Procédure de restauration complète risquée | `mark *` puis `Where = /` et `Replace = Always` écrase les fichiers existants | Le mémoire recommande de restaurer d'abord dans un dossier temporaire puis de déplacer ; rappelé dans le README et les logs |
| Permissions et montage NFS | Le Storage Daemon doit écrire dans `/mnt/nas-backups` ; export NFS limité à `192.168.20.10` avec `no_root_squash` | Configurations NFS et fstab publiées ; contrôle par `df -h`, test d'écriture et `status storage=nas-storage` |
| Sécurité du laboratoire | Réseau NAT isolé ; UFW n'autorise que 9102/tcp depuis `192.168.20.10` sur le client ; ports 9101/9103 et mot de passe OMV par défaut à durcir | Signalé comme limite ; recommandation de restreindre 9101/9103 au réseau `192.168.20.0/24` et de changer les mots de passe par défaut |
| Duplication de blocs dans le texte | `bacula-dir.conf` et le bloc `Messages` sont répétés dans le mémoire (p. 38-42) | Fichier `configs/bacula-dir.conf` remis en forme, sans modifier les directives utiles |
| Sauvegardes non chiffrées | Chiffrement non détaillé dans le mémoire | Mentionné dans les limites ; aucune fonctionnalité non documentée n'est ajoutée |

## Durée et publication

- **Planification du projet** (Microsoft Project, captures 31 et 32) : début
  **06/02/2026**, fin **07/07/2026**. Durées indiquées : compréhension du thème
  6 jours, élaboration du plan de travail 9 jours, rédaction puis correction de
  l'introduction 32 jours, configuration des outils 7 jours, configuration et
  présentation des outils 5 jours, création des dossiers et fichiers 10 jours,
  sauvegarde/suppression/restauration des dossiers 12 jours, tests sur le
  fonctionnement des machines 15 jours, conclusion 12 jours.
- **Chronologie des preuves** : `mariadb.service` actif depuis le 27/06/2026
  07:41:01 UTC (capture 10) ; `bacula-fd` depuis 07:40:57 UTC (capture 14) ;
  `bacula-sd` depuis 07:40:58 UTC (capture 13) ; `bacula-director` depuis
  07:42:53 UTC (capture 12). Le document source porte la date du 10 juillet 2026.
- **Charges** : serveur HP ProLiant ML30 G10 estimé 960 000 FCFA ; main-d'œuvre
  900 000 FCFA (2 personnes sur 15 jours) ; logiciels open source à 0 FCFA.
- **Publication** : fiche `21-06` initialement publiée le **22 décembre 2026**,
  **refondue et enrichie le 29 décembre 2026** avec le mémoire de 73 pages, sa
  version anonymisée, les 32 captures assainies, les configurations, scripts,
  extraits de synthèse et le schéma d'architecture. Elle relève de la catégorie
  *Projets personnels & académiques* (`21-projets-personnels`) du dépôt
  `sysadmin-lab`.
