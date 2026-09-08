# Rapport d’audit — Installer Zabbix server et superviser un premier hôte Linux

Projet `05-201` · lab QEMU/KVM `srv-zabbix` (192.168.56.10) et `hote-zabbix`
(192.168.56.20) · 20 décembre 2026

## Fiche 1 — Contexte et besoin

Le laboratoire doit se doter d’une **supervision centralisée réelle** : un
serveur Zabbix 7.0 opérationnel avec sa base de données, son interface web et
son API JSON-RPC, et au moins un **premier hôte Linux supervisé** via l’agent
Zabbix. Le livrable attendu est concret : l’hôte doit apparaître dans
l’interface et remonter **au moins 5 métriques** (ping de l’agent, version,
nom d’hôte, noyau, uptime, charge et utilisation CPU, mémoire, système de
fichiers). Le socle doit rester reproductible par scripts, prouvable par
journaux horodatés et captures réelles, et ne publier aucun secret.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Hyperviseur | QEMU/KVM (`-enable-kvm -cpu host`), 2 VM lancées manuellement |
| VM serveur | `srv-zabbix` — Debian GNU/Linux 13 (trixie), noyau `6.12.57+deb13-amd64`, 1,5 Gio RAM, 2 vCPU, 2 NICs |
| VM supervisée | `hote-zabbix` — Debian GNU/Linux 13 (trixie), même noyau, 1 Gio RAM, 2 vCPU, 2 NICs |
| Réseau du lab | `192.168.56.0/24` sur `ens4` (socket multicast `230.0.0.1:12345`) : `.10` serveur, `.20` hôte |
| Réseau de service | `ens3` NIC user QEMU `10.0.2.15/24` : Internet, `apt`, SSH par `hostfwd` |
| Redirections | `127.0.0.1:2297 → srv:22`, `127.0.0.1:2298 → hôte:22`, `0.0.0.0:8081 → srv:80` |
| Versions | Zabbix 7.0.22 (serveur, frontend, agent), MariaDB 11.8.9, Apache 2.4.72, PHP 8.4.29 |
| Accès | SSH clé `ed25519` root, scripts poussés par `ssh 'bash -s'` |
| Livrables | `scripts/01` à `06`, `configs/` (5 extraits), `logs/01` à `06`, 4 captures PNG, schéma SVG/PNG, README, audit |
| Hors périmètre | Notifications (courriel/Telegram), SNMP, autodécouverte, haute disponibilité, TLS sur le frontend |
| Secrets | Mot de passe MariaDB et mot de passe Admin générés sur les VM, stockés dans `/root/` en mode 600, jamais publiés |

## Fiche 3 — Prérequis vérifiés

1. Deux VM Debian 13 installées par `bin/lab.py install` à partir de l’ISO
   `debian-13.2.0-amd64-netinst.iso`, avec compte root SSH par clé.
2. QEMU démarre chaque VM avec deux NICs : `ens3` en mode user (Internet,
   `hostfwd`) et `ens4` sur le socket multicast partagé
   `230.0.0.1:12345`, créant le LAN `192.168.56.0/24`.
3. `bin/lab.py start` s’est révélé inutilisable tel quel (option moniteur
   `server` refusée) : lancement manuel avec `server=on,wait=off` après
   suppression des sockets `monitor.sock` obsolètes.
4. Les VM VMware du lab (`lab-linux-01` à `04`) ont été arrêtées proprement
   (`vmrun list` = 0) pour libérer la RAM avant de lancer les deux VM QEMU
   (15 Gio au total sur l’hôte).
5. L’OS fournit Python 3, `curl`, `systemctl`, `ip`, `ss`, `zabbix_get` (côté
   serveur) ; les dépôts Debian 13 exposent Zabbix 7.0.22.
6. Aucune donnée personnelle réelle n’est traitée ; les journaux bruts
   horodatés sont conservés tels quels, sans secret.

## Fiche 4 — Architecture et flux

- **Une VM serveur unique** concentre Apache + PHP (frontend), le démon
  `zabbix_server` et MariaDB. Apache sert `/usr/share/zabbix` via le vhost
  `zabbix.conf` ; `zabbix_server` écoute `10051` (trapper) et expose ses
  pollers ; MariaDB n’écoute que sur `127.0.0.1:3306`.
- **Une VM hôte** ne porte que l’agent Zabbix 7.0.22, en écoute sur
  `0.0.0.0:10050` et `[::]:10050`, avec `Server=192.168.56.10`,
  `ServerActive=192.168.56.10`, `Hostname=hote-zabbix`.
- **Flux** : le serveur interroge l’agent en TCP `10050` (collecte passive
  des items du modèle « Linux by Zabbix agent ») ; l’agent peut aussi pousser
  ses contrôles actifs vers `192.168.56.10:10051` ; le navigateur
  d’administration atteint le frontend par `127.0.0.1:8081` (redirection QEMU
  vers le port 80 de `srv-zabbix`).
