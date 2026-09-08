# Installer Zabbix server et superviser un premier hôte Linux

## Objectif

Installer un **serveur de supervision Zabbix 7.0.22** sur une VM Debian 13
(`srv-zabbix`) avec MariaDB, le serveur Zabbix, le frontend web PHP sous Apache
et l’API JSON-RPC, puis **superviser réellement un premier hôte Linux**
(`hote-zabbix`, Debian 13) via l’agent Zabbix : création du groupe et de
l’hôte par API, liaison du modèle officiel « Linux by Zabbix agent », collecte
effective et preuve de **plus de 5 métriques** (ping, version, hostname,
uname, uptime, charge CPU, utilisation CPU, mémoire disponible, occupation
mémoire) dans l’interface web et en base.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | QEMU/KVM (accélération KVM, `-cpu host`), 2 VM lancées avec `-netdev user` + `-netdev socket,mcast=230.0.0.1:12345` |
| VM serveur | `srv-zabbix` — Debian GNU/Linux 13 (trixie), noyau `6.12.57+deb13-amd64`, 1,5 Gio RAM, 2 vCPU |
| VM hôte supervisé | `hote-zabbix` — Debian GNU/Linux 13 (trixie), même noyau, 1 Gio RAM, 2 vCPU |
| Réseau du lab | LAN partagé `192.168.56.0/24` sur `ens4` : serveur `.10`, hôte `.20` ; `ens3` en NIC user `10.0.2.15/24` pour Internet et SSH |
| Accès | SSH clé `ed25519` : `127.0.0.1:2297` → `srv-zabbix:22`, `127.0.0.1:2298` → `hote-zabbix:22` ; frontend web `http://127.0.0.1:8081` → `srv-zabbix:80` |
| Paquets (serveur) | `zabbix-server-mysql` 1:7.0.22+dfsg-1~deb13u1, `zabbix-frontend-php` 7.0.22, `zabbix-agent` 7.0.22, `mariadb-server` 1:11.8.9, `apache2` 2.4.72, `php8.4-mysql` 8.4.29 |
| Paquet (hôte) | `zabbix-agent` 1:7.0.22+dfsg-1~deb13u1 |
| Base de données | MariaDB `zabbix` — 203 tables, version de schéma `7000000`, écoute `127.0.0.1:3306` |
| Modèle supervisé | « Linux by Zabbix agent » (`templateid=10001`), groupe « Lab Linux » (`groupid=22`), hôte `hote-zabbix` (`hostid=10680`) |
| Secrets | Mot de passe MariaDB généré sur la VM (`/root/.zabbix-db.env`) ; mot de passe Admin changé par API et stocké dans `/root/.zabbix-admin.env` (0600) — aucun secret publié |
| Recette navigateur | `agent-browser` (Chromium headless) pour les captures réelles du frontend |

## Architecture

![Architecture Zabbix : srv-zabbix et hote-zabbix sur le LAN 192.168.56.0/24](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg).

```
Poste hôte : http://127.0.0.1:8081 (hostfwd)          SSH 2297 / 2298 (hostfwd)
                    │                                           │
                    ▼                                           ▼
      ┌───────────────────────────┐  TCP 10050   ┌───────────────────────────┐
      │ srv-zabbix 192.168.56.10  │ ───────────► │ hote-zabbix 192.168.56.20 │
      │ Apache 2.4.72 + PHP 8.4   │  (collecte)  │ zabbix-agent 7.0.22       │
      │ Zabbix server 7.0.22      │ ◄─────────── │ :10050 — Server=.10       │
      │ MariaDB 11.8.9 (zabbix)   │  TCP 10051   │ Debian 13 · 2 vCPU        │
      └───────────────────────────┘  (actifs)    └───────────────────────────┘
                 LAN partagé 192.168.56.0/24 — ens4 — socket multicast 230.0.0.1:12345
                 ens3 (NIC user) 10.0.2.15/24 sur chaque VM : Internet, apt, SSH
```

