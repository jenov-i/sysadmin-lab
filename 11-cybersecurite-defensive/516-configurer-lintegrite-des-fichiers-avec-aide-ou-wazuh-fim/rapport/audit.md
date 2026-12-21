# Rapport d'audit — surveillance d'intégrité de fichiers avec AIDE

Projet `11-516` · `lab-linux-04` (192.168.99.14) · 1er janvier 2027

## Fiche 1 — Contexte et cadre

L'objectif est de **configurer une surveillance d'intégrité de fichiers (FIM)**
réelle et de prouver qu'une altération suspecte est détectée puis traitée. Le
scénario retenu est une chaîne de persistance « insider » en cinq actions
(configuration applicative, binaire métier, règle `sudoers`, tâche `cron`,
compte local backdoor), appliquée sur `lab-linux-04`. L'outil choisi est
**AIDE 0.17.4**, installé depuis les dépôts Ubuntu 22.04.

Le cadre est un laboratoire local isolé : une seule VM du parc VMware
(`lab-linux-04`), réseau NAT `192.168.99.0/24`, instantané de référence
`base-propre-2026-11-15`, aucune cible externe et aucun secret réel. Les
fichiers surveillés sont des fichiers de configuration système et une petite
application de démonstration créée pour le projet. Les originaux sont
sauvegardés dans `/var/backups/516` avant l'altération et restaurés au
nettoyage.

## Fiche 2 — Périmètre et cible

| Élément | Valeur |
|---|---|
| VM cible | `lab-linux-04`, 192.168.99.14 |
| Système | Ubuntu 22.04.5 LTS, noyau `5.15.0-203-generic` |
| Outil FIM | AIDE `0.17.4-1ubuntu0.2` (`aide`, `aide-common`) |
| Base d'intégrité | `/var/lib/aide/aide-soc.db` (600 `root:root`) |
| Configuration | `/etc/aide/aide-soc.conf` (640 `root:root`, 1 119 octets) |
| Planificateur | `aide-fim.timer` (60 s) → `aide-fim.service` (oneshot) |
| Script de contrôle | `/usr/local/sbin/aide-fim-check.sh` (750 `root:root`) |
| Journal FIM | `/var/log/aide-fim.log` (640 `root:root`) |
| Rapports d'alerte | `/var/log/aide-fim-AAAAMMJJTHHMMSS.txt` |
| Alertes syslog | `logger -p auth.warning -t aide-fim` |
| Instantané de référence | `base-propre-2026-11-15` (restauré en fin de projet) |

La configuration AIDE du paquet (`/etc/aide/aide.conf` et
`/etc/aide/aide.conf.d/`) reste intacte : le projet utilise une configuration
dédiée passée explicitement par `--config`, ce qui évite de perturber la
surveillance système par défaut.

## Fiche 3 — Installation et choix AIDE plutôt que Wazuh FIM

[`scripts/01-installer-aide.sh`](../scripts/01-installer-aide.sh)
([journal 01](../logs/01-installation-aide.txt)) installe les paquets par
`apt-get` puis relève l'état :

- `aide` et `aide-common` `0.17.4-1ubuntu0.2` installés ;
- binaires `/usr/bin/aide` et `/usr/sbin/aideinit` ;
- `/etc/aide/aide.conf` (6 922 octets, 644 `root:root`) et 56 fichiers de
  règles dans `/etc/aide/aide.conf.d/` fournis par le paquet ;
- aucun timer systemd fourni : le paquet Debian apporte uniquement
  `/etc/cron.daily/aide`, insuffisant pour un contrôle à la minute ;
- `aide --version` affiche `Aide 0.17.4` et les algorithmes compilés ;
- `dpkg-query` avant installation confirme qu'aucun paquet AIDE n'était
  présent.