- **Plan de supervision** : groupe « Lab Linux », hôte `hote-zabbix`
  (`hostid=10680`), interface agent principale `192.168.56.20:10050`,
  modèle « Linux by Zabbix agent » (`templateid=10001`), tag
  `role=linux-lab`.

## Fiche 5 — Installation du serveur Zabbix et de la base

Exécutée par `scripts/02-installer-zabbix-serveur.sh` sur `srv-zabbix`
([`logs/02-installation-serveur-zabbix.log`](../logs/02-installation-serveur-zabbix.log)) :

1. Installation de `mariadb-server`, `zabbix-server-mysql`,
   `zabbix-frontend-php`, `zabbix-agent`, `apache2`, `php8.4-mysql` et `curl`.
   Versions relevées : Zabbix `7.0.22`, MariaDB `11.8.9`, Apache `2.4.72`,
   PHP `8.4.29`.
2. Démarrage de MariaDB ; génération d’un mot de passe aléatoire sur la VM
   (fichier `/root/.zabbix-db.env`, 0600) ; création de la base `zabbix` et
   de l’utilisateur `zabbix@localhost`.
3. Import du schéma depuis `/usr/share/zabbix-server-mysql/` :
   `schema.sql.gz`, `images.sql.gz`, `data.sql.gz`. Résultat : **203 tables**,
   version de schéma **`7000000`**.
4. Configuration de `/etc/zabbix/zabbix_server.conf` (`DBName=zabbix`,
   `DBUser=zabbix`, mot de passe injecté sans être affiché), activation et
   démarrage de `zabbix-server` : service `active`.
5. Frontend : configuration écrite dans `/etc/zabbix/zabbix.conf.php`
   (propriétaire `www-data`, mode 640), vhost Apache dédié
   `/etc/apache2/sites-available/zabbix.conf` (DocumentRoot
   `/usr/share/zabbix`, accès interdit à `conf/`, `app/`, `include/`,
   `local/`), activation par `a2ensite` et rechargement d’Apache.
6. Contrôles : `GET / → HTTP 200` (3895 octets), `apiinfo.version → 7.0.22`,
   ports en écoute `80`, `3306` (loopback), `10050`, `10051`.

## Fiche 6 — Configuration de l’hôte supervisé

Exécutée par `scripts/03-configurer-hote-agent.sh` sur `hote-zabbix`
([`logs/03-configuration-hote-agent.log`](../logs/03-configuration-hote-agent.log)) :

1. Identité `hote-zabbix.lab.local` / `hote-zabbix` et adresse statique
   `192.168.56.20/24` sur `ens4` (`/etc/network/interfaces.d/lan`).
2. Ping de jointure vers le serveur : 2 paquets transmis, 2 reçus,
   **0 % de perte** (RTT 0,468 / 1,402 ms).
3. Installation de `zabbix-agent` (`1:7.0.22+dfsg-1~deb13u1`).
4. Configuration idempotente de `/etc/zabbix/zabbix_agentd.conf` : les lignes
   `Server=`, `ServerActive=`, `Hostname=` existantes sont retirées puis les
   valeurs `192.168.56.10`, `192.168.56.10`, `hote-zabbix` ajoutées une seule
   fois (aucun doublon).
5. Activation et redémarrage de l’agent : service `active`, écoute
   `0.0.0.0:10050` et `[::]:10050`, version `7.0.22`.
6. Contrôle complémentaire par `scripts/06-verifier-hote-agent.sh` :
   Debian 13, noyau `6.12.57+deb13-amd64`, 2 vCPU, 967 Mio de RAM dont
   761 Mio disponibles, racine 5,6 Gio dont 4,6 libres (14 % utilisé).

## Fiche 7 — Enregistrement de l’hôte par API

Exécuté par `scripts/04-enregistrer-hote-zabbix.py` sur `srv-zabbix`
([`logs/04-enregistrement-hote-zabbix.log`](../logs/04-enregistrement-hote-zabbix.log)) :

1. Connexion JSON-RPC `user.login` sur `http://127.0.0.1/api_jsonrpc.php`.
   Au premier passage, le mot de passe par défaut du compte `Admin` est
   remplacé via `user.update` avec `current_passwd` ; le nouveau secret
   aléatoire est stocké dans `/root/.zabbix-admin.env` (0600) et seule sa
   présence est journalisée. Les passages suivants se reconnectent avec ce
   secret local.
2. Le jeton de session est transmis dans l’en-tête
   `Authorization: Bearer <jeton>` (exigence Zabbix 7.0).
3. Création du groupe d’hôtes **Lab Linux** (`groupid=22`).
4. Recherche du modèle **Linux by Zabbix agent** (`templateid=10001`).
5. Création de l’hôte `hote-zabbix` / « hote-zabbix (Debian 13) »
   (`hostid=10680`), interface agent type 1 principale
   `192.168.56.20:10050`, modèle lié, tag `role=linux-lab`.
