# Mettre en place Restic ou BorgBackup avec déduplication et chiffrement

## Objectif

Centraliser les sauvegardes de deux serveurs Ubuntu vers un troisième qui joue
le rôle de dépôt : archives chiffrées, dédupliquées et versionnées, poussées par
SSH avec une clé dédiée restreinte. Le projet prouve le gain réel de la
déduplication (mesuré) et une restauration vérifiée par `diff` et empreintes
SHA-256, pas seulement une sauvegarde « qui a l'air de marcher ».

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | VMware Workstation 25 (réseau `vmnet8`, 192.168.99.0/24) |
| Systèmes | Ubuntu 22.04.5 LTS (3 VM) |
| Serveur | `lab-linux-01` — 192.168.99.11 — dépôts Borg |
| Clients | `lab-linux-02` — .12 · `lab-linux-03` — .13 |
| Logiciel | BorgBackup 1.2.0, chiffrement `repokey-blake2`, compression zstd |
| Automatisation | `borg-backup.service` + `borg-backup.timer` (02:30, `Persistent=true`) |

## Architecture

![Schéma de l'architecture](schemas/architecture.png)

Chaque client possède une paire de clés SSH dédiée ; sur le serveur, la clé
publique est inscrite avec `command="borg serve --restrict-to-path /srv/backup",restrict`.
La clé ne peut donc lancer que `borg serve`, et uniquement dans `/srv/backup`.
Le dépôt est chiffré côté client : le serveur stocke des blocs opaques.

## Étapes clés

1. **Serveur** (`lab-linux-01`) : `scripts/01-installer-serveur-borg.sh` crée
   l'utilisateur `borg`, `/srv/backup` et installe BorgBackup.
2. **Clients** : `scripts/02-configurer-client-borg.sh` installe Borg, génère la
   clé SSH et la phrase secrète locale (`/etc/borg/passphrase`, 600 root), puis
   écrit `/etc/borg/borg.env` (hors dépôt).
3. **Initialisation et premier envoi** :

   ```bash
   source /etc/borg/borg.env
   borg init --encryption=repokey-blake2
   borg create --stats --compression zstd ::premier-$(date +%F) /etc /srv/data
   ```

4. **Automatisation** : service oneshot + timer quotidien, rétention
   7 quotidiennes / 4 hebdomadaires / 6 mensuelles (`borg prune` + `borg compact`).
5. **Restauration** : `scripts/03-tester-restauration.sh` extrait la dernière
   archive dans `/tmp`, lance `diff -r` et compare les SHA-256.

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![Service et timer](screenshots/01-sauvegarde-service.png) | `borg-backup.timer` actif, exécution du service réussie, statistiques de la 3ᵉ archive et rétention appliquée |
| ![Restauration](screenshots/02-restauration.png) | Archive extraite, `diff -r` sans différence et empreintes SHA-256 identiques |
| ![Dépôts serveur](screenshots/03-depots-serveur.png) | Les deux dépôts sous `/srv/backup`, taille réelle 13 Mo et 11 Mo |
| ![Gain de déduplication](screenshots/04-dedup-gain.png) | Archives logiques vs taille dédupliquée sur les deux clients |

Mesures réelles :

| Client | Archives logiques (toutes) | Taille dédupliquée | Gain |
|---|---|---|---|
| `lab-linux-02` | 97,76 Mo | 12,54 Mo | ≈ 87 % |
| `lab-linux-03` | 69,35 Mo | 11,26 Mo | ≈ 84 % |

La deuxième sauvegarde de `lab-linux-02` (24,70 Mo de données) n'a ajouté que
**1,05 Mo** au dépôt ; la troisième, seulement **706 octets**.

Journaux bruts dans [`logs/`](logs/) ; détail complet dans
[`rapport/audit.md`](rapport/audit.md).

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| Service en échec `Read-only file system` sur `/root/.config/borg` | `ProtectHome=read-only` bloquait le cache et la config Borg | `BORG_CACHE_DIR` et `BORG_CONFIG_DIR` déplacés sous `/var/cache/borg` |
| `borg prune: No archive can be specified` | Syntaxe Borg 1.2 : le motif d'archives n'accepte pas `::auto-*` | Remplacement par `--glob-archives 'auto-*'` |
| `borg extract --target` refusé | Option inexistante en Borg 1.2 (API Borg 2) | `cd` dans la cible puis `borg extract ::archive` |
| Accès SSH initial refusé en root | `PermitRootLogin` sans mot de passe | Travail via l'utilisateur `test` + `sudo` |

## Durée et publication

- Durée : environ 45 minutes
- Post LinkedIn : à venir.
