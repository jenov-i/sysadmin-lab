# Rapport d'audit — règles de détection Sigma et conversion SIEM

Projet `11-512` · `lab-linux-04` (192.168.99.14) · 1er janvier 2027

## Fiche 1 — Contexte et cadre

L'objectif est d'**écrire des règles de détection Sigma** exploitables par un
SOC et de **prouver leur fonctionnement sur des journaux réels** avant de les
convertir vers deux technologies SIEM. Dix règles couvrent la chaîne d'attaque
Linux retenue : accès initial (force brute SSH), exécution (reverse shell),
persistance (compte local, `sudoers`, `cron`, `authorized_keys`), élévation de
privilèges (groupe `sudo`), accès aux identifiants (`/etc/shadow`) et évasion
(altération des règles d'audit).

Le laboratoire est isolé : une seule VM VMware (`lab-linux-04`), réseau NAT
`192.168.99.0/24`, instantané de référence `base-propre-2026-11-15`, aucune
cible externe et aucun secret réel publié. Les journaux utilisés ne sont pas
simulés : ils sont produits par `sshd`, `useradd`, `usermod`, `sudo`,
`logger`, `bash` et `auditd` pendant le scénario, puis extraits par bornes
horodatées. Une phase de contrôle composée de commandes bénignes réelles sert
de jeu négatif.

## Fiche 2 — Périmètre et cible

| Élément | Valeur |
|---|---|
| VM cible | `lab-linux-04`, 192.168.99.14 |
| Système | Ubuntu 22.04.5 LTS, noyau `5.15.0-203-generic` |
| Chaîne Sigma | `sigma-cli 4.2.0` dans `/home/test/sigma-venv` |
| Python | `3.12.16` (venv créé via `uv 0.14.0`) ; Python système `3.10.12` non compatible |
| Dépendances Python | `pysigma 2.6.0`, `pysigma-backend-splunk 3.3.0`, `pysigma-backend-elasticsearch 2.3.0` |
| Télémétrie | `auditd 1:3.0.7-1ubuntu0.1` actif ; `sshd` et `rsyslog` actifs |
| Règles Sigma | 10 YAML dans `/opt/512-sigma/rules/` (source [`configs/rules/`](../configs/rules/)) |
| Règles auditd | `/etc/audit/rules.d/99-soc-512.rules` (497 octets, 640) : 6 règles chargées |
| Journaux sources | `/var/log/auth.log`, `/var/log/syslog`, `/var/log/audit/audit.log` |
| Dossier de preuves VM | `/var/tmp/512/preuves` (fenêtres, événements JSONL, correspondances) |
| Conversions | `/opt/512-sigma/conversions/` et [`configs/conversions/`](../configs/conversions/) |
| Instantané de référence | `base-propre-2026-11-15` (restauré en fin de projet) |

Les huit fichiers de configuration livrés côté dépôt sont les dix règles
Sigma, le fichier `auditd-soc.rules` et les deux conversions SIEM. Les preuves
figées sont copiées dans [`logs/preuves/`](../logs/preuves/) après exécution.

## Fiche 3 — Installation de la chaîne Sigma

[`scripts/01-installer-outils.sh`](../scripts/01-installer-outils.sh)
([journal 01](../logs/01-installation-outils.txt), 11:40:40 → 11:40:45 UTC)
installe et vérifie l'outillage :

- `apt-get` code 0 : `auditd 1:3.0.7-1ubuntu0.1`, `sshpass 1.09-1`,
  `python3-pip`, `python3-venv` ;
- le Python système est `3.10.12`, alors que `sigma-cli 4.x` exige Python
  ≥ 3.11 ; `uv 0.14.0` est utilisé pour installer Python `3.12.16` et créer
  le venv `/home/test/sigma-venv` ;
- le venv contient `sigma-cli==4.2.0`, `pysigma==2.6.0`,
  `pysigma-backend-splunk==3.3.0`, `pysigma-backend-elasticsearch==2.3.0` ;
- `sigma --version` affiche `4.2.0` et la cible `sigma match` est disponible ;
  les cibles de conversion listées sont `splunk`, `lucene`, `eql`, `esql`,
  `elastalert`, `splunk_spl2` ;
- `auditd` est actif, `/etc/audit/rules.d` ne contient que `audit.rules` et
  `/var/log/audit/audit.log` existe (1,37 Mo de journal système antérieur,
  purgé ensuite par le script 02).

**Pourquoi `sigma-cli` 4.x et Python 3.12 ?** La version 3.1.0 de `sigma-cli`
ne fournit pas la commande `sigma match`, nécessaire pour tester les règles
sur des fichiers d'événements JSONL. La version 4.2.0 la fournit et convertit
vers Splunk et Elasticsearch dans le même environnement isolé.

## Fiche 4 — Télémétrie et génération des journaux réels

[`configs/auditd-soc.rules`](../configs/auditd-soc.rules) et
[`scripts/02-deployer-collecte.sh`](../scripts/02-deployer-collecte.sh)
([journal 02](../logs/02-deploiement-collecte.txt), 11:42:33 → 11:42:36 UTC)
déploient les règles Sigma et la collecte :

- 10 règles copiées dans `/opt/512-sigma/rules/`, conversion Splunk de
  contrôle code 0 avec 10 requêtes produites ;
- règles auditd chargées (6 dans `auditctl -l`) :
  `-w /etc/sudoers -p wa -k soc_sudoers`,
  `-w /etc/sudoers.d -p wa -k soc_sudoers`,
  `-w /etc/cron.d -p wa -k soc_cron`,
  `-w /home/test/.ssh/authorized_keys -p wa -k soc_sshkeys`,
  `-w /etc/audit/rules.d -p wa -k soc_audit`,
  `-a always,exit -F arch=b64 -S execve -k soc_exec` ;
- `auditctl -D`, arrêt/redémarrage d'`auditd` et suppression de
  `/var/log/audit/audit.log*` donnent un journal vierge avant le scénario.

[`scripts/03-generer-logs.sh`](../scripts/03-generer-logs.sh)
([journal 03](../logs/03-generation-journaux.txt), 11:42:40 → 11:43:04 UTC)
pose des marqueurs `soc512` dans `auth.log`, `syslog` et `audit.log`
(`logger -t soc512 …`, `auditctl -m …`), exécute les actions réelles puis
extrait les fenêtres entre marqueurs. Les actions du scénario sont :

| # | Action réelle | Preuve dans les journaux |
|---|---|---|
| 1 | 3 tentatives SSH mot de passe erroné sur `test@127.0.0.1` (mot de passe aléatoire généré, via `sshpass`) | 3 lignes `sshd[...]: Failed password for test` (6 `Failed password for` au total avec root et l'utilisateur inconnu) |
| 2 | 2 tentatives SSH mot de passe sur `root@127.0.0.1` | 2 lignes `Failed password for root` |
| 3 | 1 tentative sur l'utilisateur inexistant `inconnu512` | `Failed password for invalid user inconnu512` |
| 4 | `useradd -m -s /bin/bash soc-analyste` | `useradd[6138]: new user: name=soc-analyste, UID=1001, GID=1001…` |
| 5 | `usermod -aG sudo soc-analyste` | `usermod[6148]: add 'soc-analyste' to group 'sudo'` + `execve` `/usr/sbin/usermod` |
| 6 | `sudo cat /etc/shadow` depuis `test` | `sudo: test : … COMMAND=/usr/bin/cat /etc/shadow` |
| 7 | `/etc/sudoers.d/90-soc-512` (`soc-analyste ALL=(ALL) NOPASSWD: ALL`, `chmod 440`, `visudo -cf` OK) | `PATH` auditd `create` + `normal` sur `90-soc-512` (clé `soc_sudoers`) |
| 8 | `/etc/cron.d/512-soc-test` (`* * * * * root /usr/bin/true`) | `PATH` auditd `create` + `normal` sur `512-soc-test` (clé `soc_cron`) |
| 9 | Ajout de `# audit-512-test` dans `/home/test/.ssh/authorized_keys` | `PATH` auditd `normal` sur `authorized_keys` (clé `soc_sshkeys`) |
| 10 | `bash -c 'echo > /dev/tcp/127.0.0.1/9'` (connexion refusée attendue) | `execve` `/usr/bin/bash` avec `PROCTITLE` contenant `/dev/tcp/127.0.0.1/9` |
| 11 | `touch /etc/audit/rules.d/99-test-512.rules` | `PATH` auditd `create` sur `99-test-512.rules` (clé `soc_audit`) |

La phase de **contrôle bénin** (11:43:01 → 11:43:03 UTC) exécute `id`,
`uname -r`, `df -h /`, `ls /etc`, `cat /etc/hosts` et `sudo whoami` depuis
`test`, avec ses propres marqueurs `CONTROLE-DEBUT-512` / `CONTROLE-FIN-512`.
Aucune règle auditd ni action suspecte n'y figure ; elle sert de jeu négatif.

Fenêtres réelles obtenues :

| Fichier | Lignes | Octets | SHA-256 |
|---|---|---|---|
| `auth-scenario.log` | 31 | 3 393 | `d5c1152c6a09528791f63b636f25e18461d2e5aaed6ea35aab59432f43e2b76b` |
| `syslog-scenario.log` | 5 | 379 | — |
| `audit-scenario.log` | 498 | 109 359 | `2ae64b138bd9e4445e9187b3ca3b68d6a6ff873d4e644adf7a5e2066ded6abe5` |
| `auth-controle.log` | 9 | 821 | `50132c98b68cecf24623c2489fc40d48902ba87c2b21f21c9763d3f932f3fafe` |
| `syslog-controle.log` | 2 | 124 | — |
| `audit-controle.log` | 141 | 28 603 | `742ce51f167d22063ba47ecd9a4d6eb01402890b8bec0f5b087631d0c4b77f97` |

Les six fichiers sont conservés dans [`logs/preuves/`](../logs/preuves/).

## Fiche 5 — Normalisation des journaux en événements JSONL

[`scripts/04-convertir-evenements.sh`](../scripts/04-convertir-evenements.sh)
([journal 04](../logs/04-conversion-evenements.txt), 11:43:34 UTC) convertit
les fenêtres réelles en événements JSONL sans rien inventer :

- **`builtin-*.jsonl`** : lignes `auth.log` et `syslog` parsées (mois, jour,
  heure, hôte, programme, PID, message brut dans `message`), champ
  `process.name`, `host.name`, `event.dataset` (`linux.auth` ou
  `linux.syslog`) ; 36 événements scénario, 11 contrôle ;
- **`process-*.jsonl`** : groupes `msg=audit(ts:série)` dont le `SYSCALL` est
  `execve` (syscall 59), `success=yes` et clé `soc_exec` ; `exe` devient
  `Image`, le `PROCTITLE` hexadécimal est décodé (octets séparés par `\0`)
  ou reconstruit depuis `EXECVE` `a0…aN`, `uid` est traduit en nom
  (`User`), `pid`/`ppid` en `ProcessId`/`ParentProcessId` ; 50 événements
  scénario, 18 contrôle ;
- **`file-*.jsonl`** : groupes `SYSCALL` des clés `soc_sudoers`, `soc_cron`,
  `soc_sshkeys`, `soc_audit`, avec les enregistrements `PATH` ; les
  `nametype=PARENT` et chemins de dossier sont filtrés, `nametype` est
  conservé dans `event.type` et en minuscules dans `event.action`, le chemin
  dans `TargetFilename`, la clé dans `audit.key` ; 6 événements scénario,
  **0** contrôle (aucun fichier surveillé touché par les commandes bénignes).

Les six événements fichier du scénario sont : `90-soc-512` `create` et
`normal` (`soc_sudoers`), `512-soc-test` `create` et `normal` (`soc_cron`),
`authorized_keys` `normal` (`soc_sshkeys`), `99-test-512.rules` `create`
(`soc_audit`). Les fichiers JSONL sont conservés dans
[`logs/preuves/events/`](../logs/preuves/events/).

## Fiche 6 — Les dix règles Sigma

Les règles sont dans [`configs/rules/`](../configs/rules/), au format Sigma
standard (`title`, `id` UUID, `status: test`, `description`, `author`, `date`,
`tags` ATT&CK, `logsource`, `detection`, `falsepositives`, `level`). Elles
suivent les conventions SigmaHQ pour Linux : `keywords` pour les journaux
syslog/auth, `Image`/`CommandLine` pour `process_creation`,
`TargetFilename` pour `file_event`.

| # | Fichier | Détection | Logsource | Niveau | ATT&CK |
|---|---|---|---|---|---|
| 1 | `512-01-echec-authentification-ssh.yml` | `keywords: 'Failed password for'` | `product: linux` (syslog/auth) | medium | T1110.001 |
| 2 | `512-02-connexion-ssh-root.yml` | `keywords: 'Failed password for root'` ou `'Invalid user root'` | `product: linux` (syslog/auth) | high | T1110.001, T1078 |
| 3 | `512-03-creation-compte-local.yml` | `keywords: 'new user: name='` | `product: linux` (syslog/auth) | medium | T1136.001 |
| 4 | `512-04-ajout-groupe-sudo.yml` | `Image\|endswith: '/usermod'` ET `CommandLine\|contains: sudo/wheel/admin` | `process_creation` | high | T1098 |
| 5 | `512-05-lecture-shadow-sudo.yml` | `message\|contains: 'COMMAND='` ET `'/etc/shadow'` | `product: linux` (syslog/auth) | high | T1003.008 |
| 6 | `512-06-modification-sudoers.yml` | `TargetFilename: '/etc/sudoers'` ou `startswith: '/etc/sudoers.d/'` | `file_event` | high | T1548.003, T1078 |
| 7 | `512-07-creation-tache-cron.yml` | `TargetFilename\|startswith: '/etc/cron.d/'` ou `'/var/spool/cron/'` | `file_event` | medium | T1053.003 |
| 8 | `512-08-modification-authorized-keys.yml` | `TargetFilename\|endswith: '/.ssh/authorized_keys'` | `file_event` | high | T1098.004 |
| 9 | `512-09-reverse-shell-dev-tcp.yml` | `Image\|endswith: '/bash'` ou `'/sh'` ET `CommandLine\|contains: '/dev/tcp/'` ou `'/dev/udp/'` | `process_creation` | high | T1059.004 |
| 10 | `512-10-modification-regles-audit.yml` | `TargetFilename\|startswith: '/etc/audit/rules.d/'` ou `TargetFilename: '/etc/audit/audit.rules'` | `file_event` | high | T1562.001 |

Répartition des logsources : **4** syslog/auth (`keywords`), **2**
`process_creation`, **4** `file_event`. Chaque règle porte un `id` UUID unique
(généré à la rédaction), des `falsepositives` documentés et un niveau
d'alerte ; les règles ne contiennent aucun secret ni chemin propre à un compte
en dehors des chemins système surveillés.

## Fiche 7 — Validation `sigma match` : scénario et contrôle

[`scripts/05-tester-sigma.sh`](../scripts/05-tester-sigma.sh)
([journal 05](../logs/05-validation-conversion-test.txt), 11:44:49 → 11:44:57
UTC) exécute `sigma match` séparément par logsource, avec
`--timestamp-field timestamp` et `-F jsonl` :

- règles syslog/auth : `--product linux`, événements `builtin-*.jsonl` ;
- règles `process_creation` : `--product linux --category process_creation`,
  événements `process-*.jsonl` ;
- règles `file_event` : `--product linux --category file_event`, événements
  `file-*.jsonl`.

Résultats mesurés, règle par règle :

| # | Règle | Niveau | Scénario | Contrôle | Verdict |
|---|---|---|---:|---:|---|
| 1 | Échec d'authentification SSH par mot de passe | medium | 6 | 0 | OK |
| 2 | Tentative de connexion SSH en tant que root | high | 2 | 0 | OK |
| 3 | Création d'un compte utilisateur local | medium | 1 | 0 | OK |
| 4 | Ajout d'un utilisateur à un groupe privilégié avec usermod | high | 1 | 0 | OK |
| 5 | Lecture du fichier shadow via sudo | high | 1 | 0 | OK |
| 6 | Modification des fichiers sudoers | high | 2 | 0 | OK |
| 7 | Création ou modification d'une tâche planifiée cron | medium | 2 | 0 | OK |
| 8 | Modification d'un fichier authorized_keys SSH | high | 1 | 0 | OK |
| 9 | Reverse shell via les pseudo-fichiers /dev/tcp ou /dev/udp | high | 1 | 0 | OK |
| 10 | Modification des règles d'audit Linux | high | 1 | 0 | OK |
| | **Total** | | **18** | **0** | **10/10 règles** |

Sur le scénario : 36 événements builtin → 10 correspondances (4 règles),
50 événements process → 2 correspondances (2 règles), 6 événements file →
6 correspondances (4 règles). Sur le contrôle : 11 événements builtin,
18 événements process, 0 événement file → **0 correspondance**. Les
correspondances JSONL complètes sont dans
[`logs/preuves/matches/`](../logs/preuves/matches/).

Exemples de correspondances réelles (extraits du journal 05) :

- `512-01` → `2027-01-01T11:42:43+00:00` « `Jan 1 11:42:43 lab-linux-04
  sshd[6112]: Failed password for test from 127.0.0.1 port 39716 ssh2` » ;
- `512-02` → `2027-01-01T11:42:52+00:00` « `Failed password for root from
  127.0.0.1 port 48314 ssh2` » ;
- `512-04` → `Image=/usr/sbin/usermod`, `CommandLine=usermod -aG sudo
  soc-analyste` ;
- `512-05` → « `sudo: test : … COMMAND=/usr/bin/cat /etc/shadow` » ;
- `512-06` → `create /etc/sudoers.d/90-soc-512` (clé `soc_sudoers`) ;
- `512-09` → `Image=/usr/bin/bash`,
  `CommandLine=bash -c echo > /dev/tcp/127.0.0.1/9` ;
- `512-10` → `create /etc/audit/rules.d/99-test-512.rules` (clé
  `soc_audit`).

## Fiche 8 — Conversion SIEM : Splunk SPL et Elasticsearch Lucene

Le script 05 convertit chaque YAML individuellement avec
`sigma convert -t <cible> --without-pipeline` et concatène les résultats :

- [`configs/conversions/splunk.spl`](../configs/conversions/splunk.spl) :
  **10 requêtes** SPL, 1 387 octets, SHA-256
  `1969f6e6f43e53a150692dacff34e12f4d2d8369a589d208d9f95c0f58ca2bba` ;
- [`configs/conversions/elasticsearch.lucene`](../configs/conversions/elasticsearch.lucene) :
  **10 requêtes** Lucene, 1 405 octets, SHA-256
  `66ad2541a67cc40010e6a4f965107db5759d2cd2f02fd73a3bde25093792218b`.

Exemples de conversion Splunk SPL :

```spl
"Failed password for root" OR "Invalid user root"
Image="*/usermod" (CommandLine IN ("*sudo*", "*wheel*", "*admin*"))
message="*COMMAND=*" message="*/etc/shadow*"
TargetFilename IN ("/etc/sudoers", "/etc/sudoers.d/*")
TargetFilename IN ("/etc/cron.d/*", "/var/spool/cron/*")
(Image IN ("*/bash", "*/sh")) (CommandLine IN ("*/dev/tcp/*", "*/dev/udp/*"))
```

Exemples de conversion Elasticsearch Lucene :

```text
*Failed\ password\ for\ root* OR *Invalid\ user\ root*
Image:*\/usermod AND (CommandLine:(*sudo* OR *wheel* OR *admin*))
message:*COMMAND\=* AND message:*\/etc\/shadow*
TargetFilename:(\/etc\/sudoers OR \/etc\/sudoers.d\/*)
(Image:(*\/bash OR *\/sh)) AND (CommandLine:(*\/dev\/tcp\/* OR *\/dev\/udp\/*))
```

**Choix de conversion** : `--without-pipeline` est nécessaire car les
backends Splunk et Lucene exigent un pipeline de traitement et aucun pipeline
Linux n'est installé par défaut. Les requêtes produites portent sur les champs
bruts normalisés (`message`, `Image`, `CommandLine`, `TargetFilename`) ; en
production, il faut fournir un pipeline pySigma adapté (ECS pour Elasticsearch,
CIM pour Splunk) pour mapper les champs vers le schéma du SIEM. La cible EQL a
été testée puis écartée : elle refuse les recherches plein texte
(`Keyword (unbound value) searches are not supported by the EQL backend`),
ce qui exclut les règles `keywords`. La cible Lucene couvre les 10 règles.

## Fiche 9 — Limites et problèmes rencontrés

| Problème | Cause | Correctif / traitement |
|---|---|---|
| `sigma-cli 4.x` exige Python ≥ 3.11 ; le Python Ubuntu est 3.10.12 ; `sigma match` est absent de 3.1.0 | Le paquet système est trop ancien pour `sigma-cli 4.x` | Python `3.12.16` et venv `/home/test/sigma-venv` installés via `uv 0.14.0` ; la chaîne complète (conversion + `sigma match`) fonctionne |
| `bad interpreter: Permission denied` sur le venv créé par `uv` en root | Le venv était inaccessible depuis le compte `test` | Venv recréé sous `/home/test/sigma-venv` et possédé par `test` ; tous les scripts utilisent le chemin absolu |
| `sigma convert` échoue sans pipeline : `Error: Processing pipeline required by backend!` | Les backends Splunk et Lucene demandent un pipeline ; aucun pipeline Linux n'est fourni par défaut | `--without-pipeline` pour les deux cibles ; champs bruts documentés ; pipelines ECS/CIM à ajouter en production |
| EQL refuse les règles par mots-clés | `Keyword (unbound value) searches are not supported by the EQL backend` | EQL écarté ; Elasticsearch converti en Lucene |
| `sigma match` avertit sur l'horodatage | Les événements JSONL portent `timestamp` | `--timestamp-field timestamp` ajouté à tous les appels |
| `PROCTITLE` auditd illisible directement | Encodage hexadécimal avec octets NUL ; `EXECVE` fournit `a0…aN` | Décodage `PROCTITLE` en `CommandLine` avec repli `EXECVE` dans le script 04 |
| Faux chemins `PARENT` et modification `nametype=normal` | Un watch auditd émet plusieurs `PATH` (dossier parent + fichier) et `normal` pour un fichier existant modifié | Filtre des `PARENT` et des dossiers ; conservation de `create` et `normal` |
| `05-tester-sigma.sh` : `KeyError: 'soc_sudoers'` | `sigma match -F jsonl` aplatit les structures en clés pointées (`event.action`, `audit.key`) sous `events[].data` | Lecture des clés pointées ; script rejoué, synthèse 10/10 correcte |
| Captures 05 tronquées à droite | Requêtes SPL/Lucene plus longues que les ~80 colonnes de la console 800×600 | Repli `textwrap.wrap(width=68)` avec continuations indentées ; prévisualisation ≤ 78 colonnes |
| `userdel -r` signale une boîte mail absente | `/var/mail/soc-analyste` n'existe pas | Message bénin consigné dans le journal 06 ; suppression confirmée par `id`/`getent` |
| `audit.log` pollué par un prototype | Fichier `99-test-proto.rules` et marqueurs `MARQUEUR-PROTO-*` utilisés pendant la mise au point | Suppression du fichier, `auditctl -D`, arrêt/redémarrage d'auditd et purge de `audit.log` par le script 02 |

Limites de la solution :

- **Règles encore au statut `test`** : elles doivent être revues sur un corpus
  plus large (faux positifs d'administration, mises à jour, comptes de
  service) avant passage en production ; les niveaux `high`/`medium` sont
  indicatifs.
- **Faux positif possible de `512-01` / `512-02`** : un utilisateur légitime
  qui se trompe de mot de passe ou une politique autorisant `root` par mot de
  passe déclenche la règle ; il faut corréler sur plusieurs échecs ou une
  fenêtre temporelle.
- **`512-04` dépend de `CommandLine`** : sans auditd `execve` ou télémétrie
  EDR fournissant la ligne de commande, la règle ne voit pas l'action ; sous
  Splunk/Elasticsearch, le pipeline doit mapper `CommandLine` et `Image`.
- **`512-06` / `512-07` / `512-08` / `512-10` surveillent des chemins** :
  elles ne détectent que les écritures couvertes par les watches auditd ;
  `/var/spool/cron` n'est pas surveillé dans la collecte livrée (seul
  `/etc/cron.d` l'est) et `authorized_keys` est limité au compte `test`.
- **`512-09`** ne matche que `bash`/`sh` avec `/dev/tcp` ou `/dev/udp` ; les
  reverse shells Python, Perl, `nc` ou `socat` nécessitent d'autres règles.
- **Conversion sans pipeline** : les requêtes SPL/Lucene sont valides pour les
  champs normalisés du laboratoire, pas directement pour un index ECS/CIM de
  production sans pipeline ; le mapping des champs est à valider sur un SIEM
  réel.
- **Tests sur données réelles d'une seule VM** : le jeu de contrôle est petit
  (29 événements) ; une CI de détection devrait rejouer des jeux positifs et
  négatifs plus variés à chaque modification de règle.

## Fiche 10 — Nettoyage, contre-vérification et conclusion

[`scripts/06-nettoyer-et-verifier.sh`](../scripts/06-nettoyer-et-verifier.sh)
([journal 06](../logs/06-nettoyage-verification.txt), 11:45:21 UTC) rétablit
l'état propre :

- `userdel -r soc-analyste` (avertissement de boîte mail attendu) ; `id`,
  `getent passwd` et `getent group` confirment l'absence ;
- `/etc/sudoers.d/90-soc-512`, `/etc/cron.d/512-soc-test` et
  `/etc/audit/rules.d/99-test-512.rules` supprimés ;
- commentaire `# audit-512-test` retiré de
  `/home/test/.ssh/authorized_keys` : 0 occurrence, fichier `600 test:test`,
  94 octets, 1 clé publique intacte ;
- `visudo -cf /etc/sudoers` et `/etc/sudoers.d/README` : `parsed OK` ;
  `sudoers.d` ne contient que `README`, `cron.d` aucun fichier 512 ;
- `auditd` actif, 6 règles du projet toujours chargées, fichiers
  `/etc/audit/rules.d/99-soc-512.rules` et `audit.rules` en place ;
- les 10 règles Sigma, les 2 conversions et les preuves JSONL/journal sont
  conservées dans `/opt/512-sigma` et `/var/tmp/512/preuves` (puis copiées
  dans le dépôt) ;
- fenêtres figées : `audit-scenario.log` 498 lignes / 109 359 octets,
  `audit-controle.log` 141 lignes / 28 603 octets, 18 correspondances au
  total (scénario + contrôle).

La VM `lab-linux-04` a ensuite été restaurée sur l'instantané
`base-propre-2026-11-15` et arrêtée.

Conclusion : la chaîne **télémétrie réelle → normalisation JSONL →
10 règles Sigma → `sigma match` 18 correspondances sur 10/10 règles → 0
correspondance sur le contrôle bénin → conversion 10 SPL + 10 Lucene →
nettoyage et contre-vérification** est reproductible sur une VM Ubuntu 22.04
avec `sigma-cli 4.2.0`. Les règles sont testées sur des événements réellement
produits, pas sur des exemples inventés, et les conversions sont prêtes à être
adaptées par pipeline au SIEM cible (Splunk ou Elasticsearch).
