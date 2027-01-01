# Détecter une élévation de privilèges Linux avec auditd et des règles

## Objectif

Partir d'un compte Linux non privilégié (`stagiaire`, uid 1001) sur
`lab-linux-04`, y exécuter une chaîne réelle d'élévation de privilèges et de
persistance (binaire SUID, règle sudoers déposée, compte créé, tâche cron,
capacité fichier, tentative de module noyau, altération des règles d'audit),
puis **prouver que des règles `auditd` bien choisies détectent chacun de ces
comportements**, avec l'identité réelle de l'utilisateur (`auid=1001`) et des
preuves horodatées exploitables (`ausearch`, `aureport`, journal de détection
structuré). Les règles sont affinées après un premier passage trop bruyant,
le journal est figé avant analyse, puis les artefacts sont retirés et
l'audit reste opérationnel.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | VMware Workstation 17, réseau NAT `vmnet8` 192.168.99.0/24, instantané de référence `base-propre-2026-11-15` |
| VM cible | `lab-linux-04` (192.168.99.14), Ubuntu 22.04.5 LTS, noyau `5.15.0-203-generic`, 2 vCPU, 3,8 Gio de RAM, disque 9,8 Go |
| Audit | paquet `auditd 1:3.0.7-1ubuntu0.1` installé et activé pendant le projet (`auditd.service` active/enabled, `enabled 1`, `lost 0`) |
| Compte testé | `stagiaire` (uid 1001, gid 1001), clé publique SSH copiée depuis `test`, mot de passe verrouillé, aucun droit sudo |
| Porte d'entrée | `/opt/soc-tools/suid-backdoor`, copie de `/bin/bash` en `-rwsr-xr-x root:root` (préparée avant le scénario) |
| Règles | [`configs/55-soc-privileges.rules`](configs/55-soc-privileges.rules) : 19 règles actives, 11 clés |
| Journal figé | `/var/log/audit/scenario-518.log` : 543 lignes, 132 565 octets, 126 événements clés, SHA-256 `bf01434f65b6e7db86553faa50ec0f484541c5226aae153441a8171a4f2ec0d6` |
| Horodatage | VM en UTC ; hôte en WAT (UTC+1) : les journaux affichent 03:39 UTC pour 04:39 WAT |
| Cadre | laboratoire local isolé, VM restaurée sur l'instantané de base après le projet |

## Architecture

![Schéma : chaîne stagiaire → binaire SUID → persistance → règles auditd → journal de détection → nettoyage](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg).

Le scénario se déroule en trois temps :

1. **Préparer et armer** : installer `auditd`
   ([`scripts/01-installer-auditd.sh`](scripts/01-installer-auditd.sh)),
   créer `stagiaire` et le binaire SUID de démonstration
   ([`scripts/02-preparer-cible.sh`](scripts/02-preparer-cible.sh)), déployer
   les règles `55-soc-privileges.rules`
   ([`scripts/03-deployer-regles.sh`](scripts/03-deployer-regles.sh)).
2. **Jouer la chaîne et la tracer** : la simulation exécutée depuis une
   session SSH `stagiaire` (loginuid 1001) tente `sudo -n id` (refusé), exécute
   le binaire SUID (`euid=0`), puis dépose règle sudoers, compte `support`,
   cron `/etc/cron.d/soc-update`, capacité `cap_setuid+ep` sur
   `/opt/soc-tools/cap-id`, module `insmod` invalide, règle d'audit factice et
   `setpriv` ([`scripts/04-simuler-attaques.sh`](scripts/04-simuler-attaques.sh)).
3. **Figer, détecter, nettoyer** : rotation et copie gelée
   ([`scripts/05-figer-journal.sh`](scripts/05-figer-journal.sh)), requêtes
   `ausearch`/`aureport` ([`scripts/06-requetes-ausearch.sh`](scripts/06-requetes-ausearch.sh)),
   transformation du journal en **journal de détection** lisible
   ([`scripts/07-journal-detection.sh`](scripts/07-journal-detection.sh)),
   puis retrait des artefacts et contre-vérification
   ([`scripts/08-nettoyer-et-verifier.sh`](scripts/08-nettoyer-et-verifier.sh)).

Les 11 clés couvrent trois familles : exécution et changement d'identité
(`priv_suid_exec`, `priv_cred_change`, `priv_cap_change`), fichiers sensibles
et persistance (`sudoers_mod`, `identity_mod`, `pam_mod`, `cron_mod`,
`kernel_module`, `audit_tamper`, `perm_mod`, `xattr_mod`).

## Étapes clés

1. **Installer `auditd`** ([`scripts/01-installer-auditd.sh`](scripts/01-installer-auditd.sh),
   [journal 01](logs/01-installation-auditd.txt)) : avant installation,
   `auditctl`/`ausearch`/`auditd` absents et service inactif ; après
   `apt-get install auditd 1:3.0.7-1ubuntu0.1`, service `active / enabled`,
   moteur `enabled 1`, `pid 2137`, `lost 0`.
2. **Préparer la cible** ([`scripts/02-preparer-cible.sh`](scripts/02-preparer-cible.sh),
   [journal 02](logs/02-preparation-cible.txt)) : `stagiaire` créé (uid/gid
   1001) avec la clé publique de `test`, mot de passe verrouillé ; binaire
   `/opt/soc-tools/suid-backdoor` en `-rwsr-xr-x root:root`
   (SHA-256 `59474588…`). Contrôles depuis `stagiaire` : `sudo -n id` →
   `a password is required` (code 1), exécution du SUID → `euid=0(root)`.
3. **Déployer les règles** ([`scripts/03-deployer-regles.sh`](scripts/03-deployer-regles.sh),
   [journal 03](logs/03-deploiement-regles.txt)) : fichier
   `55-soc-privileges.rules` (2 136 octets, `640 root:root`) chargé par
   `augenrules --load`, 19 règles actives après nettoyage des premières règles
   trop larges, marqueur `USER text=DEBUT-SCENARIO-518` posé via
   `auditctl -m` puis relu par `ausearch --input`.
4. **Simuler la chaîne d'élévation** ([`scripts/04-simuler-attaques.sh`](scripts/04-simuler-attaques.sh),
   [journal 04](logs/04-simulation-attaques.txt)) : session SSH `stagiaire`
   (`loginuid 1001`) ; `sudo -n id` refusé ; `suid-backdoor` donne `euid=0` ;
   depuis le shell SUID, dépôt de `/etc/sudoers.d/90-support`
   (`support ALL=(ALL) NOPASSWD: ALL`, `visudo -cf` OK), création de
   `support` (uid 1002), `/etc/cron.d/soc-update`, `setuid(0)` Python,
   `setcap cap_setuid+ep /opt/soc-tools/cap-id`, échec `insmod`
   (`Invalid module format`), `/etc/audit/rules.d/99-tamper.rules`,
   `setpriv` ; contrôle final : `runuser -u support -- sudo -n id` renvoie
   `uid=0(root)`.
