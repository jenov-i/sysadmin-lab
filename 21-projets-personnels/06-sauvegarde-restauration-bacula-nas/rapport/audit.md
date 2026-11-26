# Rapport d’audit — Sauvegarde et restauration centralisées avec Bacula et NAS OpenMediaVault

Projet `21-06` · *Projets personnels & académiques* · version refondue le 29 décembre 2026

## Fiche 1 — Contexte et besoin

Le mémoire LP-ASR 2025-2026 « Mise en place d'un système de sauvegarde et de
restauration des fichiers via Bacula dans un NAS à l'ESGAE » (73 pages,
2 570 231 octets) décrit la mise en place d'une chaîne de sauvegarde centralisée
en laboratoire virtualisé : **Bacula** sauvegarde un serveur client vers un
**NAS OpenMediaVault** monté en NFS, puis le projet vérifie la sauvegarde Full
et la restauration sélective d'un fichier.

Le besoin documentaire est de conserver la chaîne de preuves réelle (captures,
configurations, tests) **sans diffuser le mémoire brut**, qui comporte les noms
des auteurs en pied de page, des dédicaces et remerciements nominatifs, un
tableau d'intervenants nominatif, des mots de passe en clair dans le texte et
dans cinq figures, ainsi que des UUID de disques locaux. Une version anonymisée
du mémoire est publiée avec les captures assainies.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Source | Mémoire LP-ASR 2025-2026, 73 pages, 2 570 231 octets, SHA-256 `039a5a3987e00217061c0910e2ae650290ce1079aec75a214199bd64c26cd211` ; PDF source non publié |
| Version publiée | `document/rapport-bacula-nas-anonymise.pdf` — 73 pages, 2 834 566 octets, SHA-256 `5bb2b6078eaf5f87351378df89102a141c5d8e75ad0e4853bcfb246fbc40b5bd` |
| Hyperviseur | VMware Workstation, réseau NAT VMnet4 `192.168.20.0/24`, passerelle `192.168.20.2`, DNS `8.8.8.8` |
| `bacula-srv` | Ubuntu Server 22.04 LTS — 2 vCPU, 3 Go, 50 Go — `192.168.20.10` : Director 9101, Storage Daemon 9103, File Daemon 9102, `bconsole`, MariaDB 10.11.14 |
| `nas-srv` | OpenMediaVault — 2 vCPU, 4 Go, 20 Go + 100 Go (`/dev/sdb`) — `192.168.20.20` : ext4 label `bacula-data`, partage `bacula-backup`, export NFS réservé à `192.168.20.10` |
| `client-srv` | Ubuntu Server 22.04 LTS — 2 vCPU, 3 Go, 50 Go — `192.168.20.30` : File Daemon `client-server-fd` 9102 |
| Logiciels | Bacula 9.6 Community (Director, Storage, File, Console), MariaDB 10.11.14, OpenMediaVault, `nfs-common`, UFW |
| Politique | `WeeklyCycle` Full dimanche 02:00, Incrémental lundi-samedi 02:00, catalogue dimanche 02:10 ; pools `Full` 30 jours / `Incremental` 14 jours / `Scratch` ; rétention fichiers 60 jours, jobs 6 mois |
| Secrets | Mots de passe Director, Storage, File, console, base MariaDB, mot de passe par défaut OMV : non publiés (variables `${...}`, captures `[masqué]`, PDF redacté) |
| Livrables | `README.md`, ce rapport (10 fiches), PDF anonymisé, 32 captures, 9 configurations, 4 scripts, 3 extraits de synthèse, schéma SVG + PNG 1440 × 1000 |
| Hors périmètre prouvé | Capture dédiée d'une restauration de dossier ou complète, liste détaillée des volumes, test d'un cycle Incrémental réel, chiffrement, haute disponibilité |

## Fiche 3 — Prérequis

1. **VMware Workstation** et trois VM sur le réseau NAT VMnet4 :
   - `bacula-srv` et `client-srv` : Ubuntu Server 22.04 LTS, 2 vCPU, 3 Go,
     50 Go ;
   - `nas-srv` : OpenMediaVault, 2 vCPU, 4 Go, disque système 20 Go et disque
     de données 100 Go.
2. **Adressage** : `192.168.20.10/24` (bacula-srv), `192.168.20.20/24` (NAS),
   `192.168.20.30/24` (client-srv), passerelle `192.168.20.2`, DNS `8.8.8.8`.