- **`srv-zabbix` (`.10`)** : pile complète sur une seule VM — Apache sert le
  frontend Zabbix 7.0.22 depuis `/usr/share/zabbix` (vhost dédié
  [`configs/apache-vhost-zabbix.conf`](configs/apache-vhost-zabbix.conf)),
  le démon `zabbix_server` écoute `10051` et dialogue avec MariaDB en local
  ([`configs/zabbix-server.conf`](configs/zabbix-server.conf)). Le frontend
  lit `/etc/zabbix/zabbix.conf.php` ([`configs/zabbix-frontend.conf.php`](configs/zabbix-frontend.conf.php)).
- **`hote-zabbix` (`.20`)** : seul l’agent est installé ; il écoute en
  `0.0.0.0:10050` et `[::]:10050`, configuré avec `Server=192.168.56.10`,
  `ServerActive=192.168.56.10`, `Hostname=hote-zabbix`
  ([`configs/zabbix-agent-hote.conf`](configs/zabbix-agent-hote.conf)).
- **Enregistrement par API** : `scripts/04-enregistrer-hote-zabbix.py` crée le
  groupe « Lab Linux », l’hôte `hote-zabbix` (interface agent type 1,
  principale, `192.168.56.20:10050`), lie le modèle « Linux by Zabbix agent »
  et attend les premières valeurs. L’hôte est supervisé (`status=0`) et son
  interface est `disponible=1` sans erreur.
- **Réseau** : les deux VM partagent le même segment `ens4`
  ([`configs/reseau-lab.conf`](configs/reseau-lab.conf)) ; le ping croisé est
  à 0 % de perte et l’agent répond au serveur.

## Étapes clés

1. **Préparation des VM** — création des deux VM Debian 13 à partir de l’ISO
   `debian-13.2.0-amd64-netinst.iso` (`bin/lab.py install`), puis lancement
   QEMU manuel avec 2 NICs chacune (NIC user + socket multicast partagé).
2. **Identité et réseau** — [`scripts/01-configurer-reseau-serveur.sh`](scripts/01-configurer-reseau-serveur.sh)
   fixe `srv-zabbix.lab.local` et `192.168.56.10/24` sur `ens4` ;
   [`scripts/03-configurer-hote-agent.sh`](scripts/03-configurer-hote-agent.sh)
   fixe `hote-zabbix.lab.local`, `192.168.56.20/24`, vérifie la jointure
   (ping 2/2, 0 % de perte), installe l’agent 7.0.22 et pose `Server`,
   `ServerActive`, `Hostname`.
3. **Installation du serveur** — [`scripts/02-installer-zabbix-serveur.sh`](scripts/02-installer-zabbix-serveur.sh)
   installe MariaDB, `zabbix-server-mysql`, `zabbix-frontend-php`,
   `zabbix-agent`, Apache et `php8.4-mysql` ; génère le mot de passe DB sur la
   VM ; crée la base `zabbix` et importe `schema.sql.gz`, `images.sql.gz`,
   `data.sql.gz` (203 tables, schéma `7000000`) ; configure et active
   `zabbix-server` ; écrit `/etc/zabbix/zabbix.conf.php` et le vhost Apache
   `zabbix.conf` puis recharge Apache. Contrôles : `GET / → HTTP 200`,
   `apiinfo.version → 7.0.22`, ports `80`, `3306`, `10050`, `10051`.
4. **Durcissement du compte API** — remplacement du mot de passe par défaut
   du compte `Admin` avec `current_passwd`, nouveau secret aléatoire conservé
   uniquement dans `/root/.zabbix-admin.env` (0600) sur la VM.
5. **Enregistrement de l’hôte** — [`scripts/04-enregistrer-hote-zabbix.py`](scripts/04-enregistrer-hote-zabbix.py)
   via l’API JSON-RPC locale : groupe « Lab Linux », hôte `hote-zabbix`
   (`192.168.56.20:10050`), modèle « Linux by Zabbix agent » ; attente des
   premières remontées (12 items valorisés au premier palier stable).
