# Rapport d'audit — Sauvegarde centralisée avec BorgBackup

Projet `07-314` · VM `lab-linux-01/02/03` · Ubuntu 22.04.5 · 1er décembre 2026

## Fiche 1 — Contexte et besoin

Deux serveurs Ubuntu portent des données de configuration (`/etc`) et
applicatives (`/srv/data`). Sans sauvegarde centralisée, une suppression
accidentelle ou un chiffrement par rançongiciel est irréversible. Le besoin est
un dépôt unique, chiffré, dédupliqué et automatisé, avec une restauration
réellement testée. BorgBackup répond à ces quatre exigences sans agent central.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Hyperviseur | VMware Workstation 25, réseau `vmnet8` |
| Réseau | 192.168.99.0/24 (passerelle NAT .254) |
| Serveur | `lab-linux-01` 192.168.99.11, 2 vCPU, 3 Gio |
| Clients | `lab-linux-02` .12, `lab-linux-03` .13, 2 vCPU, 3 Gio |
| Systèmes | Ubuntu 22.04.5 LTS, noyau 5.15 |
| Logiciel | BorgBackup 1.2.0 |

## Fiche 3 — Préparation du serveur

L'utilisateur `borg` (uid 1001) est créé, `/srv/backup` lui appartient en 750,
et `/home/borg/.ssh` est en 700. BorgBackup est installé. Aucun port
supplémentaire n'est ouvert : le transport est SSH (22/tcp).

```text
drwx------ 3 borg borg 4096  /srv/backup/lab-linux-02
drwx------ 3 borg borg 4096  /srv/backup/lab-linux-03
```

## Fiche 4 — Clés SSH restreintes

Chaque client génère une paire ed25519 dédiée (`/root/.ssh/id_ed25519_borg`).
Sur le serveur, la clé publique est préfixée d'une commande forcée :

```text
command="borg serve --restrict-to-path /srv/backup",restrict ssh-ed25519 <clé> borg-client-lab-linux-02
```

`restrict` désactive le forwarding, le PTY et l'exécution arbitraire. Tout essai
de commande autre que Borg affiche l'aide de `borg serve` et échoue : la clé ne
sert qu'à la sauvegarde.

## Fiche 5 — Chiffrement et phrase secrète

Les dépôts sont initialisés en `repokey-blake2` : la clé est stockée dans le
dépôt (chiffrée par la phrase secrète), ce qui permet de restaurer depuis
n'importe quelle machine disposant de la phrase. La phrase est générée
aléatoirement (32 octets base64) dans `/etc/borg/passphrase`, en 600 root, et
n'est **jamais** versionnée. `BORG_PASSCOMMAND` la lit au moment de l'exécution.

## Fiche 6 — Politique de sauvegarde

Le script `borg-backup.sh` sauvegarde `/etc` et `/srv/data`, exclut les
répertoires volatils (`/proc`, `/sys`, `/dev`, `/run`, `/tmp`, `/var/cache`) et
applique une compression zstd niveau 6. La rétention conserve 7 archives
quotidiennes, 4 hebdomadaires et 6 mensuelles, puis `borg compact` libère les
segments inutilisés.

## Fiche 7 — Automatisation

`borg-backup.service` (oneshot, root) exécute le script ; `borg-backup.timer`
le déclenche chaque jour à 02:30 avec `Persistent=true` (rattrapage si la VM
était éteinte) et un délai aléatoire de 15 minutes. Le service est durci :
`NoNewPrivileges`, `PrivateTmp`, `ProtectSystem=full`, `ProtectHome=read-only`,
avec seules écritures autorisées dans `/var/cache/borg`.

```text
NEXT                        LEFT     UNIT              ACTIVATES
Wed 2026-12-02 02:34:49 WAT 7h left  borg-backup.timer borg-backup.service
```

## Fiche 8 — Résultats mesurés

| Client | Archives logiques | Dédupliqué | Gain |
|---|---|---|---|
| `lab-linux-02` | 97,76 Mo | 12,54 Mo | ≈ 87 % |
| `lab-linux-03` | 69,35 Mo | 11,26 Mo | ≈ 84 % |

Sur `lab-linux-02`, la première archive (23,65 Mo) occupe 11,36 Mo grâce à un
fichier dupliqué dans le jeu de données ; la deuxième (24,70 Mo) n'ajoute que
1,05 Mo ; la troisième, 706 octets. C'est la preuve directe de la déduplication
par blocs.

## Fiche 9 — Restauration vérifiée

L'archive `deuxieme-2026-12-01` est extraite dans `/tmp/restauration`, puis
comparée à la source :

```text
diff -r /srv/data /tmp/restauration/srv/data
diff: aucune difference

fb036a2b…  /srv/data/app/reference.bin
fb036a2b…  /tmp/restauration/srv/data/app/reference.bin
ea6f30ce…  /srv/data/app/nouveau.bin
ea6f30ce…  /tmp/restauration/srv/data/app/nouveau.bin
```

Les empreintes SHA-256 coïncident : la restauration est intègre, pas seulement
présente.

## Fiche 10 — Conclusion et limites

La sauvegarde est centralisée, chiffrée, dédupliquée, planifiée et restaurée
avec preuve. Limites à traiter pour une production : la phrase secrète doit
être placée dans un coffre (Vault, KMS) et sauvegardée séparément ; le dépôt
devrait être répliqué hors site (règle 3-2-1, projet 07-303/07-340) ; enfin une
supervision des codes de sortie Borg (projet 07-324) éviterait de découvrir un
échec trop tard.