5. **Figer le journal** ([`scripts/05-figer-journal.sh`](scripts/05-figer-journal.sh),
   [journal 05](logs/05-sauvegarde-journal.txt)) : `service auditd rotate`,
   copie `/var/log/audit/scenario-518.log` (543 lignes, 132 565 octets,
   `640 root:adm`), SHA-256 relevé, synthèse `aureport --key --summary`.
6. **Interroger le journal** ([`scripts/06-requetes-ausearch.sh`](scripts/06-requetes-ausearch.sh),
   [journal 06](logs/06-requetes-ausearch.txt)) : `aureport --input … --auth
   --summary` et `ausearch --input … -k <clé> -i` pour chaque clé ; 126
   événements clés au total, dont 103 attribués à `auid=1001` et 23 à
   l'administration (`auid=1000`).
7. **Produire le journal de détection** ([`scripts/07-journal-detection.sh`](scripts/07-journal-detection.sh),
   [journal 07](logs/07-journal-detection.txt)) : script Python embarqué
   (wrapper `.sh`) qui relit le journal figé, associe les `PATH` aux
   événements `SYSCALL`, regroupe par clé et par `auid`, donne un verdict par
   scénario. Résultat : **10/10 scénarios détectés** sur `auid=1001`, plage
   `03:39:15 → 03:39:16 UTC`. Modes disponibles : `complet`, `resume`, ou une
   clé précise.
8. **Nettoyer et vérifier** ([`scripts/08-nettoyer-et-verifier.sh`](scripts/08-nettoyer-et-verifier.sh),
   [journal 08](logs/08-nettoyage-verification.txt)) : suppression de
   `suid-backdoor`, `cap-id`, `90-support`, `soc-update`, `99-tamper.rules`,
   `/tmp/evil.ko`, `/tmp/soc-cron-run.txt` et du compte `support` ;
   contre-vérification depuis `stagiaire` : `sudo -n id` refusé, binaire
   disparu ; `auditd` toujours `active / enabled`, 19 règles, `lost 0`,
   journal figé inchangé (même SHA-256).
