# Configurer l’intégrité des fichiers avec AIDE ou Wazuh FIM

## Objectif

Mettre en place une **surveillance d'intégrité de fichiers (FIM)** réelle sur
une VM Ubuntu du laboratoire (`lab-linux-04`) avec **AIDE 0.17.4** : base
d'empreintes initiale, configuration dédiée, contrôle planifié chaque minute
par un timer systemd, puis **détection d'une chaîne d'altérations simulée**
(configuration applicative, binaire métier, règle `sudoers`, tâche `cron` et
compte local backdoor). Le projet prouve la détection immédiate et automatique
(code retour AIDE, rapport horodaté, alerte syslog), puis le **nettoyage
complet** et le retour à un contrôle propre (`aide --check` code 0). AIDE a été
retenu plutôt que Wazuh FIM, qui suppose un agent et un manager complets :
l'alternative centralisée est décrite dans le rapport.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | VMware Workstation 17, réseau NAT `vmnet8` 192.168.99.0/24, instantané de référence `base-propre-2026-11-15` |
| VM cible | `lab-linux-04` (192.168.99.14), Ubuntu 22.04.5 LTS, noyau `5.15.0-203-generic` |
| Outil FIM | AIDE `0.17.4-1ubuntu0.2` (`aide` et `aide-common`), base `/var/lib/aide/aide-soc.db` |
| Configuration | `/etc/aide/aide-soc.conf` (640 `root:root`, 1 119 octets), groupes `SOCETC` et `SOCAPP` |
| Portée surveillée | `/etc/sudoers`, `/etc/sudoers.d`, `/etc/passwd`, `/etc/group`, `/etc/shadow`, `/etc/ssh/sshd_config`, `/etc/cron.d`, `/etc/systemd/system`, `/usr/local/bin`, `/srv/app` |
| Planification | `aide-fim.timer` → `aide-fim.service` toutes les 60 s ; journal `/var/log/aide-fim.log`, alertes `logger -p auth.warning -t aide-fim` |
| Base initiale | 18 734 octets, 166 entrées, SHA-256 `e85894fef69e3eeb656b43fc61324bf7e5d09e73cff5f6201515a6324cf45f2d` |
| Horodatage | VM en UTC ; hôte en WAT (UTC+1) : le scénario du 1er janvier 2027 se déroule vers 11:06–11:12 UTC (12:06–12:12 WAT) |
| Cadre | laboratoire local isolé, aucune cible externe, aucun secret publié |

## Architecture

