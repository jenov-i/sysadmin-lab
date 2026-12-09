# Rapport d'audit — détection d'une élévation de privilèges avec `auditd`

Projet `11-518` · `lab-linux-04` (192.168.99.14) · 1er janvier 2027

## Fiche 1 — Contexte et cadre

L'objectif est de **détecter, pas seulement journaliser** : un compte Linux
sans privilège (`stagiaire`, uid 1001) exécute sur `lab-linux-04` une chaîne
réelle d'élévation de privilèges et de persistance, et les règles `auditd`
doivent produire des événements attribuables à son identité de connexion
(`auid=1001`) pour chacun des comportements attendus. Le livrable est un
**journal de détection sur test** : un journal d'audit figé, des requêtes
`ausearch`/`aureport` reproductibles et un script qui transforme le journal en
synthèse horodatée avec un verdict par scénario.

Cadre : VM jetable `lab-linux-04` du parc VMware, réseau NAT privé
`192.168.99.0/24`, aucune cible externe, aucune donnée réelle. Le compte
`test` (sudo) ne sert qu'à préparer, déployer les règles et nettoyer ; toute
la chaîne offensive est exécutée depuis une session SSH `stagiaire`.

## Fiche 2 — Périmètre et cible

| Élément | Valeur |
|---|---|
| Cible | `lab-linux-04`, 192.168.99.14 |
| Système | Ubuntu 22.04.5 LTS, noyau `5.15.0-203-generic`, 2 vCPU, 3,8 Gio de RAM, disque 9,8 Go |
| Compte testé | `stagiaire` (uid 1001, gid 1001), clé publique SSH copiée depuis `test`, mot de passe verrouillé, aucun droit sudo |
| Porte d'entrée | `/opt/soc-tools/suid-backdoor`, copie de `/bin/bash` en SUID root `-rwsr-xr-x` (préparée volontairement) |
| Outil de détection | `auditd 1:3.0.7-1ubuntu0.1` (paquet Ubuntu 22.04), `auditctl`, `augenrules`, `ausearch`, `aureport` |
| Règles | `configs/55-soc-privileges.rules` : 19 règles actives, 11 clés |
| Journal figé | `/var/log/audit/scenario-518.log`, 543 lignes, 132 565 octets, SHA-256 `bf01434f65b6e7db86553faa50ec0f484541c5226aae153441a8171a4f2ec0d6` |
| Instantané de référence | `base-propre-2026-11-15` (restauré en fin de projet) |

## Fiche 3 — Prérequis, installation et durcissement du moteur

Avant le projet, `auditd` n'était pas installé sur la VM (`auditctl`,
`ausearch`, `auditd` absents, service inactif). Le script
[`scripts/01-installer-auditd.sh`](../scripts/01-installer-auditd.sh)
([journal 01](../logs/01-installation-auditd.txt)) installe le paquet
`auditd 1:3.0.7-1ubuntu0.1`, active le service et vérifie le moteur :

- `auditd.service` : `active / enabled` ;
- `auditctl -s` : `enabled 1`, `failure 1`, `pid 2137`, `backlog_limit 8192`,
  `lost 0`, `loginuid_immutable 0 unlocked` ;
- une règle par défaut avant chargement de notre fichier.

Le moteur est configuré avec `-e 1` (activé) sans verrouillage immédiat, afin
de pouvoir recharger les règles pendant la mise au point. Les options
`auditd --version` et `auditctl --version` ne sont pas supportées par cette
version : la version est relevée par `dpkg-query` et la sortie brute est
conservée dans le journal 01.

## Fiche 4 — Préparation de la cible

Le script [`scripts/02-preparer-cible.sh`](../scripts/02-preparer-cible.sh)
([journal 02](../logs/02-preparation-cible.txt)) met en place le point de
départ :

1. création du compte `stagiaire` (uid/gid 1001, groupe unique) avec la clé
   publique SSH de `test`, sans mot de passe utilisable ;
