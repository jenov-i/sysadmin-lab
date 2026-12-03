# Réaliser une élévation de privilèges sur une VM Linux volontairement vulnérable

## Objectif

Partir d'un compte Linux sans aucun privilège (`stagiaire`, uid 1001) sur une
VM volontairement mal configurée et **prouver quatre chemins indépendants
jusqu'à root** : binaire `find` en SUID, règle `sudo` sur `awk`, capacité
`cap_dac_read_search` sur `tar` et script de sauvegarde root modifiable exécuté
par cron. Chaque voie est exécutée en conditions réelles, écrit ou lit une
preuve normalement réservée à root, puis les quatre vulnérabilités sont
corrigées et rejouées en échec. Tout se passe dans une VM jetable du
laboratoire : aucune cible réelle, aucune donnée personnelle.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | VMware Workstation 17, réseau NAT `vmnet8` 192.168.99.0/24, instantané de référence `base-propre-2026-11-15` |
| VM cible | `lab-linux-04` (192.168.99.14), Ubuntu 22.04.5 LTS, noyau `5.15.0-204-generic`, 2 vCPU, 2 Gio de RAM, disque 9,8 Go |
| Compte attaquant | `stagiaire` (uid 1001, gid 1001, aucun groupe supplémentaire), accès SSH par clé publique uniquement, aucun droit sudo initial |
| Administration | compte `test` (sudo) réservé à la préparation et à la correction ; le compte `stagiaire` n'a jamais de privilège |
| Fichier preuve | `/root/flag-soc.txt`, mode `600`, propriétaire `root:root`, dans `/root` mode `700` |
| Outils en jeu | GNU findutils 4.8.0, GNU tar 1.34, sudo 1.9.9, cron actif, `setcap`/`getcap` (libcap2-bin) |
| Horodatage | VM en UTC ; l'hôte et Paris sont en UTC+1 le 31 décembre 2026 (les journaux VM affichent donc 19:04 pour 20:04 à Paris) |
| Cadre | laboratoire local isolé, VM destinée à être restaurée depuis l'instantané après les preuves |

Aucun autre service ni aucune autre VM n'est sollicité : le projet tient sur
une seule VM du parc, avec le compte non privilégié comme point de départ.

## Architecture