9. **Captures de console** : six captures 800×600 prises sur la console de la
   VM via `bin/vmshot.py` et les scripts `afficher-01` à `afficher-06`, qui
   rejouent les contrôles en direct (pas de sortie reconstituée).

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![Règles chargées](screenshots/01-regles-auditd.png) | `auditctl -l` : 19 règles actives, 11 clés ; `enabled=1`, `backlog_limit=8192`, `lost=0` ; filtres `uid!=euid`, `euid=0`, `success=1` et montres `wa` sur sudoers, passwd/shadow/group, cron, audit |
| ![Artefacts simulés](screenshots/02-attaques-simulees.png) | État laissé par `stagiaire` : `suid-backdoor` exécuté donne `euid=0(root)` alors que `sudo` direct est refusé ; `90-support`, compte `support`, cron `soc-update`, règle `99-tamper.rules`, capacité `cap-id` ; racine obtenue via `support` → `uid=0(root)` |
| ![Détection SUID](screenshots/03-detection-suid.png) | `ausearch --input scenario-518.log -k priv_suid_exec --format text` : les 22 exécutions `stagiaire` tracées (`sudo`, `suid-backdoor`, `id`, `chmod`, `visudo`, `useradd`, `python3`, `setcap`, `insmod`, `setpriv`…), dont `stagiaire, acting as support, executed /usr/bin/sudo` |
| ![Détection fichiers](screenshots/04-detection-fichiers.png) | Par clé : `sudoers_mod` (création + `chmod` de `90-support`), `identity_mod` (8 ouvertures/renommées par `useradd`), `cron_mod` (dépôt de `soc-update`), `kernel_module` (`insmod`), `audit_tamper` (`99-tamper.rules`), `xattr_mod` (`setcap`) |
| ![Journal de détection](screenshots/05-journal-detection.png) | Sortie résumé de `07-journal-detection.sh` : 103 événements `auid=1001`, 23 administration, compteurs par clé, **Verdict : 10/10 scénarios détectés** |
| ![Nettoyage et preuve](screenshots/06-nettoyage-preuve.png) | Après nettoyage : `sudoers.d` et `cron.d` propres, `support` inconnu, backdoor absente, `sudo` refusé, `auditd active/enabled`, 19 règles, journal figé conservé et `aureport` toujours exploitable |

**Détection par clé** (journal figé, `auid=1001` / administration `auid=1000`) :

| Clé | Total | auid 1001 | auid 1000 | Comportement observé (auid 1001) |
|---|---:|---:|---:|---|
| `priv_suid_exec` | 23 | 22 | 1 | `suid-backdoor`×4, `id`×3, `sudo`×2, descendance du shell SUID |
| `priv_cred_change` | 46 | 25 | 21 | changements `setresuid`/`setresgid` par `sudo`×20, `setreuid` sshd×3, systemd×1, session SUID |
| `priv_cap_change` | 6 | 5 | 1 | `setpriv`×3, `setcap`×1, `sudo`×1 |
| `sudoers_mod` | 2 | 2 | 0 | ouverture de `/etc/sudoers.d/90-support` + `chmod 440` |
| `identity_mod` | 8 | 8 | 0 | `useradd` : `/etc/passwd`, `group`, `gshadow`, `shadow` + renommées |
| `cron_mod` | 3 | 3 | 0 | dépôt de `/etc/cron.d/soc-update` + `chmod` |
| `kernel_module` | 1 | 1 | 0 | `insmod /tmp/evil.ko` (échec `Invalid module format`, tentative tracée) |
| `audit_tamper` | 1 | 1 | 0 | écriture de `/etc/audit/rules.d/99-tamper.rules` |
| `xattr_mod` | 1 | 1 | 0 | `setcap cap_setuid+ep` sur `cap-id` |
| `perm_mod` | 35 | 35 | 0 | `chown`/`chmod` de `useradd` et du dépôt cron |
| `pam_mod` | 0 | 0 | 0 | clé armée mais non déclenchée : le scénario ne modifie pas `/etc/pam.d` |

