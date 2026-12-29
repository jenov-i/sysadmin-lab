# Écrire des règles de détection Sigma et les convertir pour un SIEM

## Objectif

Écrire **dix règles de détection Sigma** (format YAML ouvert, logsource Linux)
et prouver qu'elles fonctionnent sur de **vrais journaux** produits sur
`lab-linux-04` : échecs d'authentification SSH, tentative sur `root`, création
de compte local, ajout au groupe `sudo`, lecture de `/etc/shadow` via `sudo`,
modification de `sudoers`, tâche `cron`, clé `authorized_keys`, reverse shell
`/dev/tcp` et altération des règles `auditd`. Les journaux réels
(`auth.log`, `syslog`, `audit.log`) sont normalisés en événements JSONL, testés
avec **`sigma match`** sur un scénario d'attaque et sur une phase de
**contrôle bénigne** (zéro faux positif attendu), puis convertis avec
**`sigma convert`** vers deux requêtes SIEM : **Splunk SPL** et
**Elasticsearch Lucene**. Le scénario est entièrement nettoyé et la VM est
restaurée sur son instantané de référence.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | VMware Workstation 17, réseau NAT `vmnet8` 192.168.99.0/24, instantané de référence `base-propre-2026-11-15` |
| VM cible | `lab-linux-04` (192.168.99.14), Ubuntu 22.04.5 LTS, noyau `5.15.0-203-generic` |
| Chaîne Sigma | `sigma-cli 4.2.0`, `pysigma 2.6.0`, `pysigma-backend-splunk 3.3.0`, `pysigma-backend-elasticsearch 2.3.0` |
| Python de la chaîne Sigma | Python `3.12.16` dans `/home/test/sigma-venv` (créé avec `uv 0.14.0`, Python système 3.10.12 trop ancien) |
| Télémétrie | `auditd 1:3.0.7-1ubuntu0.1` (6 règles chargées), `sshd` et `rsyslog` actifs |
| Journaux réels | `/var/log/auth.log`, `/var/log/syslog`, `/var/log/audit/audit.log` (fenêtres entre marqueurs `soc512`) |
| Règles Sigma | 10 fichiers YAML dans [`configs/rules/`](configs/rules/), déployés dans `/opt/512-sigma/rules/` |
| Collecte auditd | [`configs/auditd-soc.rules`](configs/auditd-soc.rules) : 5 watches (`soc_sudoers` ×2, `soc_cron`, `soc_sshkeys`, `soc_audit`) + `execve` (`soc_exec`) |
| Conversions SIEM | [`configs/conversions/splunk.spl`](configs/conversions/splunk.spl) (10 requêtes) et [`configs/conversions/elasticsearch.lucene`](configs/conversions/elasticsearch.lucene) (10 requêtes) |
| Horodatage | VM en UTC ; hôte en WAT (UTC+1) : scénario du 1er janvier 2027 vers 11:42–11:45 UTC (12:42–12:45 WAT) |
| Cadre | laboratoire local isolé, aucune cible externe, aucun secret publié |

## Architecture

![Schéma : télémétrie réelle auth.log/auditd → JSONL normalisés → 10 règles Sigma → sigma match scénario/contrôle → conversion SPL et Lucene → nettoyage](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg).

La validation se déroule en quatre temps :

1. **Déployer la télémétrie** : dépôt des 10 règles Sigma dans
   `/opt/512-sigma/rules/`, chargement des règles `auditd` et repart d'un
   `audit.log` propre ([`scripts/01-installer-outils.sh`](scripts/01-installer-outils.sh),
   [`scripts/02-deployer-collecte.sh`](scripts/02-deployer-collecte.sh)).
2. **Produire de vrais journaux** : un scénario de 11 actions réelles encadré
   par les marqueurs `MARQUEUR-DEBUT-512` / `MARQUEUR-FIN-512`, puis une phase
   de commandes bénignes encadrée par `CONTROLE-DEBUT-512` /
   `CONTROLE-FIN-512` ([`scripts/03-generer-logs.sh`](scripts/03-generer-logs.sh)).
3. **Normaliser et tester** : parsing des fenêtres réelles en six fichiers
   JSONL (`builtin`, `process`, `file` × scénario/contrôle) par
   [`scripts/04-convertir-evenements.sh`](scripts/04-convertir-evenements.sh),
   puis `sigma match` sur les deux jeux et conversion SPL + Lucene par
   [`scripts/05-tester-sigma.sh`](scripts/05-tester-sigma.sh).