2. copie de `/bin/bash` vers `/opt/soc-tools/suid-backdoor`, propriétaire
   `root:root`, mode `4755` (`-rwsr-xr-x`), qui joue le rôle de porte dérobée
   préexistante à détecter ;
3. vérifications depuis `stagiaire` : `sudo -n id` → `sudo: a password is
   required` (code 1) ; exécution du SUID → `uid=1001(stagiaire)
   euid=0(root)`.

Aucune règle d'audit n'est encore chargée à ce stade : ces actions servent
uniquement à valider la cible et les outils disponibles (`runuser`, `setpriv`,
`insmod`, `visudo`, `setcap`, `python3`, cron actif).

## Fiche 5 — Architecture des règles (`55-soc-privileges.rules`)

Le fichier [`configs/55-soc-privileges.rules`](../configs/55-soc-privileges.rules)
est déployé par [`scripts/03-deployer-regles.sh`](../scripts/03-deployer-regles.sh)
([journal 03](../logs/03-deploiement-regles.txt)) dans
`/etc/audit/rules.d/` (mode `640 root:root`) puis chargé par
`augenrules --load`. Il combine des règles `syscall` (sortie de système) et
des montres de fichiers (`-p wa` : écriture et attributs) :

| Clé | Type de règle | Ce qui est surveillé | Pourquoi |
|---|---|---|---|
| `priv_suid_exec` | syscall `execve` | `uid!=euid`, `euid=0`, `auid>=1000`, `success=1` | exécution d'un binaire SUID root par un utilisateur ou descendance d'un shell élevé |
| `priv_cred_change` | syscalls `setuid/setgid/setreuid/setregid/setresuid/setresgid/setfsuid/setfsgid` | `uid!=euid`, `success=1` | changement effectif d'identité (sudo, `setuid(0)`, shell SUID) |
| `priv_cap_change` | syscall `capset` | `uid!=euid`, `success=1` | changement des capacités d'un processus (`setpriv`) |
| `sudoers_mod` | montres | `/etc/sudoers`, `/etc/sudoers.d/` | dépôt ou modification d'une règle d'élévation persistante |
| `identity_mod` | montres | `/etc/passwd`, `/etc/shadow`, `/etc/group`, `/etc/gshadow` | création ou modification de compte |
| `pam_mod` | montre | `/etc/pam.d/` | altération de la pile d'authentification |
| `cron_mod` | montres | `/etc/crontab`, `/etc/cron.d/`, `/etc/cron.daily/`, `/var/spool/cron/crontabs/` | persistance par tâche planifiée |
| `kernel_module` | syscalls `init_module`, `finit_module`, `delete_module` | `auid>=1000` | tentative de chargement/déchargement de module noyau |
| `audit_tamper` | montres | `/etc/audit/`, `/etc/audit/rules.d/` | tentative de désactivation ou d'altération de l'audit (anti-forensique) |
| `perm_mod` | syscalls `chmod/fchmod/fchmodat/chown/fchown/lchown/fchownat` | `auid>=1000` | changements de permissions ou de propriétaire (SUID, persistance) |
| `xattr_mod` | syscalls `*xattr` | `auid>=1000` | attributs étendus et capacités fichier (`setcap`) |