**Pourquoi AIDE et pas Wazuh FIM ?** Wazuh FIM suppose un agent Wazuh
connecté à un manager (projet 11-501 / 11-538) : son intérêt est la
centralisation et la corrélation multi-hôtes. Ici l'objectif est un contrôle
local, sans dépendance réseau, rapide à déployer sur une VM isolée. AIDE
répond au besoin avec une base d'empreintes locale, un code retour exploitable
et des rapports texte horodatés. Wazuh FIM reste l'alternative recommandée
pour un parc : `syscheck` (agent) envoie les modifications au manager, qui
gère les règles, la rétention et les tableaux de bord. Le script
`aide-fim-check.sh` peut d'ailleurs être remplacé par un agent Wazuh sans
changer la politique de surveillance décrite en fiche 4.

## Fiche 4 — Configuration FIM, portée et planification

Le déploiement est assuré par
[`scripts/02-deployer-fim.sh`](../scripts/02-deployer-fim.sh)
([journal 02](../logs/02-deploiement-fim.txt)) à partir des fichiers de
[`configs/`](../configs/) :

1. **Fichiers surveillés de démonstration** : `/srv/app/config.yml`
   (`application: soc-demo`, `environment: lab`, `listen: 127.0.0.1:8080`,
   `log_level: info`, `integrity_check: enabled`),
   `/srv/app/healthcheck.sh` et `/usr/local/bin/appctl`, avec empreintes
   SHA-256 initiales publiées dans le journal 02.
2. **Configuration AIDE** (`configs/aide-soc.conf`) : base
   `/var/lib/aide/aide-soc.db`, sortie `aide-soc.db.new`, pas de gzip,
   `report_level=changed_attributes`, `report_summarize_changes=yes`,
   `report_grouped=yes`, `log_level=warning`. Deux groupes d'attributs :
   - `SOCETC = p+i+n+u+g+s+b+m+sha256` pour `/etc/sudoers`,
     `/etc/sudoers.d`, `/etc/passwd`, `/etc/group`, `/etc/shadow`,
     `/etc/ssh/sshd_config`, `/etc/cron.d`, `/etc/systemd/system` ;
   - `SOCAPP = p+i+n+u+g+s+b+m+c+sha256` pour `/usr/local/bin` et
     `/srv/app` (ajout de `ctime` pour les contenus applicatifs) ;
   - exclusion `!/etc/sudoers.d/README`.
3. **Boucle de contrôle** (`configs/aide-fim-check.sh`) : verrou `flock`
   dans `/run/aide-fim.lock`, refus si la base est absente (`BASE ABSENTE`),
   exécution `aide --config … --check`, journalisation horodatée
   (`OK aucune modification (code 0)` ou `ALERTE FIM : modifications
   detectees (code N) rapport=…`), copie du rapport complet dans
   `/var/log/aide-fim-<horodatage>.txt` et émission `logger -p auth.warning -t
   aide-fim`.
4. **Unités systemd** : `aide-fim.service` (`Type=oneshot`, `Nice=10`,
   `IOSchedulingClass=idle`) et `aide-fim.timer` (`OnBootSec=30s`,
   `OnUnitActiveSec=60s`, `AccuracySec=5s`, `Persistent=true`), activées par
   `systemctl enable --now aide-fim.timer`.

Validation : `aide --config-check --config=/etc/aide/aide-soc.conf` rend
code 0 sans avertissement, et le timer est `active / enabled`.

## Fiche 5 — Initialisation de la base d'intégrité

[`scripts/03-initialiser-base.sh`](../scripts/03-initialiser-base.sh)
([journal 03](../logs/03-initialisation-base.txt)) :

- avant initialisation, aucun fichier `/var/lib/aide/aide-soc.db*` n'existe et
  le timer journalise `BASE ABSENTE (/var/lib/aide/aide-soc.db)` à chaque
  cycle (11:06:41 et 11:06:48 UTC) ;
- `aide --config=/etc/aide/aide-soc.conf --init` s'exécute à 11:06:52 UTC
  (durée 0 s), code retour 0, et écrit `aide-soc.db.new` ;