4. **Nettoyer et contre-vérifier** : suppression du compte et des fichiers du
   scénario, restauration de `authorized_keys`, contrôles `visudo`/`auditd`/
   `auditctl`, puis restauration de la VM
   ([`scripts/06-nettoyer-et-verifier.sh`](scripts/06-nettoyer-et-verifier.sh)).

## Étapes clés

1. **Installer la chaîne Sigma** ([`scripts/01-installer-outils.sh`](scripts/01-installer-outils.sh),
   [journal 01](logs/01-installation-outils.txt)) : Python système `3.10.12`
   incompatible avec `sigma-cli 4.x` ; installation de Python `3.12.16` via
   `uv` et d'un venv `/home/test/sigma-venv` (`sigma-cli 4.2.0`,
   `pysigma 2.6.0`, backends Splunk `3.3.0` et Elasticsearch `2.3.0`).
   Cibles disponibles : `splunk`, `lucene`, `eql`, `esql`, `elastalert`,
   `splunk_spl2`. `auditd 1:3.0.7-1ubuntu0.1`, `python3-pip`, `python3-venv`
   et `sshpass 1.09-1` sont présents.
2. **Déployer les 10 règles et la collecte** ([`scripts/02-deployer-collecte.sh`](scripts/02-deployer-collecte.sh),
   [journal 02](logs/02-deploiement-collecte.txt)) : les 10 YAML sont copiés
   dans `/opt/512-sigma/rules/` et convertis sans erreur (`10 requêtes`
   Splunk) ; `/etc/audit/rules.d/99-soc-512.rules` (497 octets, `640
   root:root`) charge 6 règles visibles dans `auditctl -l`.
   `auditctl -D`, arrêt/redémarrage de `auditd` et purge de `audit.log`
   donnent un journal vierge (`auditd` actif).
3. **Générer les journaux réels** ([`scripts/03-generer-logs.sh`](scripts/03-generer-logs.sh),
   [journal 03](logs/03-generation-journaux.txt), 11:42:40 → 11:43:04 UTC) :
   - 3 échecs SSH `test@127.0.0.1` (mot de passe aléatoire erroné via
     `sshpass`), 2 échecs `root@127.0.0.1`, 1 tentative `inconnu512` ;
   - `useradd -m -s /bin/bash soc-analyste` (uid 1001),
     `usermod -aG sudo soc-analyste` ;
   - `sudo cat /etc/shadow` depuis `test` ;
   - `/etc/sudoers.d/90-soc-512` (`NOPASSWD: ALL`, validé `visudo -cf`),
     `/etc/cron.d/512-soc-test`, commentaire `# audit-512-test` ajouté à
     `/home/test/.ssh/authorized_keys` ;
   - `bash -c 'echo > /dev/tcp/127.0.0.1/9'` (connexion refusée attendue),
     création de `/etc/audit/rules.d/99-test-512.rules`.
   Fenêtres extraites : `auth-scenario.log` 31 lignes / 3 393 octets,
   `syslog-scenario.log` 5 lignes / 379 octets, `audit-scenario.log`
   498 lignes / 109 359 octets ; contrôle : `auth-controle.log` 9 lignes /
   821 octets, `syslog-controle.log` 2 lignes / 124 octets,
   `audit-controle.log` 141 lignes / 28 603 octets.
4. **Normaliser en JSONL** ([`scripts/04-convertir-evenements.sh`](scripts/04-convertir-evenements.sh),
   [journal 04](logs/04-conversion-evenements.txt)) : les événements
   `auth.log`/`syslog` deviennent `builtin.jsonl` (36 scénario / 11 contrôle) ;
   les `execve` auditd réussis (`PROCTITLE` hexadécimal décodé en
   `CommandLine`, `exe` en `Image`) deviennent `process.jsonl` (50 / 18) ;
   les watches auditd (`PATH`, hors `PARENT`) deviennent `file.jsonl` (6 / 0).
   Les 6 entrées fichier réelles sont : `90-soc-512` (`create` + `normal`,
   `soc_sudoers`), `512-soc-test` (`create` + `normal`, `soc_cron`),
   `authorized_keys` (`normal`, `soc_sshkeys`), `99-test-512.rules`
   (`create`, `soc_audit`).