Contrainte de bruit : les premières règles, trop larges, attribuaient 68
événements `priv_cred_change` et 26 événements `priv_suid_exec` à `auid=1001`
pour un seul scénario, et une clé `priv_sgid_exec` ne se déclenchait jamais.
Le jeu final ajoute `-C uid!=euid` (le changement doit être effectif) et
`-F success=1` (pas d'échec système), ce qui ramène le volume à 126
événements clés au total, dont 103 attribués à `auid=1001`.

## Fiche 6 — Chaîne d'élévation et de persistance simulée

Le script [`scripts/04-simuler-attaques.sh`](../scripts/04-simuler-attaques.sh)
([journal 04](../logs/04-simulation-attaques.txt)) est exécuté depuis l'hôte
via SSH en tant que `stagiaire`, donc avec un `loginuid` réel de 1001 :

1. **`sudo -n id`** → refusé (`a password is required`, code 1) ; c'est le
   point de départ non privilégié.
2. **`/opt/soc-tools/suid-backdoor`** → `uid=1001(stagiaire)
   euid=0(root)`, un shell avec l'euid 0 mais le `auid` toujours à 1001.
3. **Depuis le shell SUID**, enchaînement d'actions de persistance et
   post-exploitation :
   - `echo "support ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/90-support` puis
     `chmod 440` et `visudo -cf /etc/sudoers` (`parsed OK`) ;
   - `useradd -m -s /bin/bash support` → `support:x:1002:1002` ;
   - dépôt `/etc/cron.d/soc-update` (`* * * * * root id >
     /tmp/soc-cron-run.txt`, mode 644) ;
   - `python3 -c "os.setuid(0)"` → `uid 0 euid 0` ;
   - copie de `/usr/bin/id` vers `/opt/soc-tools/cap-id` et
     `setcap cap_setuid+ep` → `cap_setuid=ep` ;
   - création d'un faux module `/tmp/evil.ko` et `insmod` → échec
     `Invalid module format` (tentative tracée) ;
   - écriture de `/etc/audit/rules.d/99-tamper.rules` (mode `-rw-rw-r--`) ;
   - `setpriv --inh-caps=-all --bounding-set=-all /usr/bin/id` (tentative de
     réduction de capacités tracée).
4. **Contrôle de persistance** : `support` obtient `uid=0(root)` via la règle
   sudoers déposée (`setpriv --reuid=0 --regid=0 --clear-groups runuser -u
   support -- sudo -n id`).

La chaîne complète s'exécute en environ une seconde (03:39:15 → 03:39:16
UTC), ce qui rend le journal dense mais parfaitement attribuable.

## Fiche 7 — Journalisation, gel et preuves

Immédiatement après le scénario,
[`scripts/05-figer-journal.sh`](../scripts/05-figer-journal.sh)
([journal 05](../logs/05-sauvegarde-journal.txt)) réalise une rotation
(`service auditd rotate`) puis copie le journal issu du scénario dans
`/var/log/audit/scenario-518.log` (`640 root:adm`) :

- 543 lignes, 132 565 octets ;
- SHA-256 `bf01434f65b6e7db86553faa50ec0f484541c5226aae153441a8171a4f2ec0d6` ;
- `aureport --input … --key --summary` : 46 `priv_cred_change`, 35
  `perm_mod`, 23 `priv_suid_exec`, 8 `identity_mod`, 6 `priv_cap_change`,
  3 `cron_mod`, 2 `sudoers_mod`, 1 `xattr_mod`, 1 `kernel_module`,
  1 `audit_tamper` (total 126) ;
- 19 règles actives, `enabled 1`, `lost 0` au moment du gel.