**Chronologie mesurée** (horodatages internes à la VM, UTC ; ajouter 1 h pour
l'hôte en WAT)

| Étape | Heure UTC | Résultat observé | Preuve |
|---|---|---|---|
| Installation | 03:31:04 → 03:31:50 | `auditd 1:3.0.7-1ubuntu0.1` installé, `active / enabled`, `enabled 1` | [journal 01](logs/01-installation-auditd.txt) |
| Préparation | 03:33:33 | `stagiaire` uid 1001, SUID `euid=0`, `sudo` refusé (code 1) | [journal 02](logs/02-preparation-cible.txt) |
| Règles | 03:38:47 | 19 règles actives, 11 clés, marqueur `DEBUT-SCENARIO-518` | [journal 03](logs/03-deploiement-regles.txt) |
| Simulation | 03:39:15 → 03:39:16 | Chaîne complète exécutée en 1 s, `support` obtient `uid=0(root)` | [journal 04](logs/04-simulation-attaques.txt) |
| Gel du journal | 03:39:41 | 543 lignes, 132 565 octets, SHA-256 `bf01434f…` | [journal 05](logs/05-sauvegarde-journal.txt) |
| Requêtes | 03:40:10 | 126 événements clés, `ausearch` non vide pour les 10 clés déclenchées | [journal 06](logs/06-requetes-ausearch.txt) |
| Journal de détection | 03:41:06 | 10/10 scénarios détectés sur `auid=1001` | [journal 07](logs/07-journal-detection.txt) |
| Nettoyage | 03:44:17 | Artefacts retirés, `sudo` refusé, backdoor absente, audit intact | [journal 08](logs/08-nettoyage-verification.txt) |

Le détail par comportement attendu, avec mécanisme, preuve, limite et
recommandation, est dans [`rapport/audit.md`](rapport/audit.md) (10 fiches).
Les scripts sont dans [`scripts/`](scripts/) et le fichier de règles dans
[`configs/55-soc-privileges.rules`](configs/55-soc-privileges.rules).

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| `ausearch` et `aureport` renvoyaient `<no matches>` malgré des événements présents | Sur cette VM, les outils n'exploitaient pas le journal courant sans fichier explicite ; la première exécution de `03-deployer-regles.sh` s'est terminée en code 1 à cause du relevé `ausearch` | Toutes les requêtes utilisent `--input /var/log/audit/audit.log` ou `--input /var/log/audit/scenario-518.log` ; le script 03 a été corrigé et rejoué (code 0) |
| Première version des règles trop bruyante et peu ciblée | `priv_cred_change` captait aussi les changements d'identité normaux de `sshd`/`systemd` (68 événements pour `auid=1001`) ; `priv_suid_exec` suivait toute la descendance du shell ; la clé `priv_sgid_exec` n'était jamais déclenchée | Suppression de `priv_sgid_exec`, ajout de `-C uid!=euid` et `-F success=1` sur `priv_suid_exec`, `priv_cred_change` et `priv_cap_change` ; jeu final de 19 règles et 11 clés, revalidé par un second scénario tracé |
| `ls /etc/audit/rules.d/99-tamper.rules` depuis `stagiaire` → `Permission denied` | Le répertoire `/etc/audit/rules.d` n'est pas lisible par `stagiaire`, même si le fichier déposé lui appartient | La vérification passe par le shell SUID (`suid-backdoor -p -c stat …`) dans le script 04, qui relève `-rw-rw-r-- root:stagiaire` |
| `su -s /bin/bash support -c "sudo -n id"` depuis le shell SUID redemandait un mot de passe | `su` réinitialise l'environnement et la règle sudo n'était pas évaluée comme attendu (`Authentication failure`) | Remplacé par `setpriv --reuid=0 --regid=0 --clear-groups runuser -u support -- sudo -n id`, qui prouve la persistance avec `uid=0(root)` |
| Journal `audit.log` volumineux et mêlé à l'activité d'administration | Les règles actives tracent aussi les sessions `test` (`auid=1000`) et chaque `sudo` | Rotation `service auditd rotate` juste avant le scénario, copie figée `scenario-518.log`, analyse ciblée sur `auid=1001` ; les 23 événements d'administration sont comptés à part |
| `auditd --version` et `auditctl --version` non reconnus | Les binaires `auditd 3.0.7` n'exposent pas ces options | La version est relevée par `dpkg-query -W` ; le journal 01 conserve la sortie brute des options refusées |
| `bin/vmexec.py` n'appliquait `sudo` qu'à la première commande | Le préfixe sudo précède le script, pas d'éventuels arguments placés après lui | Les scripts sont autonomes (wrapper `.sh` + Python embarqué) ; pour tester le mode `resume` de `07-journal-detection.sh`, exécution directe par SSH avec `sudo bash` |
| `07-journal-detection.sh` tronquait les sorties console | Lignes > 98 colonnes coupées à droite sur la console 800×600 | Ajout des modes `resume` / `cle` et d'un format ASCII compact pour les captures ; le mode `complet` reste dans `logs/07-journal-detection.txt` |
| `userdel: support mail spool (/var/mail/support) not found` | Boîte mail jamais créée pour le compte de test | Message bénin, journalisé tel quel ; le compte est bien supprimé (`id: no such user`) |

## Durée et publication

- Durée : environ 30 minutes de travail effectif le 1er janvier 2027
  (04:30–05:00 WAT) : installation d'`auditd`, préparation de la cible,
  premier jet de règles et ajustement, simulation, gel et analyse du journal,
  captures, nettoyage, rédaction.
- La VM `lab-linux-04` a été remise sur l'instantané `base-propre-2026-11-15`
  puis arrêtée ; aucune VM laissée allumée.
- Publication : 1er janvier 2027 sur `main` du dépôt privé `sysadmin-lab`
  (branche dédiée, PR et CI verte).
- Auteur : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- Suite possible : ajouter une règle PAM effectivement déclenchée (modification
  de `/etc/pam.d`), brancher les alertes `auditd` sur un SIEM (Wazuh du projet
  11-538) et tester la même chaîne depuis un compte avec `auid` non
  immuable pour comparer la qualité d'attribution.
