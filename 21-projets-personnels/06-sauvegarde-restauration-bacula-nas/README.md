# Sauvegarde et restauration centralisées avec Bacula et NAS OpenMediaVault

## Objectif

Mettre en place une chaîne de sauvegarde centralisée avec Bacula Community Edition vers un NAS OpenMediaVault, définir les jobs, pools, volumes et calendriers de rétention, puis prouver que la restauration complète et sélective fonctionne. Le rapport de 40 pages est un guide d’installation et de configuration complet (« Projet académique de soutenance »).

## Environnement

| Élément | Détail |
|---|---|
| Cadre | Projet académique de soutenance — guide de 40 pages |
| Hyperviseur | VMware Workstation/Player, réseau NAT `192.168.20.0/24` |
| Serveur Bacula | `bacula-server` Ubuntu Server 22.04 LTS — `192.168.20.10` : Director (9101), Storage Daemon (9103), Console |
| NAS | `nas-server` OpenMediaVault 6 (base Debian 11) — `192.168.20.20` : disque `/dev/sdb`, `/srv/backups-bacula`, partage NFS/SMB |
| Client | `client-server` — `192.168.20.30` : File Daemon (9102) |
| Logiciels | Bacula 9.6 Community Edition, Baculum 9.x (Apache2, PHP 8.1), MariaDB 10.6 |

## Architecture

```
Réseau NAT VMware 192.168.20.0/24
┌──────────────────────────┐   NFS   ┌──────────────────────────┐
│ bacula-server .10         │◄───────►│ nas-server .20            │
│ Director (9101)           │         │ OpenMediaVault 6          │
│ Storage Daemon (9103)     │         │ /dev/sdb → /srv/backups-  │
│ Console · MariaDB 10.6    │         │ bacula (NFS + SMB)        │
└────────────┬─────────────┘         └──────────────────────────┘
             │ File Daemon (9102)
             ▼
      client-server .30 (données à sauvegarder)
Baculum 9.x (Apache2 + PHP 8.1) : interface web de gestion
```

## Étapes clés

1. **Architecture** — rôles des trois machines, schéma réseau, ports 9101/9102/9103 et flux NFS/SMB.
2. **Préparation VMware** — création des VM, réseau NAT `192.168.20.0/24` et adressage statique.
3. **NAS OpenMediaVault** — installation d’OMV 6, disque de stockage, système de fichiers, partage NFS/SMB et répertoire `/srv/backups-bacula`.
4. **Serveur Bacula** — installation de Bacula 9.6 et MariaDB, configuration du Director, du Storage Daemon, de la Console et du catalogue.
5. **Client** — installation du File Daemon, déclaration du client et de son FileSet.
6. **Jobs et rétention** — définition des jobs (Full/Incrémental), pools, volumes, calendriers et politique de rétention.
7. **Tests de sauvegarde** — données de test réalistes, exécution des jobs, contrôle des statuts et des volumes dans `bconsole`.
8. **Restaurations** — procédure complète et restauration sélective (un fichier), vérification des fichiers restaurés.
9. **Exploitation** — interface Baculum, dépannage, sécurisation et livrable de soutenance.

## Résultat prouvé

Le guide couvre les 15 parties du projet, de l’architecture à la restauration, avec les commandes de configuration, les tests attendus et la procédure de restauration interactive (restauration complète ou sélective d’un fichier via `bconsole`). Le portfolio indique que les restaurations complètes et sélectives sont validées et que le rapport technique de soutenance a été remis. Le document précise aussi la vérification MD5 des fichiers restaurés par le File Daemon.

Traçabilité détaillée : [rapport/audit.md](rapport/audit.md) et
[logs/00-source.txt](logs/00-source.txt).

## Problèmes rencontrés

- **Permissions et montage NFS** — le Storage Daemon doit écrire sur le répertoire monté depuis le NAS ; droits et options de montage à contrôler.
- **Volumes et rétention** — mauvaise configuration des pools/volumes ou volume plein bloquant les jobs suivants.
- **Restauration** — risque d’écraser les données de production ; procédure imposant de restaurer d’abord dans un répertoire temporaire avant remplacement.
- **Sécurité** — ports Bacula à restreindre et mots de passe des consoles/catalogues à protéger.

## Durée et publication

Fiche publiée le **22 décembre 2026** dans `sysadmin-lab`, catégorie
*Projets personnels & académiques* (`21-projets-personnels`). Elle reprend le projet
« Sauvegarde et restauration — Bacula + NAS » de la section « Hors lab » du portfolio. La durée d’exécution n’est pas documentée dans les sources ; aucune durée n’est donc avancée.