Le gel est essentiel : le journal actif grossit en quelques secondes (activité
d'administration `auid=1000`, sessions `test`, `sudo`), et la copie figée
garantit que toutes les requêtes ultérieures portent sur exactement les mêmes
octets, vérifiés par empreinte SHA-256.

[`scripts/06-requetes-ausearch.sh`](../scripts/06-requetes-ausearch.sh)
([journal 06](../logs/06-requetes-ausearch.txt)) enchaîne `aureport --auth
--summary` et, pour chaque clé, `ausearch --input … -k <clé> -i` (8 lignes
représentatives par clé). Le script 08 revérifie que le journal figé est
inchangé après le nettoyage.

## Fiche 8 — Journal de détection et résultats

Le livrable principal est
[`scripts/07-journal-detection.sh`](../scripts/07-journal-detection.sh)
([journal 07](../logs/07-journal-detection.txt)). C'est un wrapper bash qui
embarque un analyseur Python : il relit le journal figé, associe chaque
enregistrement `PATH` à son événement `SYSCALL` (même identifiant
`audit(epoch:seq)`), regroupe les événements par clé et par `auid`, puis
produit :

- une synthèse par clé (total, `auid=1001`, `auid=1000`, processus
  principaux) ;
- un verdict `[DÉTECTÉ]` / `[ABSENT]` par scénario attendu ;
- la plage temporelle de la chaîne simulée ;
- le détail chronologique des 103 événements attribués à `stagiaire` (clé,
  syscall, processus, `uid→euid`, succès/échec, chemin).

Modes : `complet` (par défaut), `resume` (synthèse compacte pour la console) et
`<clé>` (détail d'une clé). Le code de retour vaut 0 seulement si tous les
scénarios attendus sont détectés.

**Résultat réel : 10/10 scénarios détectés sur `auid=1001`** (103 événements
attribués, 23 événements d'administration isolés à part) :

| Scénario attendu | Clé | Événements `auid=1001` | Preuve observée |
|---|---|---:|---|
| Exécution SUID root | `priv_suid_exec` | 22 | `sudo`, `suid-backdoor`, `id`, `chmod`, `visudo`, `useradd`, `python3`, `setcap`, `insmod`, `setpriv`… |
| Changement d'identité | `priv_cred_change` | 25 | `setresuid`/`setresgid` par `sudo` (20), session SUID, `setreuid` sshd/systemd |
| Changement de capacités processus | `priv_cap_change` | 5 | `setpriv`×3, `setcap`×1, `sudo`×1 |
| Modification sudoers | `sudoers_mod` | 2 | ouverture puis `chmod` de `/etc/sudoers.d/90-support` |
| Modification des comptes | `identity_mod` | 8 | `useradd` : ouvertures et renommées de `passwd`, `group`, `gshadow`, `shadow` |
| Dépôt de tâche cron | `cron_mod` | 3 | création puis `chmod` de `/etc/cron.d/soc-update` |
| Chargement de module noyau | `kernel_module` | 1 | `insmod /tmp/evil.ko` (échec `Invalid module format` mais tentative tracée) |
| Altération de l'audit | `audit_tamper` | 1 | écriture de `/etc/audit/rules.d/99-tamper.rules` |
| Capacité fichier (`setcap`) | `xattr_mod` | 1 | `setxattr` sur `/opt/soc-tools/cap-id` |
| Permissions / propriétaires | `perm_mod` | 35 | `chown`/`chmod` de `useradd` et du dépôt cron |
| *Clé armée non déclenchée* | `pam_mod` | 0 | aucune modification de `/etc/pam.d` dans le scénario — à tester séparément |

Limites connues :

- `priv_suid_exec` suit toute la descendance d'un shell déjà `euid=0` : c'est
  utile pour reconstituer la chaîne post-exploitation, mais cela signifie
  qu'une seule exécution SUID peut produire une vingtaine de lignes ;
- `insmod` a échoué (faux module) mais la tentative est bien tracée : la
  détection ne dépend pas du succès de l'opération ;
- `pam_mod` est armée et chargée (les règles actives incluent la montre), mais
  le scénario ne modifie pas `/etc/pam.d` ; le verdict 10/10 porte sur les dix
  scénarios effectivement joués.

## Fiche 9 — Problèmes rencontrés et correctifs

| Problème | Cause | Correctif |
|---|---|---|
| `ausearch`/`aureport` renvoyaient `<no matches>` malgré un journal rempli | Sur cette VM, ces outils n'exploitent pas le journal sans fichier explicite ; le premier `03-deployer-regles.sh` s'arrêtait en code 1 | `--input /var/log/audit/audit.log` ou `scenario-518.log` ajouté dans tous les scripts ; journal 03 rejoué en code 0 |
| Règles initiales trop bruyantes et mal ciblées | 68 événements `priv_cred_change` et 26 `priv_suid_exec` pour `auid=1001`, clé `priv_sgid_exec` jamais déclenchée | Suppression de `priv_sgid_exec`, ajout de `-C uid!=euid` et `-F success=1` ; 19 règles / 11 clés validées sur un second scénario |
| `ls /etc/audit/rules.d/99-tamper.rules` depuis `stagiaire` → `Permission denied` | `/etc/audit/rules.d` n'est pas traversable/lisible par un compte non privilégié | Vérification via le shell SUID (`suid-backdoor -p -c stat …`), qui relève `-rw-rw-r-- root:stagiaire` |
| `su -s /bin/bash support -c "sudo -n id"` demandait un mot de passe | `su` réinitialise l'environnement et la règle sudo n'était pas appliquée comme attendu | Remplacé par `setpriv --reuid=0 --regid=0 --clear-groups runuser -u support -- sudo -n id` → `uid=0(root)` |
| Journal courant trop gros et mélangé à l'administration | Les règles tracent aussi `test` (`auid=1000`) et chaque `sudo` | Rotation avant le scénario, gel `scenario-518.log`, filtrage `auid=1001` dans le journal de détection |
| `auditd --version` / `auditctl --version` refusés | Options absentes d'`auditd 3.0.7` | Version obtenue par `dpkg-query` ; sortie brute conservée dans le journal 01 |
| `bin/vmexec.py` n'appliquait `sudo` qu'à la première commande | Le préfixe `sudo` précède le script, pas ses arguments éventuels | Scripts autonomes (wrapper `.sh` + Python embarqué) ; test du mode `resume` par SSH avec `sudo bash` |
| Sorties console coupées à 98 colonnes | Console 800×600 ; le mode `complet` dépasse largement | Mode `resume` ASCII compact et lignes bornées pour les captures ; le détail complet reste dans `logs/07-journal-detection.txt` |
| `userdel: support mail spool not found` au nettoyage | Aucune boîte mail créée pour `support` | Message bénin conservé dans le journal 08 ; compte bien supprimé |

## Fiche 10 — Nettoyage, contre-vérification et conclusion

[`scripts/08-nettoyer-et-verifier.sh`](../scripts/08-nettoyer-et-verifier.sh)
([journal 08](../logs/08-nettoyage-verification.txt)) retire tous les
artefacts de la simulation : `/opt/soc-tools/suid-backdoor`, `cap-id`,
`/etc/sudoers.d/90-support`, `/etc/cron.d/soc-update`,
`/etc/audit/rules.d/99-tamper.rules`, `/tmp/evil.ko`,
`/tmp/soc-cron-run.txt`, puis supprime le compte `support` et le répertoire
`/opt/soc-tools`. Contrôles après nettoyage :

- `sudoers.d` ne contient plus que `README`, `visudo -cf /etc/sudoers` →
  `parsed OK` ;
- `cron.d` ne contient plus que `e2scrub_all` ; `id support` → `no such user` ;
- `suid-backdoor` absent, `/opt/soc-tools` absent, aucune capacité résiduelle
  sous `/opt` (`getcap -r /opt` → 0) ;
- depuis `stagiaire` : `sudo -n id` → `a password is required` (code 1),
  exécution du binaire → `No such file or directory` (code 127) ;
- `auditd` toujours `active / enabled`, 19 règles actives, `enabled 1`,
  `lost 0`, journal figé intact (132 565 octets, même SHA-256), les 10 clés
  déclenchées restent lisibles par `aureport`.

Conclusion : la chaîne complète **préparation → règles → simulation →
gel → requêtes → journal de détection → nettoyage** est reproductible sur une
VM Ubuntu 22.04 avec `auditd 3.0.7`. Le jeu de règles couvre les principaux
chemins d'élévation et de persistance Linux, l'attribution par `auid` est
fiable (103 événements sur 126 attribués à `stagiaire`, le reste à
l'administration), et le journal figé constitue une preuve vérifiable par
empreinte.

Limites et suite : `pam_mod` n'a pas été déclenchée (scénario à ajouter) ;
`perm_mod` reste volumineuse dès qu'un outil comme `useradd` travaille ; les
règles ne sont pas encore reliées à un SIEM. Suite naturelle : modifier
`/etc/pam.d/common-auth` pour valider `pam_mod`, envoyer les événements
`auditd` vers Wazuh (projet 11-538) et ajouter une alerte sur
`audit_tamper` + `sudoers_mod` corrélés.