3. **Paquets** : `mariadb-server`, `mariadb-client`, `bacula-director-mysql`,
   `bacula-storage`, `bacula-console`, `bacula-client`, `nfs-common`, outils de
   base (`curl`, `wget`, `vim`, `net-tools`, `htop`, `tree`).
4. **Stockage** : disque `/dev/sdb` (100 Go) formaté en ext4 avec le label
   `bacula-data`, monté par OMV, partage `bacula-backup` exporté en NFS avec
   `rw,sync,no_subtree_check,no_root_squash` vers `192.168.20.10` uniquement.
5. **Ports** : TCP 9101 (Director), 9102 (File Daemon), 9103 (Storage Daemon),
   NFS 2049. Sur `client-srv`, UFW autorise 9102/tcp depuis `192.168.20.10`.
6. **Secrets** : mots de passe Director/Storage/File/console identiques dans
   les fichiers de configuration correspondants, mot de passe root MariaDB et
   mot de passe de l'utilisateur `bacula`. Aucune valeur réelle n'est publiée :
   variables `${BACULA_*}` dans `configs/`, saisie interactive ou variables
   d'environnement dans `scripts/`, masquage `[masqué]` sur les captures.
7. **Sécurité du laboratoire** : réseau NAT isolé, aucun service exposé sur
   Internet ; le mot de passe par défaut d'OMV doit être changé immédiatement.

## Fiche 4 — Architecture et flux

- **`bacula-srv` (192.168.20.10)** : Director `bacula-dir` (9101) qui planifie
  et pilote les jobs, Storage Daemon `nas-storage` (9103) qui écrit les volumes
  dans `/mnt/nas-backups`, File Daemon local `bacula-server-fd` (9102), console
  `bconsole`, catalogue MariaDB `bacula` sur `localhost:3306`.
- **`nas-srv` (192.168.20.20)** : OpenMediaVault ; `/dev/sdb` en ext4
  `bacula-data` → `/srv/dev-disk-by-label-bacula-data` ; partage `bacula-backup`
  exporté en NFS vers `192.168.20.10`. La capture `df -h` montre le montage
  `192.168.20.20:/export/backups` sur `/mnt/nas-backups` (98 Go, 183 Mo
  utilisés).
- **`client-srv` (192.168.20.30)** : File Daemon `client-server-fd` (9102) ;
  FileSet `FS-ClientData` : `/srv/data`, `/etc`, `/home` en signature MD5 et
  compression GZIP, exclusions `/tmp`, `/proc`, `/sys`, `/run`, `/dev`, `/mnt`.
- **Flux de sauvegarde** : le Director contacte le File Daemon du client
  (9102) ; le Storage Daemon écrit les volumes sur le NAS monté en NFS ; le
  Director enregistre les métadonnées dans MariaDB.
- **Flux de restauration** : le Director pilote le File Daemon et le Storage
  Daemon, qui relit les volumes sur `/mnt/nas-backups` et écrit les fichiers
  restaurés vers `Where` (`/tmp/bacula-restores` par défaut, `/` ou dossier
  temporaire selon la procédure).
- **Schéma** : `schemas/architecture.svg` et `schemas/architecture.png`
  (1440 × 1000), thème bleu nuit / cyan / vert émeraude, sans nom de personne
  ni secret.

## Fiche 5 — Installation de l'infrastructure et du NAS

- **VM et réseau (p. 29-31)** : création des trois VM sous VMware Workstation
  (VMnet4 NAT). La figure 6 « Les machines virtuelles » (194 × 142 px) est
  trop petite et écartée de la publication.
- **Netplan (p. 30)** : `/etc/netplan/00-installer-config.yaml` sur
  `bacula-srv` : `renderer: networkd`, `ens33`, `dhcp4: no`,
  `addresses: [192.168.20.10/24]`, route par défaut `192.168.20.2`,
  `nameservers: [8.8.8.8]`, puis `sudo netplan apply`. Fichier
  `configs/netplan-bacula-server.yaml`.
- **NAS (p. 30-33)** : adresse `192.168.20.20/24` configurée dans l'interface
  web OMV (`http://192.168.20.20`, identifiants masqués) ; `/dev/sdb` (100 Go)
  détecté ; système de fichiers ext4 label `bacula-data` créé et monté ;
  dossier partagé `bacula-backup` ; serveur NFS activé, client unique
  `192.168.20.10`, options `rw,sync,no_subtree_check,no_root_squash`. Fichier
  `configs/openmediavault-nas.md`.
