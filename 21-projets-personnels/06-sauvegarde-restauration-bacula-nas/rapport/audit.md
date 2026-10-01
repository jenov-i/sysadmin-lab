# Rapport d’audit — Sauvegarde et restauration centralisées avec Bacula et NAS OpenMediaVault

Projet `21-06` · *Projets personnels & académiques* · 22 décembre 2026

## Fiche 1 — Contexte et besoin

Mettre en place une chaîne de sauvegarde centralisée avec Bacula Community Edition vers un NAS OpenMediaVault, définir les jobs, pools, volumes et calendriers de rétention, puis prouver que la restauration complète et sélective fonctionne. Le rapport de 40 pages est un guide d’installation et de configuration complet (« Projet académique de soutenance »).

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Cadre | Projet académique de soutenance — guide de 40 pages |
| Hyperviseur | VMware Workstation/Player, réseau NAT `192.168.20.0/24` |
| Serveur Bacula | `bacula-server` Ubuntu Server 22.04 LTS — `192.168.20.10` : Director (9101), Storage Daemon (9103), Console |
| NAS | `nas-server` OpenMediaVault 6 (base Debian 11) — `192.168.20.20` : disque `/dev/sdb`, `/srv/backups-bacula`, partage NFS/SMB |
| Client | `client-server` — `192.168.20.30` : File Daemon (9102) |
| Logiciels | Bacula 9.6 Community Edition, Baculum 9.x (Apache2, PHP 8.1), MariaDB 10.6 |

## Fiche 3 — Prérequis

- VMware Workstation/Player avec réseau NAT `192.168.20.0/24` et trois VM (Ubuntu 22.04, OMV 6, client).
- Disque supplémentaire `sdb` pour le NAS et partages NFS/SMB accessibles depuis `bacula-server`.
- Paquets Bacula 9.6, MariaDB 10.6, Apache2 et PHP 8.1 ; ports 9101 à 9103 ouverts dans le réseau du lab.

## Fiche 4 — Architecture et flux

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

## Fiche 5 — Étapes clés

1. **Architecture** — rôles des trois machines, schéma réseau, ports 9101/9102/9103 et flux NFS/SMB.
2. **Préparation VMware** — création des VM, réseau NAT `192.168.20.0/24` et adressage statique.
3. **NAS OpenMediaVault** — installation d’OMV 6, disque de stockage, système de fichiers, partage NFS/SMB et répertoire `/srv/backups-bacula`.
4. **Serveur Bacula** — installation de Bacula 9.6 et MariaDB, configuration du Director, du Storage Daemon, de la Console et du catalogue.
5. **Client** — installation du File Daemon, déclaration du client et de son FileSet.
6. **Jobs et rétention** — définition des jobs (Full/Incrémental), pools, volumes, calendriers et politique de rétention.
7. **Tests de sauvegarde** — données de test réalistes, exécution des jobs, contrôle des statuts et des volumes dans `bconsole`.
8. **Restaurations** — procédure complète et restauration sélective (un fichier), vérification des fichiers restaurés.
9. **Exploitation** — interface Baculum, dépannage, sécurisation et livrable de soutenance.

## Fiche 6 — Résultats et preuves

Le guide couvre les 15 parties du projet, de l’architecture à la restauration, avec les commandes de configuration, les tests attendus et la procédure de restauration interactive (restauration complète ou sélective d’un fichier via `bconsole`). Le portfolio indique que les restaurations complètes et sélectives sont validées et que le rapport technique de soutenance a été remis. Le document précise aussi la vérification MD5 des fichiers restaurés par le File Daemon.

## Fiche 7 — Sécurité et données sensibles

Réseau NAT de laboratoire, aucun service exposé sur Internet. Les mots de passe des consoles/catalogues restent hors dépôt. Le guide recommande de restreindre les ports et de sécuriser l’accès à Baculum.

## Fiche 8 — Problèmes rencontrés

- **Permissions et montage NFS** — le Storage Daemon doit écrire sur le répertoire monté depuis le NAS ; droits et options de montage à contrôler.
- **Volumes et rétention** — mauvaise configuration des pools/volumes ou volume plein bloquant les jobs suivants.
- **Restauration** — risque d’écraser les données de production ; procédure imposant de restaurer d’abord dans un répertoire temporaire avant remplacement.
- **Sécurité** — ports Bacula à restreindre et mots de passe des consoles/catalogues à protéger.

## Fiche 9 — Limites

- Guide de déploiement et de soutenance : aucune capture ni journal d’exécution original joint ici.
- Laboratoire VMware NAT unique, sans plan de reprise externalisé ni haute disponibilité.
- Chiffrement des sauvegardes non détaillé dans le guide.

## Fiche 10 — Traçabilité

- `/home/jenos/Documents/bacula-projet-complet.pdf` — taille 281302 octets, SHA-256 `89197164963d3d47e6089787686a2be0015a08957251c6fefa508a52f0389e8c`, 40 pages, document daté Tue Apr 28 08:50:56 2026 WAT.

Journal de provenance : [`../logs/00-source.txt`](../logs/00-source.txt).
Aucun journal d’exécution original n’est joint ; cette fiche distingue les faits
documentés des résultats attendus et ne publie aucun secret.