5. **Tester et convertir les 10 règles** ([`scripts/05-tester-sigma.sh`](scripts/05-tester-sigma.sh),
   [journal 05](logs/05-validation-conversion-test.txt)) :
   - **scénario** : 36 événements builtin → 10 correspondances sur 4 règles ;
     50 événements process → 2 correspondances sur 2 règles ; 6 événements
     file → 6 correspondances sur 4 règles. Total **18 correspondances,
     10/10 règles déclenchées** (`512-01` 6, `512-02` 2, `512-03` 1,
     `512-04` 1, `512-05` 1, `512-06` 2, `512-07` 2, `512-08` 1, `512-09` 1,
     `512-10` 1) ;
   - **contrôle bénin** : 11 événements builtin, 18 événements process,
     0 événement file → **0 correspondance, 0/10 règle** ;
   - **conversion** : 10 requêtes SPL (`configs/conversions/splunk.spl`,
     1 387 octets, SHA-256 `1969f6e6…`) et 10 requêtes Lucene
     (`configs/conversions/elasticsearch.lucene`, 1 405 octets, SHA-256
     `66ad2541…`).
6. **Nettoyer et contre-vérifier** ([`scripts/06-nettoyer-et-verifier.sh`](scripts/06-nettoyer-et-verifier.sh),
   [journal 06](logs/06-nettoyage-verification.txt)) : `userdel -r
   soc-analyste` (avertissement de boîte mail bénin), suppression de
   `90-soc-512`, `512-soc-test`, `99-test-512.rules` et de la ligne
   `# audit-512-test` ; `authorized_keys` reste `600 test:test`, 94 octets,
   1 clé publique ; `visudo -cf /etc/sudoers` OK ; `auditd` actif,
   6 règles chargées, 10 règles Sigma et 2 conversions conservées ; les
   preuves JSONL et journaux sont figés dans [`logs/preuves/`](logs/preuves/).
7. **Captures de console** : six captures 800×600 prises sur la console de
   `lab-linux-04` via `bin/vmshot.py` et les scripts `afficher-01` à
   `afficher-06`. Elles relisent les journaux réels, les règles et les
   correspondances conservées sur la VM.

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![Outils Sigma](screenshots/01-outils-sigma.png) | `sigma-cli 4.2.0` avec Python `3.12.16`, `pysigma 2.6.0`, backends Splunk `3.3.0` et Elasticsearch `2.3.0`, `auditd 1:3.0.7` actif et 6 règles chargées, `sshd`/`rsyslog` actifs, 10 règles YAML et 6 fichiers JSONL |
| ![Règles Sigma](screenshots/02-regles-sigma.png) | Les 10 règles avec niveau (`medium`/`high`), répartition `4 syslog/auth · 2 process_creation · 4 file_event`, extrait YAML de `512-04` (`Image|endswith /usermod` et `CommandLine|contains sudo/wheel/admin`) |
| ![Journaux réels](screenshots/03-journaux-reels.png) | Tailles réelles des fenêtres (`auth` 31 l / `audit` 498 l, contrôle 9 l / 141 l), extraits `sshd`, `useradd`, `usermod`, `sudo COMMAND=…/etc/shadow`, watches auditd (`90-soc-512`, `512-soc-test`, `authorized_keys`, `99-test-512.rules`) et `execve` `/dev/tcp` |
| ![Test sigma match](screenshots/04-test-sigma.png) | Synthèse `sigma match` : 10 lignes, `Scen` 6/2/1/1/1/2/2/1/1/1, `Ctrl` 0 partout, total **18 correspondances scénario · 0 contrôle · 10/10 OK** |
| ![Conversions SIEM](screenshots/05-conversions-siem.png) | Compteurs et SHA-256 des conversions, les 10 requêtes SPL complètes (lignes longues repliées) et deux exemples Lucene (`512-04`, `512-09`) |
| ![Nettoyage preuve](screenshots/06-nettoyage-preuve.png) | `soc-analyste` absent, trois fichiers `absent`, `authorized_keys` 0 commentaire / 1 clé / `600 test:test`, `visudo` OK, `auditd` actif 6 règles, 10 règles Sigma et 2 conversions conservées |

**Synthèse mesurée** :