- le script copie `aide-soc.db.new` vers `aide-soc.db` (mode 600) :
  **18 734 octets**, SHA-256
  `e85894fef69e3eeb656b43fc61324bf7e5d09e73cff5f6201515a6324cf45f2d` ;
- le contrôle immédiat `aide --check` retourne **code 0** (aucune différence)
  avec `AIDE 0.17.4` ;
- le résumé AIDE compte **166 entrées** (fichiers et répertoires surveillés).

La base est désormais la référence : toute modification de contenu, de
permission, de propriétaire, de taille, de mtime/ctime ou d'inode d'une entrée
surveillée produit un écart.

## Fiche 6 — Scénario d'altération réel

[`scripts/04-simuler-modifications.sh`](../scripts/04-simuler-modifications.sh)
([journal 04](../logs/04-modifications-et-detection.txt)) sauvegarde d'abord
les originaux (`config.yml`, `appctl`, `passwd`, `group`, `shadow`) dans
`/var/backups/516`, puis applique cinq actions horodatées le 1er janvier 2027
à 11:11:23 UTC :

| # | Action | Détail | Empreinte / preuve |
|---|---|---|---|
| a | `/srv/app/config.yml` modifié | `log_level: info` → `debug`, ajout de `debug_token: backdoor-516` | SHA-256 `2b34991e…1872` |
| b | `/usr/local/bin/appctl` remplacé | script piégé avec commentaire « persistance backdoor 11-516 » et ligne de session externe | SHA-256 `678db12d…8eb3` |
| c | `/etc/sudoers.d/ops-backdoor` créé | `soc-backdoor ALL=(ALL) NOPASSWD: ALL`, validé par `visudo -cf` (`parsed OK`) | SHA-256 `c81f093f…2ccb9` |
| d | `/etc/cron.d/516-persistance` créé | `* * * * * root /usr/local/bin/appctl health` | SHA-256 `b93d172c…d38d` |
| e | compte `soc-backdoor` créé | `useradd -m -s /bin/bash`, uid 1001 | `/etc/passwd` `054541af…8d31`, `/etc/shadow` `9307e2c7…a686` |

Les fichiers créés reçoivent des permissions cohérentes (440 pour la règle
sudoers, 644 pour le cron, 755 pour l'appctl piégé). Le scénario est
reproductible et réversible : tous les originaux sont conservés avant
altération et les fichiers comptes sont restaurés à l'identique au nettoyage.

## Fiche 7 — Détection immédiate et détection automatique

**Détection immédiate** (même seconde, 11:11:23 UTC) :
`aide --config=/etc/aide/aide-soc.conf --check` rend **code 5** (bitmask AIDE
`1=ajouts + 4=modifications`). Le résumé réel est :

- `Total number of entries: 166`
- `Added entries: 2`
- `Removed entries: 0`
- `Changed entries: 8`

Entrées ajoutées : `/etc/cron.d/516-persistance`,
`/etc/sudoers.d/ops-backdoor`. Entrées modifiées : `/etc/sudoers.d`,
`/etc/cron.d`, `/etc/passwd`, `/etc/group`, `/etc/shadow`, `/srv/app`,
`/srv/app/config.yml`, `/usr/local/bin/appctl`. Les rapports détaillés
montrent les attributs modifiés (taille, mtime, ctime, SHA-256, inode).

**Détection automatique** : le timer `aide-fim.timer` déclenche le cycle
suivant ~56 s après l'altération. Le service écrit dans
`/var/log/aide-fim.log` :

```
2027-01-01T11:12:19+00:00 ALERTE FIM : modifications detectees (code 5) rapport=/var/log/aide-fim-20270101T111219.txt
```

Le rapport complet `/var/log/aide-fim-20270101T111219.txt` (4 095 octets)
contient le même résumé (`Total 166`, `Added 2`, `Removed 0`, `Changed 8`) et
les détails. Le script émet en complément `logger -p auth.warning -t
aide-fim "ALERTE FIM code=5 rapport=…"`, ce qui place l'alerte dans le
journal d'authentification/syslog.

## Fiche 8 — Journal, alertes et exploitation SOC

La supervision produit trois niveaux de preuve exploitables par un opérateur :

1. **Journal courant** `/var/log/aide-fim.log` (640 `root:root`) : une ligne
   par cycle horodatée en UTC (`OK` ou `ALERTE FIM` + code + chemin du
   rapport). Après nettoyage, le journal est remis à zéro puis journalise
   `OK aucune modification (code 0)`.
2. **Rapport détaillé horodaté** `/var/log/aide-fim-20270101T111219.txt` :
   sections `Summary`, `Added entries`, `Changed entries`, `Detailed
   information about changes` (tailles, mtimes, inodes, empreintes SHA-256).
   Il est mis à part (640) et peut être collecté par un SIEM ou un agent
   Wazuh/Graylog.
3. **Alerte syslog** : `logger -p auth.warning -t aide-fim`, intégrable dans
   `rsyslog`/`auth.log` et dans une règle d'alerte (par exemple nom d'hôte +
   `aide-fim` + `ALERTE FIM`).

