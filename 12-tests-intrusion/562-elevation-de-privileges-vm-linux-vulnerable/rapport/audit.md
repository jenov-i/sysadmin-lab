# Rapport d'audit — élévation de privilèges sur `lab-linux-04`

Projet `12-562` · VM volontairement vulnérable · 31 décembre 2026

## Fiche 1 — Contexte et cadre

L'objectif est de démontrer, dans un laboratoire fermé, comment un compte
Linux sans privilège peut devenir `root` lorsqu'une ou plusieurs mauvaises
configurations sont présentes. Quatre voies distinctes sont établies et
prouvées : un binaire SUID, une règle sudo trop permissive, une capacité de
fichier trop large et un script exécuté par root via cron mais modifiable par
un utilisateur non privilégié.

Cadre : VM jetable `lab-linux-04` du parc VMware, réseau NAT privé
`192.168.99.0/24`, aucun accès Internet requis, aucune cible externe, aucune
donnée réelle. Le compte privilégié `test` n'est utilisé que pour préparer la
cible et appliquer les correctifs ; toutes les étapes offensives tournent sous
le compte non privilégié `stagiaire`.

## Fiche 2 — Périmètre et cible

| Élément | Valeur |
|---|---|
| Cible | `lab-linux-04`, 192.168.99.14 |
| Système | Ubuntu 22.04.5 LTS, noyau `5.15.0-204-generic` |
| Ressources | 2 vCPU, 2 Gio de RAM, disque 9,8 Go (5,3 Go libres avant préparation) |
| Compte de départ | `stagiaire` (uid 1001, gid 1001, groupes : `stagiaire` uniquement) |
| Accès | SSH par clé publique déposée dans `/home/stagiaire/.ssh/authorized_keys` |
| Cible ultime | `/root/flag-soc.txt`, contenu `SOC{562-escalade-root-prouvee}`, mode 600 `root:root`, dans `/root` mode 700 |
| Outils | GNU findutils 4.8.0, GNU tar 1.34, sudo 1.9.9, cron, setcap/getcap |
| Instantané de référence | `base-propre-2026-11-15` (restauré en fin de projet) |

Tout le travail se limite à cette VM. Le compte `stagiaire` ne dispose
d'aucun droit `sudo` à son arrivée et ne peut pas lire `/root`.

## Fiche 3 — Prérequis et préparation

Prérequis vérifiés avant de commencer : accès SSH de `test` avec sudo,
`setcap`/`getcap` présents, cron actif et activé, aucun compte `stagiaire`
préexistant, aucun SUID sur `/usr/bin/find`, aucune capacité sur
`/usr/bin/tar`, `/opt/soc-tools` absent.

La préparation ([`scripts/01-preparer-cible.sh`](../scripts/01-preparer-cible.sh),
[`logs/01-preparation-cible.txt`](../logs/01-preparation-cible.txt)) crée :

1. le fichier preuve `/root/flag-soc.txt` en `600 root:root` ;
2. le compte `stagiaire` et sa clé SSH, sans groupe supplémentaire et avec mot
   de passe de connexion verrouillé ;
3. le bit SUID sur `/usr/bin/find` (`-rwsr-xr-x root:root`) ;
4. `/etc/sudoers.d/90-soc-awk` (`stagiaire ALL=(ALL) NOPASSWD: /usr/bin/awk`,
   validé par `visudo -cf`) ;
5. la capacité `cap_dac_read_search+ep` sur `/usr/bin/tar` ;
6. `/opt/soc-tools/backup.sh` en `stagiaire:stagiaire` mode `775`, appelé
   chaque minute en root par `/etc/cron.d/soc-backup`.

Le dernier test de préparation, exécuté depuis `stagiaire`, confirme l'état
attendu : `uid=1001(stagiaire)` et `cat: /root/flag-soc.txt: Permission
denied`. Le code de sortie 1 du script vient de ce test volontairement négatif.

## Fiche 4 — Architecture et scénario

Le compte `stagiaire` est le point de départ unique. Quatre chemins mènent au
contexte root, schématisés dans [`schemas/architecture.svg`](../schemas/architecture.svg) :

```
                      ┌─ 1. /usr/bin/find SUID root ──────────┐
                      ├─ 2. sudo NOPASSWD /usr/bin/awk ───────┤
stagiaire (uid 1001) ─┤                                       ├─► root (uid/euid 0)
                      ├─ 3. /usr/bin/tar cap_dac_read_search ─┤     ├─ /root/flag-soc.txt (600)
                      └─ 4. /opt/soc-tools/backup.sh + cron ──┘     └─ /root/preuve-*.txt
                                 (script propriété stagiaire)
```

Chaque voie est indépendante : neutraliser une seule d'entre elles ne suffit
pas. Le scénario complet se déroule en quatre temps : préparation de la cible,
énumération depuis `stagiaire`, exploitation voie par voie avec preuve
immédiate, puis correction et rejeu des quatre tentatives.