| Indicateur | Valeur observée |
|---|---|
| Règles Sigma | **10** (`512-01` à `512-10`), statut `test`, tags ATT&CK, UUID stables |
| Logsources | 4 `syslog/auth` (`keywords`), 2 `process_creation`, 4 `file_event` |
| Règles auditd | **6** : 5 watches (`soc_sudoers` ×2, `soc_cron`, `soc_sshkeys`, `soc_audit`) + `execve` (`soc_exec`) |
| Fenêtres réelles | scénario `31` lignes auth + `5` syslog + `498` audit ; contrôle `9` + `2` + `141` |
| Événements JSONL | scénario `36` builtin + `50` process + `6` file ; contrôle `11` + `18` + `0` |
| Correspondances scénario | **18** · **10/10** règles déclenchées |
| Correspondances contrôle | **0** · **0/10** règle |
| Conversion Splunk SPL | **10/10** requêtes · `1 387` octets · SHA-256 `1969f6e6f43e53a150692dacff34e12f4d2d8369a589d208d9f95c0f58ca2bba` |
| Conversion Elasticsearch Lucene | **10/10** requêtes · `1 405` octets · SHA-256 `66ad2541a67cc40010e6a4f965107db5759d2cd2f02fd73a3bde25093792218b` |
| Nettoyage | compte et 3 fichiers supprimés, `authorized_keys` restauré, `visudo` OK, `auditd` actif |