![Schéma : 5 altérations → configuration AIDE → base d'intégrité → détection immédiate et timer 60 s → rapport, alerte et nettoyage](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg).

Le scénario se déroule en trois temps :

1. **Installer et configurer** : installation d'AIDE, présence de la
   configuration du paquet laissée intacte, configuration dédiée
   [`configs/aide-soc.conf`](configs/aide-soc.conf), fichiers de démonstration
   surveillés (`/srv/app/config.yml`, `/srv/app/healthcheck.sh`,
   `/usr/local/bin/appctl`) et timer systemd de contrôle chaque minute
   ([`configs/aide-fim-check.sh`](configs/aide-fim-check.sh),
   [`configs/aide-fim.service`](configs/aide-fim.service),
   [`configs/aide-fim.timer`](configs/aide-fim.timer)) déployés par
   [`scripts/01-installer-aide.sh`](scripts/01-installer-aide.sh) et
   [`scripts/02-deployer-fim.sh`](scripts/02-deployer-fim.sh).
2. **Initialiser puis attaquer** : `aide --init` construit la base d'empreintes
   (166 entrées, [journal 03](logs/03-initialisation-base.txt)), puis
   [`scripts/04-simuler-modifications.sh`](scripts/04-simuler-modifications.sh)
   applique cinq altérations horodatées et vérifie la détection immédiate
   (`aide --check`) et automatique (timer), [journal 04](logs/04-modifications-et-detection.txt).
3. **Nettoyer et contre-vérifier** :
   [`scripts/05-nettoyer-et-verifier.sh`](scripts/05-nettoyer-et-verifier.sh)
   supprime les artefacts, restaure les contenus d'origine, rebase la base
   AIDE et obtient un contrôle propre code 0 ([journal 05](logs/05-nettoyage-et-preuve.txt)).

## Étapes clés

1. **Installer AIDE** ([`scripts/01-installer-aide.sh`](scripts/01-installer-aide.sh),
   [journal 01](logs/01-installation-aide.txt)) : `apt-get install aide
   aide-common` installe AIDE `0.17.4-1ubuntu0.2` ; le paquet fournit
   `/etc/aide/aide.conf` et `/etc/cron.daily/aide` mais aucun timer systemd
   natif. Les binaires `aide` et `aideinit` sont présents.
2. **Déployer le FIM** ([`scripts/02-deployer-fim.sh`](scripts/02-deployer-fim.sh),
   [journal 02](logs/02-deploiement-fim.txt)) : création de
   `/srv/app/config.yml`, `/srv/app/healthcheck.sh` et
   `/usr/local/bin/appctl` ; installation de `/etc/aide/aide-soc.conf`
   (groupes `SOCETC = p+i+n+u+g+s+b+m+sha256` et
   `SOCAPP = p+i+n+u+g+s+b+m+c+sha256`), validation
   `aide --config-check` (code 0), script d'alerte
   `/usr/local/sbin/aide-fim-check.sh`, unités `aide-fim.service` et
   `aide-fim.timer` activées (`active / enabled`). Avant la base, le timer
   journalise `BASE ABSENTE` à chaque cycle.
3. **Initialiser la base** ([`scripts/03-initialiser-base.sh`](scripts/03-initialiser-base.sh),
   [journal 03](logs/03-initialisation-base.txt)) : `aide --config=… --init`
   écrit `aide-soc.db.new` (18 734 octets), copié en `aide-soc.db` (600
   `root:root`), SHA-256 `e85894fe…` ; le contrôle immédiat `aide --check`
   rend code 0. La base compte **166 entrées** (configuration système,
   binaires et application de démonstration).
4. **Simuler cinq altérations** ([`scripts/04-simuler-modifications.sh`](scripts/04-simuler-modifications.sh),
   [journal 04](logs/04-modifications-et-detection.txt)) : sauvegarde des
   originaux dans `/var/backups/516`, puis à 11:11:23 UTC :
   `config.yml` passe `log_level: debug` avec `debug_token`, `appctl` est
   remplacé par une version piégée, `/etc/sudoers.d/ops-backdoor`
   (`NOPASSWD: ALL`, validé par `visudo -cf`), `/etc/cron.d/516-persistance`
   et le compte `soc-backdoor` (uid 1001) sont créés. Empreintes SHA-256 des
   fichiers altérés publiées dans le journal.
5. **Détection immédiate** : `aide --config=/etc/aide/aide-soc.conf --check`
   retourne **code 5** (bitmask `1=ajouts + 4=modifications`) : **2 entrées
   ajoutées** (`ops-backdoor`, `516-persistance`), **8 entrées modifiées**
   (`config.yml`, `appctl`, `passwd`, `group`, `shadow`, dossiers parents),
   `166` entrées au total ; le rapport détaille les attributs changés
   (taille, mtime, SHA-256, inode pour les comptes).
6. **Détection automatique par timer** : ~56 s après les altérations, le cycle
   planifié exécute `aide-fim-check.sh`, écrit le rapport complet
   `/var/log/aide-fim-20270101T111219.txt` (4 095 octets), inscrit dans
   `/var/log/aide-fim.log` la ligne
   `2027-01-01T11:12:19+00:00 ALERTE FIM : modifications detectees (code 5)`
   et émet une alerte syslog `logger -p auth.warning -t aide-fim`.
7. **Nettoyer et rebaser** ([`scripts/05-nettoyer-et-verifier.sh`](scripts/05-nettoyer-et-verifier.sh),
   [journal 05](logs/05-nettoyage-et-preuve.txt)) : `userdel -r soc-backdoor`,
   suppression des fichiers faits main, restauration en place des contenus
   d'origine (`cmp` identique pour `config.yml`, `appctl`, `passwd`, `group`,
   `shadow`). Après restauration, les inodes et mtimes des comptes ont changé :
   `aide --check` rend encore code 4 ; un `aide --update` piloté
   (`aide-soc.db.new` déplacé sur `aide-soc.db`, SHA-256 `1ca51741…`) rebase la
   base sur l'état restauré. `aide --check` final rend **code 0**, le journal
   du timer est remis à zéro puis journalise `OK aucune modification`.