6. **Vérification de bout en bout** — [`scripts/05-verifier-supervision.sh`](scripts/05-verifier-supervision.sh)
   sur le serveur : état des 4 services, ports en écoute, interrogation
   directe de l’agent par `zabbix_get`, contrôle API (hôte, groupe, modèle,
   interface, items, triggers). [`scripts/06-verifier-hote-agent.sh`](scripts/06-verifier-hote-agent.sh)
   contrôle l’agent côté hôte (service, écoute, configuration, système).
7. **Captures réelles** — session `agent-browser` sur `http://127.0.0.1:8081` :
   page de connexion, tableau de bord global, liste des hôtes, dernières
   données de `hote-zabbix`.

## Résultat prouvé

| Capture | Ce qu’elle montre |
|---|---|
| ![connexion Zabbix](screenshots/01-zabbix-connexion.png) | Page de connexion du frontend Zabbix 7.0.22 « Supervision Lab » servie par Apache sur `127.0.0.1:8081` (champs Username / Password, bouton Sign in) |
| ![tableau de bord](screenshots/02-zabbix-tableau-de-bord.png) | Tableau de bord « Global view » après connexion : Zabbix server is running, version 7.0.22, compteurs d’hôtes, d’items et de triggers |
| ![hôtes](screenshots/03-zabbix-hotes.png) | Liste des hôtes : `hote-zabbix (Debian 13)` visible à côté de `Zabbix server`, colonne Availability renseignée |
| ![dernières données](screenshots/04-zabbix-donnees-hote.png) | Latest data de `hote-zabbix` (fenêtre 1440×1800) : lignes de métriques agent et système remontées avec leurs valeurs, dont `agent.ping`, `agent.version`, `system.hostname`, `system.uname`, `system.uptime`, charge CPU, mémoire et système de fichiers |

Valeurs mesurées sur le serveur lors de la vérification finale
([`logs/05-verification-supervision.log`](logs/05-verification-supervision.log)) :

| Métrique (`key_`) | Dernière valeur en base | Unité |
|---|---|---|
| `agent.ping` | `1` | — |
| `agent.version` | `7.0.22` | — |
| `system.hostname` | `hote-zabbix` | — |
| `system.uname` | `Linux hote-zabbix 6.12.57+deb13-amd64 #1 SMP PREEMPT_DYNAMIC Debian 6.12.57-1 (2025-11-05) x86_64` | — |
| `system.uptime` | `605` | s |
| `system.cpu.load[all,avg1]` | `0.004883` | — |
| `system.cpu.util` | `0.192019` | % |
| `vm.memory.size[available]` | `804061184` | B |
| `vm.memory.utilization` | `20.709281` | % |

Synthèse du contrôle API : **version 7.0.22**, hôte `hote-zabbix` en
`status=0` (surveillé), groupe **Lab Linux**, modèle **Linux by Zabbix
agent**, interface **192.168.56.20:10050 (agent passif) disponible=1** sans
erreur, **105 items actifs dont 101 valorisés** (2 non supportés),
**0 problème en cours**. Côté serveur : `mariadb`, `zabbix-server`,
`zabbix-agent`, `apache2` tous `active` ; ports `80`, `3306` (loopback),
`10050`, `10051` en écoute. Côté hôte : agent `active`, écoute `10050`,
`Server=192.168.56.10`, `ServerActive=192.168.56.10`,
`Hostname=hote-zabbix`, Debian 13 noyau `6.12.57+deb13-amd64`, 2 vCPU,
967 Mio de RAM, racine 5,6 Gio dont 4,6 libres (14 % utilisé).

Journaux bruts (horodatés, publiés tels quels) :

- [`logs/01-configuration-reseau-serveur.log`](logs/01-configuration-reseau-serveur.log)
  — identité et adresses de `srv-zabbix` (`ens3` 10.0.2.15/24, `ens4` 192.168.56.10/24).
- [`logs/02-installation-serveur-zabbix.log`](logs/02-installation-serveur-zabbix.log)
  — paquets, base 203 tables / schéma 7000000, services, `GET / → 200`, API 7.0.22, ports.