6. Attente des premières valeurs : `agent.ping=1`, `agent.version=7.0.22`,
   `system.uptime=335`, charge CPU, nombre de processus, etc. ; l’hôte est
   `status=0` (surveillé) et l’interface devient disponible.

## Fiche 8 — Vérifications et résultats

Contrôle final par `scripts/05-verifier-supervision.sh`
([`logs/05-verification-supervision.log`](../logs/05-verification-supervision.log)) :

| Contrôle | Résultat mesuré |
|---|---|
| Services sur `srv-zabbix` | `mariadb`, `zabbix-server`, `zabbix-agent`, `apache2` : **4/4 active** |
| Ports en écoute | `0.0.0.0:10051`, `0.0.0.0:10050`, `[::]:10051`, `[::]:10050`, `127.0.0.1:3306`, `*:80` |
| `zabbix_get` direct sur `192.168.56.20:10050` | `agent.ping=1`, `agent.version=7.0.22`, `system.hostname=hote-zabbix`, `system.uname=Linux hote-zabbix 6.12.57+deb13-amd64 …`, `system.uptime=487`, `system.cpu.load[all,avg1]=0.035645`, `system.cpu.util=0.016689`, `vm.memory.size[available]=803237888`, `vfs.fs.size[/,free]=4880424960` |
| API `host.get` | `hote-zabbix` / `hote-zabbix (Debian 13)`, groupe `Lab Linux`, modèle `Linux by Zabbix agent` |
| Interface agent | `192.168.56.20:10050` (type 1, principale) — **disponible=1**, erreur vide |
| Items actifs | **105 items actifs, 101 valorisés** en base, 2 non supportés |
| Triggers en problème | **0 — aucun** |
| Métriques clés valorisées | **9** : `agent.ping=1`, `agent.version=7.0.22`, `system.hostname=hote-zabbix`, `system.uname=…`, `system.uptime=605`, `system.cpu.load[all,avg1]=0.004883`, `system.cpu.util=0.192019 %`, `vm.memory.size[available]=804061184 B`, `vm.memory.utilization=20.709281 %` |
| Frontend web | 4 captures réelles : connexion, tableau de bord « Global view », liste des hôtes, Latest data de `hote-zabbix` |

Le livrable « hôte visible avec 5 métriques » est dépassé : l’hôte est
visible dans l’interface et **9 métriques clés** (sur 101 items valorisés)
sont prouvées avec valeurs et horodatage en base.

## Fiche 9 — Problèmes et correctifs

| Problème | Cause | Correctif |
|---|---|---|
| `bin/lab.py start` rejetait `-monitor unix:…,server,nowait` | Syntaxe QEMU récente : `server=on/off` | Lancement manuel avec `server=on,wait=off`, suppression des `monitor.sock` obsolètes |
| Absence de `zabbix-sql-scripts` et `zabbix-apache-conf` | Découpage des paquets Debian 13 | Import du schéma depuis `/usr/share/zabbix-server-mysql/*.sql.gz`, vhost Apache dédié |
| `Config file does not exist.` côté API | Le frontend lit `/etc/zabbix/zabbix.conf.php` et non `/etc/zabbix/web/zabbix.conf.php` | Configuration écrite au bon chemin, `www-data:www-data` 640 |
| `Invalid parameter "/auth": a character string is expected` | Zabbix 7.0 attend le jeton dans l’en-tête `Authorization: Bearer` | Helper API corrigé pour envoyer l’en-tête |
| `Session terminated, re-login, please` lors du changement de mot de passe Admin | `current_passwd` obligatoire pour modifier son propre mot de passe | Ajout de `current_passwd`, secret aléatoire conservé sur la VM uniquement |
| `user.login` avec `userData: true` cassait le jeton | L’option renvoie un objet de données utilisateur | Appel sans `userData`, jeton chaîne seule |
| Trigger transitoire « Linux: {HOST.NAME} has been restarted » | Uptime de l’hôte inférieur à 10 minutes après démarrage | Nouvelle vérification après la fenêtre : 0 problème |
| Capture « Latest data » tronquée | Viewport par défaut 1280×633 trop court | Viewport 1440×1800 pour la capture 04 |

## Fiche 10 — Conclusion et suite

La supervision Zabbix est **opérationnelle et prouvée de bout en bout** :
serveur 7.0.22 avec base MariaDB (203 tables, schéma `7000000`), frontend
Apache/PHP 8.4 accessible, agent 7.0.22 enrôlé par API et supervisé
(`disponible=1`, 105 items actifs, 101 valorisés, 0 problème), 9 métriques
clés remontées et documentées, 4 captures réelles et 6 journaux bruts. Les
secrets restent confinés aux VM (`/root/*.env` en 600), et les acquis du lab
VMware n’ont pas été modifiés.

Suite possible : ajouter des actions de notification (courriel, Telegram),
superviser les autres VM et équipements réseau via SNMP, créer des tableaux
de bord par service, activer TLS sur le frontend et automatiser l’enrôlement
des hôtes (Ansible ou autodécouverte réseau).