![Schéma : compte stagiaire, quatre chemins d'élévation vers root et correction](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg).

Le compte `stagiaire` sert de point de départ. Quatre portes ont été ouvertes
volontairement par [`scripts/01-preparer-cible.sh`](scripts/01-preparer-cible.sh) :

1. **SUID root sur `/usr/bin/find`** : `find` s'exécute avec l'euid 0 ; son
   option `-exec /bin/sh -p` lance un shell qui conserve l'euid root.
2. **sudo sans mot de passe sur `/usr/bin/awk`** : `awk` expose `system()`, qui
   exécute une commande arbitraire avec l'uid root hérité de sudo.
3. **Capacité `cap_dac_read_search=ep` sur `/usr/bin/tar`** : `tar` contourne
   les contrôles de lecture et de traversée des répertoires (`/root` en 700,
   fichier en 600).
4. **Script cron root modifiable** : `/etc/cron.d/soc-backup` exécute toutes
   les minutes `/opt/soc-tools/backup.sh`, propriété de `stagiaire:stagiaire`
   en mode `775` ; le compte peut y injecter des commandes exécutées en root.

La cible commune est le fichier preuve `/root/flag-soc.txt`. La sortie de secours
est la correction : retrait du SUID, suppression de la règle sudo, retrait de la
capacité, suppression du cron et remise du script en `root:root 755`.

## Étapes clés

1. **Préparer la cible** ([`scripts/01-preparer-cible.sh`](scripts/01-preparer-cible.sh),
   [journal 01](logs/01-preparation-cible.txt)) : relever l'état initial
   (`find` non SUID, `tar` sans capacité, `stagiaire` inexistant), créer le
   fichier preuve en `600 root:root`, créer `stagiaire` avec la clé publique
   SSH, puis appliquer les quatre mauvaises configurations. Le test d'accès
   direct depuis `stagiaire` renvoie bien `Permission denied`.
2. **Énumérer depuis le compte non privilégié**
   ([`scripts/02-enumeration.sh`](scripts/02-enumeration.sh),
   [journal 02](logs/02-enumeration.txt)) : `id`, échec de lecture de
   `/root/flag-soc.txt`, `sudo -n -l` qui montre la règle `awk`, liste des
   fichiers SUID dont `/usr/bin/find`, `getcap -r /` dont
   `/usr/bin/tar cap_dac_read_search=ep`, règle cron et droits du script.
3. **Voie 1 — SUID `find`**
   ([`scripts/03-exploit-suid-find.sh`](scripts/03-exploit-suid-find.sh),
   [journal 03](logs/03-exploit-suid-find.txt)) : `find . -maxdepth 0 -exec
   /bin/sh -p -c ...` donne `euid=0(root)`, écrit
   `/root/preuve-suid-find.txt` et lit le drapeau.
4. **Voie 2 — sudo `awk`**
   ([`scripts/04-exploit-sudo-awk.sh`](scripts/04-exploit-sudo-awk.sh),
   [journal 04](logs/04-exploit-sudo-awk.txt)) : `sudo -n /usr/bin/awk 'BEGIN {
   system("id; ...") }'` donne `uid=0(root)`, écrit
   `/root/preuve-sudo-awk.txt` et lit le drapeau.
5. **Voie 3 — capacité `tar`**
   ([`scripts/05-exploit-capacite-tar.sh`](scripts/05-exploit-capacite-tar.sh),
   [journal 05](logs/05-exploit-capacite-tar.txt)) : `tar -cf` crée une archive
   de `/root/flag-soc.txt` (10 240 octets) puis `tar -xOf` en extrait le
   contenu vers la sortie standard, malgré `/root` en 700.
6. **Voie 4 — cron root modifiable**
   ([`scripts/06-exploit-cron-root.sh`](scripts/06-exploit-cron-root.sh),
   [journal 06](logs/06-exploit-cron-root.txt)) : ajout de deux lignes dans
   `/opt/soc-tools/backup.sh` (copie du drapeau vers `/tmp/soc-cron-flag.txt`
   et `chmod 644`), attente du passage de cron à la minute suivante, lecture
   du fichier créé par `root:root`, puis restauration du script d'origine.
7. **Corriger et contre-vérifier**
   ([`scripts/07-corriger-et-verifier.sh`](scripts/07-corriger-et-verifier.sh),
   [journal 07](logs/07-correction-verification.txt)) : `chmod u-s
   /usr/bin/find`, suppression de `/etc/sudoers.d/90-soc-awk` (contrôle
   `visudo -cf /etc/sudoers`), `setcap -r /usr/bin/tar`, suppression de
   `/etc/cron.d/soc-backup` et remise de `/opt/soc-tools` en `root:root 755`.
   Les quatre chemins sont rejoués depuis `stagiaire` : `id` reste uid 1001,
   `cat` est refusé, `sudo` demande un mot de passe, `tar` échoue et le script
   cron n'est plus modifiable.
8. **Captures de console** : six captures 800×600 prises sur la console de la
   VM le 31 décembre 2026 via `bin/vmshot.py` et les scripts
   [`afficher-01`](scripts/afficher-01-enumeration.sh) à
   [`afficher-06`](scripts/afficher-06-correction.sh), qui rejouent les
   commandes en direct depuis `stagiaire` (et non des copies d'écran
   reconstituées).

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![Énumération](screenshots/01-enumeration.png) | Vue depuis `stagiaire` : `uid=1001` ; `cat /root/flag-soc.txt` → `Permission denied` ; `(ALL) NOPASSWD: /usr/bin/awk` ; `-rwsr-xr-x /usr/bin/find` ; `/usr/bin/tar cap_dac_read_search=ep` ; cron `* * * * * root /opt/soc-tools/backup.sh` et script `stagiaire:stagiaire` en `-rwxrwxr-x` |
| ![SUID find](screenshots/02-suid-find.png) | Voie 1 : avant `uid=1001(stagiaire)`, binaire `-rwsr-xr-x root:root /usr/bin/find`, puis shell `euid=0(root)`, drapeau `SOC{562-escalade-root-prouvee}` lu et fichier preuve `preuve SUID find 2026-12-31T19:04:32+00:00` écrit dans `/root` |
| ![sudo awk](screenshots/03-sudo-awk.png) | Voie 2 : règle `(ALL) NOPASSWD: /usr/bin/awk`, commande `sudo -n /usr/bin/awk 'BEGIN { system("id; cat /root/flag-soc.txt") }'` → `uid=0(root) gid=0(root)` et drapeau lu |
| ![Capacité tar](screenshots/04-capacite-tar.png) | Voie 3 : `getcap /usr/bin/tar` → `cap_dac_read_search=ep` ; `/root/flag-soc.txt` décrit comme illisible directement ; archive `10240 octets, stagiaire:stagiaire, mode 644` créée puis extraction `SOC{562-escalade-root-prouvee}` |
| ![Cron root](screenshots/05-cron-root.png) | Voie 4 : payload ajouté à 19:06:49 UTC, fichier `-rw-r--r-- root:root /tmp/soc-cron-flag2.txt` créé par le cron root, drapeau lu, dernière ligne du journal `2026-12-31T19:07:01+00:00 sauvegarde OK`, script restauré |
| ![Après correction](screenshots/06-apres-correction.png) | Après correctifs : `find` redevenu `-rwxr-xr-x`, `sudoers.d/90-soc-awk` et `cron.d/soc-backup` absents, `getcap tar` vide, script en `root:root` ; les quatre rejeux échouent (`uid=1001` + `Permission denied`, `sudo: a password is required`, `tar: Cannot stat: Permission denied`, `ecriture refusee`) |

**Chronologie mesurée** (horodatages internes à la VM, UTC ; ajouter 1 h pour
l'heure de Paris)

| Étape | Heure UTC | Résultat observé | Preuve |
|---|---|---|---|
| Préparation | 19:04:08 | 4 mauvaises configurations posées ; accès direct au drapeau refusé (`code 1` attendu) | [journal 01](logs/01-preparation-cible.txt) |
| Énumération | 19:04:21 | `sudo -n -l` liste `awk`, SUID `find`, capacité `tar`, cron root modifiable | [journal 02](logs/02-enumeration.txt), capture 01 |
| Voie 1 SUID `find` | 19:04:32 | `euid=0(root)`, fichier écrit dans `/root`, drapeau lu | [journal 03](logs/03-exploit-suid-find.txt), capture 02 |
| Voie 2 sudo `awk` | 19:04:33 | `uid=0(root)`, fichier écrit dans `/root`, drapeau lu | [journal 04](logs/04-exploit-sudo-awk.txt), capture 03 |
| Voie 3 capacité `tar` | 19:04:33 | archive 10 240 octets, drapeau extrait | [journal 05](logs/05-exploit-capacite-tar.txt), capture 04 |
| Voie 4 cron root | 19:04:36 → 19:05:01 | payload posé, fichier `root:root` créé au tick cron, drapeau lu, script restauré | [journal 06](logs/06-exploit-cron-root.txt), capture 05 |
| Correction et rejeu | 19:08:45 | 4 correctifs appliqués, 4 tentatives en échec, compteurs finaux à 0 | [journal 07](logs/07-correction-verification.txt), capture 06 |

Les journaux sont horodatés et conservés tels quels :

- [Préparation de la cible](logs/01-preparation-cible.txt)
- [Énumération locale](logs/02-enumeration.txt)
- [Exploitation SUID find](logs/03-exploit-suid-find.txt)
- [Exploitation sudo awk](logs/04-exploit-sudo-awk.txt)
- [Exploitation capacité tar](logs/05-exploit-capacite-tar.txt)
- [Exploitation cron root](logs/06-exploit-cron-root.txt)
- [Correction et contre-vérification](logs/07-correction-verification.txt)

Le détail, vulnérabilité par vulnérabilité (mécanisme, preuve, impact,
recommandation), est dans [`rapport/audit.md`](rapport/audit.md). Les
configurations vulnérables et la matrice de durcissement sont dans
[`configs/`](configs/).

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| Le script de préparation se termine en code 1 | Sa dernière commande est le test volontaire `cat /root/flag-soc.txt` depuis `stagiaire`, qui échoue par conception avec `Permission denied` ; `set -o pipefail` propage ce code | Journal conservé avec `code 1` et documenté ici : les étapes 1 à 7 du script sont bien allées au bout (les 4 configurations sont en place et vérifiées dans la sortie) |
| La première capture 04 affichait `stat: cannot statx '/root/flag-soc.txt': Permission denied` | `stat` doit traverser `/root` (mode 700) pour lire les métadonnées du fichier, même si `tar` avec sa capacité sait le lire ensuite | La ligne fautive a été remplacée par une description fixe `600 root:root, /root en 700` ; capture 04 refaite, seules les sorties utiles restent |
| `sudo -n -l` répondait `a password is required` avant la pose de la règle | Sans entrée `NOPASSWD` le concernant, sudo demande le mot de passe pour lister les droits ; c'est le comportement normal | La règle `90-soc-awk` est créée avant l'énumération ; depuis `stagiaire`, `sudo -n -l` liste alors `(ALL) NOPASSWD: /usr/bin/awk` sans mot de passe (journal 02) |
| La sortie de `getcap -r /` est bruyante | Snap et le système exposent des capacités légitimes (`ping`, `mtr-packet`, `snap-confine`, `gst-ptp-helper`) | La capture 01 filtre sur `/usr/bin/(tar\|ping\|mtr)` et montre la ligne utile `/usr/bin/tar cap_dac_read_search=ep` |
| La voie cron ne produit rien immédiatement | cron ne lit la table qu'au tick suivant de la minute ; le payload posé à 19:04:36 n'a été exécuté qu'à 19:05:01 (capture 05 : 19:06:49 → 19:07:01) | Boucle d'attente de 75 s dans le script et délai de capture porté à 78 s ; fichier et log cron vérifiés après le tick |

## Durée et publication

- Durée : environ 25 minutes de travail effectif le 31 décembre 2026
  (20:00–20:25 heure de Paris) : préparation de la VM, énumération, quatre
  élévations et leurs journaux, captures, correction, rédaction.
- La VM `lab-linux-04` a été remise sur l'instantané
  `base-propre-2026-11-15` puis arrêtée ; aucune VM laissée allumée.
- Publication : 31 décembre 2026 sur `main` du dépôt privé `sysadmin-lab`
  (branche dédiée, PR et CI verte).
- Auteur : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- Suite possible : ajouter une voie par tâche planifiée systemd avec chemin
  relatif, tester un noyau volontairement vulnérable dans une VM séparée, puis
  brancher les journaux d'audit (`auditd`) pour détecter ces élévations.