**Chronologie mesurée** (horodatages internes aux VM, UTC ; ajouter 1 h pour
l'hôte en WAT) :

| Étape | Heure UTC | Résultat observé | Preuve |
|---|---|---|---|
| Installation des outils | 11:40:40 → 11:40:45 | `sigma-cli 4.2.0` + Python 3.12.16, auditd actif | [journal 01](logs/01-installation-outils.txt) |
| Déploiement règles + auditd | 11:42:33 → 11:42:36 | 10 règles Sigma, 6 règles auditd, `audit.log` vierge | [journal 02](logs/02-deploiement-collecte.txt) |
| Scénario réel | 11:42:40 → 11:43:00 | 11 actions, fenêtres extraites (`auth` 31 l, `audit` 498 l) | [journal 03](logs/03-generation-journaux.txt) |
| Contrôle bénin | 11:43:01 → 11:43:03 | commandes `id`, `uname`, `df`, `ls`, `cat`, `sudo whoami` | [journal 03](logs/03-generation-journaux.txt) |
| Normalisation JSONL | 11:43:34 | 6 fichiers JSONL (84 scénario, 29 contrôle) | [journal 04](logs/04-conversion-evenements.txt) |
| Test + conversion SIEM | 11:44:49 → 11:44:57 | 18 correspondances scénario, 0 contrôle, 10 SPL + 10 Lucene | [journal 05](logs/05-validation-conversion-test.txt) |
| Nettoyage et contrôle | 11:45:21 | état propre, `auditd` actif, preuves conservées | [journal 06](logs/06-nettoyage-verification.txt) |

**Preuves figées** (copiées depuis la VM dans [`logs/preuves/`](logs/preuves/)) :

| Fichier | Taille | SHA-256 |
|---|---|---|
| [`auth-scenario.log`](logs/preuves/auth-scenario.log) | 3 393 octets (31 l.) | `d5c1152c6a09528791f63b636f25e18461d2e5aaed6ea35aab59432f43e2b76b` |
| [`audit-scenario.log`](logs/preuves/audit-scenario.log) | 109 359 octets (498 l.) | `2ae64b138bd9e4445e9187b3ca3b68d6a6ff873d4e644adf7a5e2066ded6abe5` |
| [`auth-controle.log`](logs/preuves/auth-controle.log) | 821 octets (9 l.) | `50132c98b68cecf24623c2489fc40d48902ba87c2b21f21c9763d3f932f3fafe` |
| [`audit-controle.log`](logs/preuves/audit-controle.log) | 28 603 octets (141 l.) | `742ce51f167d22063ba47ecd9a4d6eb01402890b8bec0f5b087631d0c4b77f97` |

Le détail en 10 fiches (contexte, cible, installation, collecte, scénario,
normalisation, règles, tests, conversions, limites et nettoyage) est dans
[`rapport/audit.md`](rapport/audit.md). Les scripts sont dans
[`scripts/`](scripts/) et les configurations dans [`configs/`](configs/).

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| `sigma-cli 4.x` refuse Python 3.10 (`sigma-cli` absent / incompatibilité) et `sigma match` absent de 3.1.0 | Ubuntu 22.04 fournit Python `3.10.12` ; la sous-commande `sigma match` arrive avec les versions 4.x | Installation de Python `3.12.16` et d'un venv `/home/test/sigma-venv` via `uv 0.14.0` ; la commande `sigma match` fonctionne avec `sigma-cli 4.2.0` |
| `uv` lancé en `root` rendait le venv inaccessible à `test` (`bad interpreter: Permission denied`) | Le venv créé sous `/root` ou avec des permissions root n'est pas exécutable par `test` | Venv recréé sous `/home/test/sigma-venv` et possédé par `test` ; tous les scripts appellent `/home/test/sigma-venv/bin/sigma` |
| `sigma convert` échoue sans pipeline : `Error: Processing pipeline required by backend!` | Les backends Splunk et Lucene exigent un pipeline de traitement ; aucun pipeline Linux n'est installé par défaut | Ajout de `--without-pipeline` pour les deux cibles ; champs bruts (`Image`, `CommandLine`, `TargetFilename`, `message`) normalisés par le parseur ; pipelines ECS/CIM à ajouter en production |
| `sigma convert -t eql` refuse les règles : `Keyword (unbound value) searches are not supported by the EQL backend` | EQL ne gère pas les recherches plein texte sans champ ; 4 règles sont des `keywords` | EQL écarté ; cible Elasticsearch retenue en **Lucene**, qui convertit les 10 règles |
| `sigma match` sur auditd ne reconstituait pas la ligne de commande | `PROCTITLE` auditd est encodé en hexadécimal avec des octets NUL ; `EXECVE` fournit `a0…aN` | Le normalisateur [`scripts/04-convertir-evenements.sh`](scripts/04-convertir-evenements.sh) décode `PROCTITLE` (split sur `\x00`) en `CommandLine`, avec repli sur `EXECVE` ; `exe` devient `Image` |
| Chemins `PARENT` et entrées `normal` des watches auditd | Un watch émet un `PATH` pour le dossier parent et un autre pour le fichier ; une modification d'un fichier existant porte `nametype=normal` | Filtre des `nametype=PARENT` et des chemins terminés par `/` ; conservation de `create` et `normal` pour couvrir création et modification |
| Synthèse `05-tester-sigma.sh` : `KeyError: 'soc_sudoers'` | `sigma match -F jsonl` aplatit les champs imbriqués en clés pointées (`event.action`, `audit.key`) dans `events[].data`, et non en objets `event`/`audit` | Lecture de `d.get("event.action")` et `d.get("audit.key")`, script 05 rejoué ; les 10 exemples réels s'affichent correctement |
| `sigma match` avertit sur l'horodatage | Les événements JSONL portent le champ `timestamp` | Ajout de `--timestamp-field timestamp` à tous les appels `sigma match` |
| Captures 05 tronquées à droite sur les requêtes longues (`512-04`, `512-09`, `512-10`) | La console 800×600 affiche environ 80 colonnes ; les requêtes SPL/Lucene dépassent cette largeur | Repli des requêtes avec `textwrap.wrap(width=68)` et continuations indentées ; sorties prévisualisées ≤ 78 colonnes avant capture |
| `userdel -r soc-analyste` affiche un avertissement | Aucune boîte mail `/var/mail/soc-analyste` pour ce compte de test | Message bénin documenté dans le journal 06 ; `id`/`getent` confirment la suppression |
| `audit.log` pollué par les essais de prototype | Un fichier de test `99-test-proto.rules` et des marqueurs `MARQUEUR-PROTO-*` avaient servi à valider le format | Suppression du fichier prototype, `auditctl -D`, arrêt/redémarrage d'auditd, purge de `audit.log` par le script 02 avant le scénario |

## Durée et publication

- Durée : environ 30 minutes de travail effectif le 1er janvier 2027
  (12:35–13:05 WAT environ) : préparation de la VM, installation de Python
  3.12 et de `sigma-cli`, écriture des 10 règles, génération et normalisation
  des journaux réels, tests `sigma match`, conversions, captures, schéma et
  rédaction.
- La VM `lab-linux-04` est remise sur l'instantané `base-propre-2026-11-15`
  puis arrêtée ; aucune VM laissée allumée.
- Publication : 1er janvier 2027 sur `main` du dépôt privé `sysadmin-lab`
  (branche dédiée, PR et CI verte).
- Contrôles : `python3 tools/check_projects.py 512 --strict` (0 erreur,
  0 avertissement) et `python3 bin/verifier_catalogue.py` (catalogue
  cohérent).
- Auteur : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- Suite possible : ajouter les pipelines officiels Sigma vers ECS/CIM pour un
  SIEM de production, brancher les conversions sur un Splunk/Elasticsearch
  réel avec jeux de tests positifs/négatifs, ajouter des règles de corrélation
  (force brute multi-échecs, chaîne compte → sudo → cron) et automatiser
  l'exécution des tests de non-régression des règles dans une CI.