## Fiche 5 — Les quatre vulnérabilités

| # | Configuration | Mécanisme d'exploitation | Preuve observée |
|---|---|---|---|
| V1 | SUID root sur `/usr/bin/find` | `find -exec /bin/sh -p -c ...` : le shell conserve l'euid 0 hérité du binaire SUID | `euid=0(root)`, `/root/preuve-suid-find.txt` écrit, drapeau lu ([journal 03](../logs/03-exploit-suid-find.txt)) |
| V2 | `sudo` NOPASSWD sur `/usr/bin/awk` | `awk 'BEGIN { system("...") }'` lance une commande avec l'uid root accordé par sudo | `uid=0(root) gid=0(root)`, `/root/preuve-sudo-awk.txt` écrit, drapeau lu ([journal 04](../logs/04-exploit-sudo-awk.txt)) |
| V3 | `cap_dac_read_search+ep` sur `/usr/bin/tar` | La capacité autorise la lecture de tout fichier et la traversée de `/root` ; `tar` crée une archive du fichier 600 puis l'extrait vers stdout | archive de 10 240 octets, contenu `SOC{562-escalade-root-prouvee}` extrait ([journal 05](../logs/05-exploit-capacite-tar.txt)) |
| V4 | `/opt/soc-tools/backup.sh` propriété `stagiaire`, appelé par `/etc/cron.d/soc-backup` en root | Ajout de deux lignes dans le script : copie du drapeau vers `/tmp/soc-cron-flag.txt` et `chmod 644` ; exécution au tick cron suivant | fichier créé par `root:root` (`-rw-r--r--`), drapeau lu, script restauré ([journal 06](../logs/06-exploit-cron-root.txt)) |

Impact : chacune des quatre voies donne accès à des données réservées à root,
et V1, V2 et V4 permettent en outre d'écrire ou d'exécuter en root. Aucune ne
repose sur une faille du noyau ni sur un CVE : ce sont des erreurs d'exploitation
ou de permissions.

## Fiche 6 — Configuration et durcissement

Configurations publiées :

- [`configs/sudoers-90-soc-awk`](../configs/sudoers-90-soc-awk) : règle sudo
  vulnérable et commentaire de correctif ;
- [`configs/cron-soc-backup`](../configs/cron-soc-backup) : tâche cron root
  vulnérable ;
- [`configs/backup.sh`](../configs/backup.sh) : script de sauvegarde d'origine ;
- [`configs/matrice-durcissement.md`](../configs/matrice-durcissement.md) :
  matrice « configuration vulnérable → correctif vérifié → règles d'or ».

Correctifs appliqués par [`scripts/07-corriger-et-verifier.sh`](../scripts/07-corriger-et-verifier.sh)
(journal [`07-correction-verification.txt`](../logs/07-correction-verification.txt)) :

| # | Correctif | Contrôle après correction |
|---|---|---|
| V1 | `chmod u-s /usr/bin/find` | `find` en `-rwxr-xr-x root:root`, 0 fichier SUID `find` |
| V2 | suppression de `/etc/sudoers.d/90-soc-awk` | `visudo -cf /etc/sudoers` OK ; `sudo -n` depuis `stagiaire` répond `a password is required` |
| V3 | `setcap -r /usr/bin/tar` | `getcap /usr/bin/tar` vide ; `tar` renvoie `Cannot stat: Permission denied` |
| V4 | suppression de `/etc/cron.d/soc-backup`, `chown -R root:root /opt/soc-tools`, `chmod 755` | script en `-rwxr-xr-x root:root` ; écriture depuis `stagiaire` refusée |

Recommandations générales : aucun interpréteur ou outil à fonction d'exécution
(`find`, `awk`, `less`, `vim`, `python`, `perl`, `tar`, `cp`…) ne doit porter
SUID root ni de capacité dangereuse ; les règles sudo doivent être limitées à
des commandes dédiées avec arguments contrôlés ; les tâches root ne doivent
jamais exécuter de script ou d'unité modifiable par un compte non privilégié.

## Fiche 7 — Journalisation et preuves

Chaque étape a été exécutée sur la VM et sa sortie brute conservée :

- [`logs/01-preparation-cible.txt`](../logs/01-preparation-cible.txt) : état
  initial, création du compte et des quatre mauvaises configurations, test
  d'accès direct refusé ;
- [`logs/02-enumeration.txt`](../logs/02-enumeration.txt) : énumération
  complète depuis `stagiaire` (sudo, SUID, capacités, cron, versions) ;
- [`logs/03-exploit-suid-find.txt`](../logs/03-exploit-suid-find.txt) à
  [`logs/06-exploit-cron-root.txt`](../logs/06-exploit-cron-root.txt) :
  exploitation des quatre voies avec `id`, drapeau et fichiers preuve ;
- [`logs/07-correction-verification.txt`](../logs/07-correction-verification.txt) :
  correctifs et rejeu en échec des quatre chemins ;