- **Test NFS (p. 33 et 48)** : `nfs-common`, montage temporaire de test,
  création de `test-access.txt`, contrôle `ls -la`, démontage ; puis montage
  permanent `/mnt/nas-backups` via `/etc/fstab` avec
  `rw,sync,hard,intr,timeo=14,_netdev`. Fichier
  `configs/fstab-montage-nfs.fstab` ; script `scripts/03-monter-nas-nfs.sh`.
- **Écart de chemin NFS** : le texte cite
  `192.168.20.20:/srv/dev-disk-by-label-bacula-data/backups`, tandis que la
  capture 19 (`df -h`, `/etc/fstab`) montre `192.168.20.20:/export/backups`.
  Même partage `bacula-backup` ; la ligne fstab publiée reprend la capture.

## Fiche 6 — Installation du serveur Bacula et de MariaDB

- **Préparation (p. 34-37)** : `apt update && apt upgrade -y`,
  `apt autoremove -y`, installation de `curl`, `wget`, `vim`, `net-tools`,
  `htop`, `tree` ; `hostnamectl set-hostname bacula-server`.
- **MariaDB (p. 34-35, capture 10)** : `mariadb-server` et `mariadb-client` ;
  `mariadb.service` actif et `enabled` depuis le **27 juin 2026 07:41:01 UTC**,
  version **10.11.14** ; `mysql_secure_installation` (réponses `n`, `y`, `y`,
  `y`, `y`) avec mot de passe root saisi et non publié.
- **Base et utilisateur (p. 35, capture 11)** : base `bacula` en `utf8mb4` /
  `utf8mb4_general_ci`, utilisateur `bacula@localhost`, `GRANT ALL PRIVILEGES
  ON bacula.*`, `FLUSH PRIVILEGES`. La capture montre `SHOW DATABASES;`
  (`bacula`, `information_schema`, `mysql`, `performance_schema`, `sys`) et
  `SELECT User, Host FROM mysql.user WHERE User='bacula';` (`bacula`,
  `localhost`).
- **Paquets Bacula (p. 35-36)** : `bacula-director-mysql`, `bacula-storage`,
  `bacula-console`, `bacula-client` ; l'assistant `dbconfig-common` configure
  la base du Director (mots de passe masqués). Initialisation du schéma par
  `create_mysql_database`, `make_mysql_tables` et `grant_mysql_privileges`.
- **Services (captures 10, 12 à 14)** : `bacula-fd` actif depuis le 27/06/2026
  07:40:57 UTC, `bacula-sd` depuis 07:40:58 UTC, `bacula-director` depuis
  07:42:53 UTC ; tous `enabled`.