8. **Captures de console** : six captures 800×600 prises sur la console de
   `lab-linux-04` via `bin/vmshot.py` et les scripts `afficher-01` à
   `afficher-06`. Les captures 03 à 05 relisent les journaux horodatés
   (`/tmp/516-preuves/`) ; 01, 02 et 06 montrent l'état réel de la VM.

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![Installation AIDE](screenshots/01-installation-aide.png) | Paquets `aide` et `aide-common` `0.17.4-1ubuntu0.2`, binaires `/usr/bin/aide` et `/usr/sbin/aideinit`, configuration dédiée `1119 octets`, timer `active / enabled` avec prochain cycle, base `18734 octets` |
| ![Périmètre surveillé](screenshots/02-perimetre-surveille.png) | Lignes de sélection `aide-soc.conf` (`/etc/sudoers(.d)`, `passwd`, `group`, `shadow`, `sshd_config`, `cron.d`, `systemd/system`, `/usr/local/bin`, `/srv/app`), groupes d'attributs, exclusion `README`, journal du timer affichant `OK aucune modification (code 0)` |
| ![Initialisation base](screenshots/03-initialisation-base.png) | `aide --init` du 11:06:52 UTC : base `18734 octets`, SHA-256 initial `e85894fe…f45f2d`, contrôle immédiat code 0, cycles `BASE ABSENTE` avant initialisation, 166 entrées suivies |
| ![Détection modifications](screenshots/04-detection-modifications.png) | Les 5 altérations de 11:11:23 UTC, empreintes SHA-256, `aide --check` **code 5**, 2 ajouts / 8 modifications / 166 entrées et liste des entrées ajoutées ou modifiées |
| ![Alerte timer](screenshots/05-alerte-timer.png) | Alerte automatique détectée ~56 s après, rapport `aide-fim-20270101T111219.txt` (4095 octets), ligne `ALERTE FIM … code 5`, résumé AIDE, action de nettoyage et contrôle propre code 0 |
| ![Nettoyage preuve](screenshots/06-nettoyage-preuve.png) | `soc-backdoor` inconnu, `ops-backdoor` et `516-persistance` absents, SHA-256 d'origine de `config.yml` et `appctl`, `aide --check` **code 0**, base rebasée `18734 octets`, timer actif, journal `OK`, 0 rapport de test résiduel |

**Synthèse mesurée** :

| Indicateur | Valeur observée |
|---|---|
| Outil / version | AIDE `0.17.4-1ubuntu0.2` |
| Configuration | `/etc/aide/aide-soc.conf`, groupes `SOCETC` et `SOCAPP` |
| Entrées suivies | **166** (dont 10 chemins de sélection) |
| Base initiale | `18 734` octets, SHA-256 `e85894fef69e3eeb656b43fc61324bf7e5d09e73cff5f6201515a6324cf45f2d` |
| Altérations simulées | **5** (config, binaire, sudoers, cron, compte) |
| Détection immédiate | **code 5** = 2 ajouts + 8 modifications |
| Détection timer | **~56 s** après l'altération, rapport `4095` octets + ligne `ALERTE FIM` |
| Alerte syslog | `logger -p auth.warning -t aide-fim` |
| Nettoyage | contenus restaurés à l'identique, `aide --check` **code 0** |
| Base après rebase | `18 734` octets, SHA-256 `1ca51741…` |