- captures `screenshots/01` à `06` : copies d'écran de la console VMware
  (800×600) produites par `bin/vmshot.py` à partir des scripts
  [`afficher-01`](../scripts/afficher-01-enumeration.sh) à
  [`afficher-06`](../scripts/afficher-06-correction.sh), qui exécutent les
  commandes en direct sur la VM.

Les journaux internes à la VM sont en UTC ; l'hôte et Paris sont en UTC+1 le
31 décembre 2026. Les captures 01 et 06 contiennent volontairement des messages
`Permission denied` : ils prouvent le refus d'accès depuis `stagiaire`.

## Fiche 8 — Tests et résultats

| Test | Résultat | Preuve |
|---|---|---|
| Accès direct de `stagiaire` au drapeau | ✅ refusé (`Permission denied`) | journal 01, capture 01 |
| Énumération des droits | ✅ `sudo -n -l` liste `awk`, SUID `find`, capacité `tar`, cron root modifiable | journal 02, capture 01 |
| Voie 1 — SUID `find` | ✅ `euid=0(root)`, écriture dans `/root`, drapeau lu | journal 03, capture 02 |
| Voie 2 — sudo `awk` | ✅ `uid=0(root)`, écriture dans `/root`, drapeau lu | journal 04, capture 03 |
| Voie 3 — capacité `tar` | ✅ archive 10 240 octets, drapeau extrait | journal 05, capture 04 |
| Voie 4 — cron root | ✅ fichier `root:root` créé au tick suivant, drapeau lu | journal 06, capture 05 |
| Correction V1 | ✅ SUID retiré, `find` rejoué en `uid=1001` + `Permission denied` | journal 07, capture 06 |
| Correction V2 | ✅ règle supprimée, `sudo` demande un mot de passe | journal 07, capture 06 |
| Correction V3 | ✅ capacité retirée, `tar` rejoué en échec | journal 07, capture 06 |
| Correction V4 | ✅ cron supprimé, script `root:root 755`, écriture refusée | journal 07, capture 06 |
| Contrôle final | ✅ 0 SUID `find`, 0 capacité `tar`, 0 règle sudo, 0 cron restant | journal 07 |

## Fiche 9 — Problèmes rencontrés et correctifs

| Problème | Cause | Correctif |
|---|---|---|
| Script 01 en code 1 | Dernier test volontairement en échec (`cat` du fichier root depuis `stagiaire`) propagé par `pipefail` | Journal conservé et documenté ; les quatre configurations sont vérifiées dans la sortie |
| `stat: cannot statx '/root/flag-soc.txt': Permission denied` dans la première capture 04 | `stat` traverse `/root` (700) avant de lire le fichier ; le compte n'a pas cette permission | Ligne remplacée par une description statique (`600 root:root, /root en 700`) et capture 04 refaite |
| `sudo -n -l` demandait un mot de passe lors de la préparation | Aucune règle `NOPASSWD` n'existait encore pour `stagiaire` | Règle `90-soc-awk` créée avant l'énumération ; `sudo -n -l` liste ensuite la règle sans mot de passe |
| Sortie de `getcap -r /` trop chargée | Capacités légitimes de snap et du système (`ping`, `mtr-packet`, `snap-confine`, `gst-ptp-helper`) | Filtrage sur `/usr/bin/(tar\|ping\|mtr)` dans la capture 01 |
| Attente du cron | cron ne lit la table qu'au tick de la minute ; payload posé à 19:04:36, exécuté à 19:05:01 | Boucle d'attente de 75 s et délai de capture de 78 s ; heure du fichier et ligne de log vérifiées |

## Fiche 10 — Conclusion, limites et suite

Les quatre élévations de privilèges sont prouvées de bout en bout : depuis un
compte sans aucun groupe ni droit sudo (`stagiaire`, uid 1001), chacune des
quatre voies donne un accès root effectif ou une lecture du fichier réservé à
root. La correction inverse les quatre configurations et le rejeu confirme que
les quatre chemins échouent. Le projet démontre donc à la fois l'exploitation
et la remédiation, avec des journaux et des captures reproductibles.

Limites :

- la VM est volontairement vulnérable et isolée ; aucune cible réelle n'est
  concernée ;
- seules quatre mauvaises configurations classiques sont couvertes ; les
  élévations par noyau, par conteneur, par `systemd` mal configuré ou par
  variables d'environnement n'ont pas été testées ;
- aucun outil automatisé de type LinPEAS n'a été utilisé : l'énumération est
  scriptée et lisible ;
- la VM a été restaurée depuis son instantané de base après collecte, donc les
  fichiers preuve créés dans `/root` ne persistent pas.

Suite recommandée : ajouter dans une VM séparée des scénarios de tâche
planifiée systemd avec chemin relatif, de `PATH` détourné et de variable
d'environnement sudo, puis instrumenter `auditd` pour détecter l'écriture dans
`/root`, les appels `sudo` et les exécutions cron afin de relier l'offensif à
la détection.