- **Scripts** : `scripts/01-preparer-bacula-server.sh` (installation et
  rappels interactifs) et `scripts/02-initialiser-base-bacula.sh` (création de
  la base, variables d'environnement pour les mots de passe).

## Fiche 7 — Configuration Bacula, jobs et restauration

- **`bacula-dir.conf` (p. 37-43, capture 15)** : Director `bacula-dir` sur
  `192.168.20.10:9101`, `Maximum Concurrent Jobs = 10` ; catalogue `MyCatalog`
  (`dbname = bacula`, `dbuser = bacula`, `localhost:3306`) ; Storage
  `nas-storage` (`192.168.20.10:9103`, `Device = NAS-Device`, `Media Type =
  File`) ; clients `bacula-server-fd` (`.10`) et `client-server-fd` (`.30`) ;
  FileSets `FS-ClientData` et `FS-Catalog` ; planifications `WeeklyCycle` et
  `WeeklyCycleAfterBackup` ; pools `Full`, `Incremental`, `Scratch` ; jobs
  `Backup-client-server`, `RestoreFiles` (`Where = /tmp/bacula-restores`) et
  `Backup-bacula-server` ; console `bacula-mon` avec ACL. Mots de passe et
  `dbpassword` remplacés par `[masqué]` sur la capture et par des variables
  dans `configs/bacula-dir.conf`.
- **`bacula-sd.conf` (p. 43-45, capture 16)** : `nas-storage` sur
  `192.168.20.10:9103` ; `Device NAS-Device` avec
  `Archive Device = /mnt/nas-backups`, `LabelMedia = yes`, `Random Access =
  Yes`, `AutomaticMount = yes`, `Maximum Concurrent Jobs = 5`. Fichier
  `configs/bacula-sd.conf`.
- **`bacula-fd.conf` (p. 45-46 et 49-50, captures 17 et 20)** :
  `bacula-server-fd` sur `192.168.20.10` et `client-server-fd` sur
  `192.168.20.30`, port 9102 ; deux blocs `Director` (`bacula-dir` et
  `bacula-mon` avec `Monitor = yes`). Fichiers `configs/bacula-fd-serveur.conf`
  et `configs/bacula-fd-client.conf`.
- **`bconsole.conf` (p. 46-47, capture 18)** : `bacula-dir`,
  `DIRport = 9101`, `address = 192.168.20.10`. Fichier
  `configs/bconsole.conf`.
- **Validation (p. 47)** : `bacula-dir -tc`, `bacula-sd -tc`, `bacula-fd -tc`,
  création de `/var/log/bacula` (propriétaire `bacula:bacula`), redémarrage et
  activation des services. Script `scripts/04-verifier-services-bacula.sh`.
- **Client (p. 50)** : `bacula-client` sur `client-srv`, UFW
  `allow from 192.168.20.10 to any port 9102 proto tcp`. Fichier
  `configs/ports-pare-feu.md`.
- **Restauration (p. 55-59, captures 27 à 30)** : restauration sélective de
  `/srv/data/documents/rapport-1.txt` (`mark rapport-1.txt`, `done`, `yes`,
  « Restore OK ») ; procédures documentées pour un dossier (`markdir photos`,
  `Where = /tmp/restore-photos`) et pour une restauration complète (`mark *`,
  `Where = /`, `Replace = Always`, ou restauration temporaire puis
  déplacement).

## Fiche 8 — Tests, résultats et preuves

- **Tests réellement prouvés par capture** :
  1. services MariaDB et Bacula actifs (captures 10 et 12 à 14) ;
  2. base `bacula` et utilisateur `bacula@localhost` présents (capture 11) ;
  3. configurations Bacula complètes et mots de passe masqués (captures 15 à
     18 et 20) ;
  4. montage NFS actif : `df -h` 98 Go, 183 Mo utilisés ; ligne `/etc/fstab`
     (capture 19) ;
  5. `status client=client-server-fd`, `status dir`,
     `status storage=nas-storage` : connexions réussies (captures 21 à 23) ;
  6. `run job=Backup-client-server level=Full` puis message de sauvegarde
     réussie et `list jobs` (captures 24 à 26) ;
  7. restauration sélective de `rapport-1.txt` : sélection du job, marquage,
     paramètres `RestoreFiles`, message « Restore OK » (captures 27 à 30).
- **Éléments décrits mais non capturés** : restauration d'un dossier complet,
  restauration complète du serveur client, détail d'un cycle Incrémental,
  liste des volumes alloués. Ils sont documentés dans le texte du mémoire et
  signalés comme non prouvés visuellement.
- **Capture composite** : les figures 20 et 21 (montage NFS) sont assemblées en
  une seule capture 19 pour dépasser le seuil de hauteur et rester lisibles.

## Fiche 9 — Sécurité, anonymisation, limites et écarts

- **Anonymisation du PDF** : suppression des noms en pied de page des 73 pages ;
  pages i et ii (dédicaces, remerciements) remplacées par une mention ;
  tableau des intervenants (p. 60-61) remplacé par `[anonymisé]` ; secrets du
  texte (p. 37, 41-56) remplacés par `[masqué]` ; figures 16, 17, 18, 19, 21 et
  22 remplacées par leurs versions assainies (mots de passe `[masqué]`, UUID
  masqués) ; métadonnées auteur vidées. Vérification par recherche textuelle
  des noms et secrets : aucune occurrence restante.
- **Secrets et captures** : captures 15 à 18 et 20 masquées sur fond opaque
  avec `[masqué]` ; capture 19 avec UUID remplacés ; `configs/` sans valeur en
  dur (variables `${BACULA_*}`) ; `scripts/` avec saisie interactive ou
  variables d'environnement.
- **Données personnelles** : aucun nom d'auteur, de famille, d'encadrant ou de
  membre de jury dans les textes, le schéma ou les captures ; les organigrammes
  publiés (captures 02 et 04) n'affichent que des acronymes de fonctions.
- **Limites techniques** : laboratoire VMware NAT unique, mono-site ; pas de
  chiffrement des sauvegardes, de haute disponibilité ni de plan de reprise
  externalisé ; ports 9101/9103 à restreindre au réseau `192.168.20.0/24` ;
  mot de passe par défaut OMV à changer ; restauration complète écrasante à
  réserver à un cadre maîtrisé.
- **Écarts documentés** : chemin NFS texte (`/srv/dev-disk-by-label-bacula-data/backups`)
  contre capture (`/export/backups`) ; figure 6 trop petite écartée ; blocs
  dupliqués dans le texte du mémoire (`bacula-dir.conf`, `Messages`) remis en
  forme dans `configs/` ; numérotation des captures de la fiche (01 à 32)
  distincte des numéros de figures du mémoire (rappelés dans le README).

| Problème / écart | Détail dans la source | Traitement ou précaution |
|---|---|---|
| Secrets exposés | Figures 16, 17, 18, 19, 22 ; texte p. 37 et 41-56 | PDF anonymisé ; captures masquées ; configs en variables ; scripts sans secret |
| Noms d'auteurs et de tiers | Pieds de page, p. i-ii, tableau p. 60-61 | PDF anonymisé ; aucun nom dans les fichiers publiés |
| UUID de disques | Figure 21, `/etc/fstab` | Masqués sur la capture 19 et dans le PDF |
| Chemin NFS contradictoire | Texte `/srv/.../backups` contre capture `/export/backups` | Signalé ; fstab publié = capture |
| Figure 6 trop petite | 194 × 142 px | Écartée ; caractéristiques reprises dans le README |
| Restauration complète risquée | `Where = /`, `Replace = Always` | Procédure temporaire recommandée, rappelée dans les textes |
| Sauvegardes non chiffrées | Non traité dans le mémoire | Signalé comme limite |
| Monosite / pas de PRA | Laboratoire NAT unique | Signalé comme limite |

## Fiche 10 — Traçabilité

- **Document de référence** : `/home/jenos/Documents/PROGET_BACULA.pdf`,
  73 pages, 2 570 231 octets, SHA-256
  `039a5a3987e00217061c0910e2ae650290ce1079aec75a214199bd64c26cd211`, daté du
  10 juillet 2026 ; **non copié dans le dépôt**.
- **Version publiée** : `document/rapport-bacula-nas-anonymise.pdf`, 73 pages,
  2 834 566 octets, SHA-256
  `5bb2b6078eaf5f87351378df89102a141c5d8e75ad0e4853bcfb246fbc40b5bd`.
- **Captures (32 fichiers dans `screenshots/`)** : de
  `01-missions-esgae.png` à `32-diagramme-gantt.png` ; figure 6 écartée ;
  figures 20 et 21 assemblées en capture 19. Toutes ≥ 800 px de large et
  ≥ 400 px de haut (format 1400 px de large, hauteur 423 à 1406 px).
  Masquages vérifiés visuellement sur les captures 15 à 20.
- **Configurations (9 fichiers dans `configs/`)** :
  `netplan-bacula-server.yaml`, `bacula-dir.conf`, `bacula-sd.conf`,
  `bacula-fd-serveur.conf`, `bacula-fd-client.conf`, `bconsole.conf`,
  `fstab-montage-nfs.fstab`, `openmediavault-nas.md`, `ports-pare-feu.md`.
  Aucun secret réel.
- **Scripts (4 fichiers dans `scripts/`)** : `01-preparer-bacula-server.sh` à
  `04-verifier-services-bacula.sh`, tous vérifiés par `bash -n` (OK).
- **Extraits de synthèse (4 fichiers dans `logs/`)** :
  `00-source.txt` (provenance), `01-extrait-installation-configuration.log`,
  `02-extrait-configuration-tests.log`,
  `03-extrait-evaluation-limites.log`. Ce sont des synthèses rédigées, pas des
  journaux d'exécution bruts.
- **Schéma** : `schemas/architecture.svg` (source vectorielle) et
  `schemas/architecture.png` (1440 × 1000, rendu CairoSVG).
- **Publication** : fiche `21-06` publiée le 22 décembre 2026, refondue le
  29 décembre 2026 dans `sysadmin-lab`, catégorie *Projets personnels &
  académiques* (`21-projets-personnels`). Contrôles :
  `python3 tools/check_projects.py 06-sauvegarde --strict` (0 erreur,
  0 avertissement) et `python3 bin/verifier_catalogue.py` (catalogue cohérent).