- [`logs/03-configuration-hote-agent.log`](logs/03-configuration-hote-agent.log)
  — identité, `ens4` 192.168.56.20/24, ping croisé 0 %, agent 7.0.22 et configuration.
- [`logs/04-enregistrement-hote-zabbix.log`](logs/04-enregistrement-hote-zabbix.log)
  — création du groupe, de l’hôte et de l’interface par API, modèle lié, premières valeurs.
- [`logs/05-verification-supervision.log`](logs/05-verification-supervision.log)
  — services, ports, `zabbix_get`, 9 métriques valorisées, interface disponible, 0 problème.
- [`logs/06-verification-hote-agent.log`](logs/06-verification-hote-agent.log)
  — contrôle côté hôte supervisé.

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| `bin/lab.py start` refuse de démarrer les VM (`Parameter 'server' expects 'on' or 'off'`) | Le helper écrit `-monitor unix:…,server,nowait`, syntaxe refusée par QEMU récent, et laisse des `monitor.sock` obsolètes | Lancement QEMU manuel avec `server=on,wait=off` après suppression des `monitor.sock` |
| Paquets Debian 13 sans `zabbix-sql-scripts` ni `zabbix-apache-conf` | La Debian 13 fournit le schéma sous `/usr/share/zabbix-server-mysql/{schema,images,data}.sql.gz` et aucun vhost prêt à l’emploi | Import manuel du schéma (203 tables, `7000000`) et vhost Apache dédié `/etc/apache2/sites-available/zabbix.conf` activé par `a2ensite` |
| L’API répondait `Config file does not exist.` alors que `/etc/zabbix/web/zabbix.conf.php` existait | Le frontend Debian 13 lit `/etc/zabbix/zabbix.conf.php` (constante `CONFIG_FILE_PATH` de `CConfigFile.php`) | Fichier écrit au chemin attendu, propriétaire `www-data`, mode 640 |
| `user.update: Invalid parameter "/auth": a character string is expected` | Depuis Zabbix 7.0 le jeton de session se transmet dans l’en-tête `Authorization: Bearer <token>` et non plus dans le champ JSON `auth` | Helper API adapté pour envoyer le jeton dans l’en-tête |
| Changement du mot de passe `Admin` refusé (`Session terminated, re-login, please` / `Current password is mandatory`) | L’API exige `current_passwd` pour modifier le mot de passe de l’utilisateur connecté | Appel `user.update` avec `current_passwd` et nouveau mot de passe aléatoire, stocké dans `/root/.zabbix-admin.env` (0600) |
| `user.login` avec `userData: true` renvoyait un objet au lieu du jeton, puis `Invalid params` | L’option renvoie les données utilisateur en plus du jeton ; le jeton doit être une chaîne | Appel `user.login` sans `userData`, jeton seul conservé en mémoire |
| Trigger « Linux: {HOST.NAME} has been restarted » en problème juste après l’enregistrement | La règle se déclenche quand l’uptime de l’hôte est inférieur à 10 minutes, le temps que le déclencheur se réévalue | Attente de la fenêtre, puis nouvelle vérification : `Problèmes en cours : 0 — aucun` |
| Capture « Latest data » tronquée à 1280×633 | Viewport par défaut trop court pour la liste complète des items | Viewport porté à 1440×1800 et capture refaite |

## Durée et publication

- Déroulé : création des VM, identité et réseau, installation du serveur
  Zabbix et de sa base, durcissement du compte API, enregistrement de l’hôte
  par API, vérifications serveur et hôte, captures du frontend, schéma,
  README et audit.
- Date de publication : 20 décembre 2026.
- Auteur : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- Suite possible : ajouter des déclencheurs et actions de notification
  (courriel/Telegram), superviser d’autres hôtes et équipements réseau par
  SNMP, créer un tableau de bord dédié par service, puis automatiser
  l’enrôlement des hôtes par Ansible ou autodécouverte réseau.