**Chronologie mesurée** (horodatages internes aux VM, UTC ; ajouter 1 h pour
l'hôte en WAT) :

| Étape | Heure UTC | Résultat observé | Preuve |
|---|---|---|---|
| Installation AIDE | 11:03:53 → 11:06:00 | `aide` et `aide-common` `0.17.4-1ubuntu0.2` installés | [journal 01](logs/01-installation-aide.txt) |
| Déploiement FIM | 11:06:39 | Config dédiée, 3 fichiers surveillés, timer `active / enabled` | [journal 02](logs/02-deploiement-fim.txt) |
| Initialisation base | 11:06:52 | Base 18 734 octets, 166 entrées, `aide --check` code 0 | [journal 03](logs/03-initialisation-base.txt) |
| Altérations | 11:11:23 | 5 actions réalisées, empreintes calculées | [journal 04](logs/04-modifications-et-detection.txt) |
| Détection immédiate | 11:11:23 | `aide --check` code 5 : 2 ajouts, 8 modifications | [journal 04](logs/04-modifications-et-detection.txt) |
| Détection automatique | 11:12:19 | Timer : rapport 4 095 octets + alerte `ALERTE FIM` | [journal 04](logs/04-modifications-et-detection.txt) |
| Nettoyage et rebase | 11:12:24 | Artefacts retirés, contenus restaurés, `aide --check` code 0 | [journal 05](logs/05-nettoyage-et-preuve.txt) |

Le détail en 10 fiches (contexte, périmètre, préparation, configuration,
timer, altérations, détection, alerte, limites, nettoyage) est dans
[`rapport/audit.md`](rapport/audit.md). Les scripts sont dans
[`scripts/`](scripts/) et les configurations dans
[`configs/`](configs/).

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| `aide --config-check` affiche deux avertissements `special characters in group names are DEPRECATED` | Les groupes d'attributs `SOC_ETC` et `SOC_APP` contiennent un underscore | Groupes renommés en `SOCETC` et `SOCAPP` dans `configs/aide-soc.conf`, fichier recopié et script 02 rejoué ; `config-check` redevient silencieux (code 0) |
| `04-simuler-modifications.sh` boucle avec `[: 0\n0: integer expression expected` | `AVANT=$(grep -c … \|\| echo 0)` : lorsque `grep -c` ne trouve rien, il affiche déjà `0` puis sort en erreur, et `\|\| echo 0` ajoute un second `0` | Initialisation `AVANT=${AVANT:-0}` sans `\|\| echo 0`, même correction pour `NOW` ; script rejoué après restauration complète, alerte timer détectée en ~56 s |
| `aide --update` semble ne pas mettre à jour la base (`--check` reste à code 4, base inchangée) | AIDE écrit toujours la nouvelle base dans `database_out` (`aide-soc.db.new`) et ne remplace jamais `database_in` | Le script 05 déplace `aide-soc.db.new` vers `aide-soc.db` (mode 600) après `--update` ; nouveau `--check` code 0, nouvelle empreinte `1ca51741…` |
| Après `userdel`, la restauration des fichiers comptes laisse `aide --check` à code 4 | `useradd`/`userdel` remplacent `passwd`, `group`, `shadow` (inode différent) et modifient aussi `passwd-`, `group-`, `shadow-` ; la règle AIDE `/etc/passwd` couvre de fait `passwd-` | Les fichiers `-` sont restaurés avec les originaux, puis un rebase contrôlé `aide --update` + déplacement de la base est effectué ; les empreintes d'origine des fichiers applicatifs sont vérifiées par `cmp` |
| `aide --init` ne crée pas directement `aide-soc.db` | AIDE écrit la base initiale dans `aide-soc.db.new` | Le script 03 copie `aide-soc.db.new` vers `aide-soc.db` (mode 600) et vérifie la taille, l'empreinte et le code 0 de `--check` |
| Premières captures 800×600 tronquées à droite (`ACTIVATE`, ligne timer, chemin de rapport, ligne d'alerte) | La console texte 800×600 affiche 80 colonnes, pas 98 | Sorties raccourcies (champs `prochain` et `unite` reformatés en awk, hash sur plusieurs lignes), ligne d'alerte repliée avec `fold -s -w 72`, prévisualisation `awk` vérifiant ≤ 78 colonnes, six captures refaites |
| Sortie du rapport AIDE non listée par `grep '^(added\|changed): '` | Le rapport AIDE 0.17 utilise des symboles (`f+++++++++++++++++: /chemin`, `f >.... m i.H : /chemin`) et non des préfixes textuels | Extraction corrigée sur `^[fdl][^:]*: /` ; les 2 ajouts et les 8 modifications sont visibles dans le journal 04 et la capture 04 |
| `bin/vmexec.py` ne préfixe `sudo` qu'à la première commande | Le préfixe s'applique au script distant, pas aux commandes internes | Scripts `.sh` autonomes exécutés par `vmexec.py` ; contrôles ponctuels par `ssh` avec `sudo bash` sur un script copié dans `/tmp` |
| `userdel -r soc-backdoor` affiche un avertissement de boîte mail | Le compte de test n'a pas de boîte `/var/mail/soc-backdoor` | Message bénin filtré dans le journal 05 ; `id soc-backdoor` confirme `no such user` |

## Durée et publication

- Durée : environ 35 minutes de travail effectif le 1er janvier 2027
  (12:03–12:18 WAT environ) : démarrage de la VM, installation AIDE,
  configuration, initialisation, scénario de 5 altérations, attente du cycle
  timer (60 s), nettoyage/rebase, captures, schéma et rédaction.
- La VM `lab-linux-04` est remise sur l'instantané `base-propre-2026-11-15`
  puis arrêtée ; aucune VM laissée allumée.
- Publication : 1er janvier 2027 sur `main` du dépôt privé `sysadmin-lab`
  (branche dédiée, PR et CI verte).
- Contrôles : `python3 tools/check_projects.py 516 --strict` (0 erreur,
  0 avertissement) et `python3 bin/verifier_catalogue.py` (catalogue
  cohérent).
- Auteur : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- Suite possible : centraliser les alertes FIM vers un SIEM (Wazuh manager ou
  Graylog), signer le rapport avec une clé hors ligne, ajouter une liste
  blanche de maintenance planifiée (`aide --update` contrôlé) et coupler la
  détection à une réponse automatique (isolation du compte, blocage réseau).