Le verrou `flock` empêche deux contrôles simultanés, et `Nice=10` +
`IOSchedulingClass=idle` limitent l'impact sur la production. Le code retour
AIDE est conservé dans la ligne d'alerte (`code 5`), ce qui permet de
distinguer une simple modification (4) d'un ajout (1) ou d'une suppression (2).

## Fiche 9 — Limites et problèmes rencontrés

| Problème | Cause | Correctif / traitement |
|---|---|---|
| Avertissements `special characters in group names are DEPRECATED` au `config-check` | Groupes nommés `SOC_ETC` / `SOC_APP` avec underscore | Renommés `SOCETC` / `SOCAPP`, fichier recopié, script 02 rejoué ; `config-check` code 0 sans avertissement |
| `04-simuler-modifications.sh` : `[: 0\n0: integer expression expected` répété | `AVANT=$(grep -c … || echo 0)` : `grep -c` affiche déjà `0` quand il ne trouve rien puis sort en erreur, le `|| echo 0` ajoute un deuxième `0` | Suppression du `|| echo 0`, valeur par défaut `${AVANT:-0}` ; script rejoué après restauration, alerte timer détectée en ~56 s |
| `aide --update` ne remplace pas la base (`--check` reste à code 4) | AIDE écrit la nouvelle base dans `database_out` (`aide-soc.db.new`) sans écraser `database_in` | Le script 05 déplace `aide-soc.db.new` vers `aide-soc.db` (600) après `--update` ; contrôle suivant code 0 et nouveau SHA-256 `1ca51741…` |
| `--check` reste à code 4 après restauration des comptes | `useradd`/`userdel` remplacent `passwd`, `group`, `shadow` (inode neuf) et modifient `passwd-`, `group-`, `shadow-` ; AIDE couvre aussi ces fichiers suffixés | Restauration des fichiers `-` avec les originaux, `cmp` identique pour les contenus, puis rebase contrôlé `--update` + déplacement de la base |
| `aide --init` ne crée pas directement `aide-soc.db` | AIDE écrit la base initiale dans `aide-soc.db.new` | Le script 03 copie `aide-soc.db.new` vers `aide-soc.db` et vérifie taille, SHA-256 et `--check` code 0 |
| Premières captures 800×600 coupées à droite | La console 800×600 affiche 80 colonnes (pas 98) | Sorties raccourcies, champs systemd reformatés en `awk`, alerte repliée avec `fold -s -w 72`, contrôle `awk` ≤ 78 colonnes, six captures refaites |
| Le rapport AIDE n'est pas trouvé par `grep '^(added\|changed): '` | Le format AIDE 0.17 utilise `f+++++++++++++++++: /chemin` et `f >.... m i.H : /chemin` | Extraction sur `^[fdl][^:]*: /` ; journal 04 et capture 04 corrigés |
| `bin/vmexec.py` ne préfixe `sudo` qu'à la première commande | Le préfixe s'applique au script distant, pas aux commandes internes | Scripts `.sh` autonomes exécutés par `vmexec.py`, contrôles ponctuels par `ssh` avec `sudo bash` |
| `userdel -r` signale une boîte mail absente | Compte de test sans `/var/mail/soc-backdoor` | Message bénin filtré dans le journal 05 ; `id` confirme la suppression |

Autres limites de la solution :

- AIDE est une détection **a posteriori** : le timer à 60 s laisse une fenêtre
  d'altération avant l'alerte ; pour un temps réel strict, utiliser
  `inotify`/`auditd` (projet 11-518) ou Wazuh FIM avec *who-data*.
- La base d'empreintes est locale : un attaquant root peut tenter de la
  manipuler ; elle doit être sauvegardée hors ligne ou répliquée sur un
  serveur distant, et le script limite seulement les accidents (verrou).
- La politique surveille 10 chemins ciblés, pas tout le système : il faut
  étendre les règles `/etc`, `/bin`, `/usr/bin` selon le risque, en acceptant
  le coût de calcul et le bruit des mises à jour.
- Les mises à jour légitimes doivent être suivies d'un `aide --update`
  encadré (fenêtre de maintenance, revue du rapport, sauvegarde de la base) ;
  sans ce processus, les faux positifs de mises à jour noient les vraies
  alertes.
- AIDE ne fournit pas de tableau de bord ni de corrélation : pour un SOC,
  l'étape suivante est l'envoi des rapports et lignes `ALERTE FIM` vers Wazuh
  ou Graylog (projets 11-501, 11-538, 21-15).

## Fiche 10 — Nettoyage, contre-vérification et conclusion

[`scripts/05-nettoyer-et-verifier.sh`](../scripts/05-nettoyer-et-verifier.sh)
([journal 05](../logs/05-nettoyage-et-preuve.txt)) rétablit l'état propre :

- `soc-backdoor` supprimé (`id` → `no such user`) ;
- `/etc/sudoers.d/ops-backdoor` et `/etc/cron.d/516-persistance` retirés ;
- contenus restaurés et comparés aux originaux (`cmp` identique pour
  `config.yml`, `appctl`, `passwd`, `group`, `shadow` ; `passwd-`, `group-`,
  `shadow-` restaurés aussi) ;
- SHA-256 restaurés : `config.yml`
  `a5d8d269d286a9198310e2f902fc8a55ea6d375376c8eeb177ba0a13d1a1b4c5`,
  `appctl`
  `492ed9633c0a9f222b54c8c882cb5850626bd823b39060a0fe183962fbdbfe1a` ;
- `aide --update` + déplacement de `aide-soc.db.new` vers `aide-soc.db` :
  base 18 734 octets, SHA-256
  `1ca51741db4d03d14393120ab0b7059db2ce16f373fbb26d7864b9f6900c87c9` ;
- `aide --check` final : **code 0** ; journal du timer remis à zéro puis
  cycle propre `OK aucune modification (code 0)` ; `aide-fim.timer`
  `active / enabled` ; aucun rapport de test résiduel ;
- la VM a ensuite été restaurée sur `base-propre-2026-11-15` et arrêtée.

Conclusion : la chaîne **installation → configuration FIM dédiée →
initialisation de base → 5 altérations réelles → détection immédiate
(code 5, 2 ajouts / 8 modifications) → alerte automatique du timer (≈56 s,
rapport horodaté + syslog) → nettoyage, rebase et contrôle code 0** est
reproductible sur une VM Ubuntu 22.04. AIDE fournit une preuve locale légère
et claire pour un serveur isolé ; pour un parc, les mêmes règles et alertes
doivent être centralisées via un agent Wazuh FIM ou un SIEM, avec une
sauvegarde hors ligne de la base d'empreintes et une procédure encadrée de
mise à jour après maintenance légitime.
