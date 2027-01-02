# Test d'intrusion sur un serveur Nagios / Wazuh — de la reconnaissance à la compromission root

## Objectif

Éprouver la sécurité de `lab-linux-02` (`192.168.99.12`), serveur Ubuntu
22.04.5 qui héberge **Nagios Core 4.5.14** et la pile **Wazuh 4.14.12**, dans
le cadre d'un test d'intrusion en laboratoire fermé. Le point de départ est une
seule adresse IP ; l'objectif est de mesurer jusqu'où un attaquant peut aller
sans compte ni accès privilégié. La chaîne complète est démontrée : 
reconnaissance des services, énumération d'Apache et de `/nagios`, cassage du
Basic Auth par dictionnaire, réutilisation du même mot de passe sur SSH,
élévation `root` par `sudo`, lecture des secrets Wazuh dans `/root`, puis
contrôle de l'API et du Dashboard Wazuh.

Aucune vulnérabilité logicielle n'a été exploitée : les versions relevées
(Nagios Core 4.5.14, Wazuh 4.14.12, Apache 2.4.52, OpenSSH 8.9p1) sont à jour.
La compromission repose uniquement sur des faiblesses de configuration et de
gestion des secrets.

## Environnement

| Élément | Détail |
|---|---|
| Cadre | Test d'intrusion autorisé en laboratoire fermé, sans impact sur les services |
| Périmètre | `lab-linux-02` (`192.168.99.12`) uniquement ; le poste `lab-win-02` (`.22`) est hors périmètre et hors ligne |
| Hyperviseur | VMware Workstation, réseau NAT `192.168.99.0/24`, passerelle `192.168.99.2` |
| Poste d'attaque | Kali GNU/Linux, `192.168.99.134/24` (hôte `kali`) |
| Cible | `lab-linux-02`, Ubuntu 22.04.5 LTS, noyau `5.15.0-198-generic` |
| Services exposés | `22` OpenSSH 8.9p1 Ubuntu 3ubuntu0.18 · `80` Apache 2.4.52 · `1514` wazuh-remoted · `1515` wazuh-authd · `55000` API Wazuh · `8443` Dashboard Wazuh |
| Nagios | Nagios Core **4.5.14**, interface `/nagios` protégée par Basic Auth, CGIs `status`, `tac`, `config`, `extinfo`, `cmd`, `avail`, `trends`, `histogram` |
| Wazuh | Wazuh **4.14.12-1** (`wazuh-manager`, `wazuh-indexer`, `wazuh-dashboard` actifs), indexer à l'écoute en local sur `127.0.0.1:9200/9300` |
| Comptes Linux | `root`, `test` (uid 1000, groupes `adm`, `cdrom`, `sudo`, `dip`, `plugdev`, `lxd`), `nagios` |
| Outils | `nmap`, `gobuster`, `hydra 9.7`, `curl`, `ssh`, liste `Top12Thousand-probable-v2.txt` (12 645 entrées) |
| Secrets | Mots de passe, jetons JWT, cookies, hash `htpasswd`, clés privées et jeton Telegram remplacés par `<masqué>` ou `***` ; aucun secret réel n'est publié |
| Hors périmètre | Exploitation de CVE, déni de service, modification de la configuration de la cible, poste Windows `.22` |

## Architecture

![Architecture du test d'intrusion sur lab-linux-02 : poste Kali, services exposés, chaîne d'attaque en 5 étapes et impact](schemas/architecture.png)

Source vectorielle : [`schemas/architecture.svg`](schemas/architecture.svg).
Rapport détaillé : [`rapport/audit.md`](rapport/audit.md). Extraits de
configuration : [`configs/`](configs/), dont la
[matrice des constats et remédiations](configs/matrice-remédiation.md).
Scripts de reprise : [`scripts/`](scripts/) · journaux horodatés :
[`logs/`](logs/).

```
Poste Kali 192.168.99.134                     lab-linux-02 192.168.99.12
┌─────────────────────────┐                  ┌──────────────────────────────────────┐
│ nmap · gobuster · hydra │  22 SSH          │ OpenSSH 8.9p1  PasswordAuthentication yes
│ curl · ssh              │ ───────────────► │ compte test (mot de passe faible, sudo)
│                         │  80 HTTP         │ Apache 2.4.52 + /nagios (Basic Auth)
│                         │ ───────────────► │ Nagios Core 4.5.14 + CGIs            │
│                         │  8443 / 55000    │ Wazuh 4.14.12 : Dashboard + API      │
│                         │ ───────────────► │ /root/wazuh-passwords.txt (600)      │
└─────────────────────────┘                  │ /root/wazuh-install-files/ (clés)    │
                                             │ telegram.conf (jeton en clair, 600)  │
                                             └──────────────────────────────────────┘
Chaîne : 1. reconnaissance → 2. /nagios (Hydra http-get) → 3. réutilisation SSH
         → 4. sudo (ALL:ALL) ALL → 5. secrets root → API + Dashboard Wazuh
```

Les seuls ports ouverts sur la cible sont ceux du tableau : l'indexer Wazuh
reste lié à la boucle locale, et le Dashboard et l'API sont exposés sur le
réseau `192.168.99.0/24`. Aucun filtrage réseau ne limite les sources.

## Étapes clés

1. **Reconnaissance** ([`scripts/01-reconnaissance-services.sh`](scripts/01-reconnaissance-services.sh),
   [`logs/01-reconnaissance-services.txt`](logs/01-reconnaissance-services.txt),
   capture `01`) : `nmap -Pn -sT -sV -sC --version-light -p 22,80,1514,1515,8443,55000`
   identifie OpenSSH 8.9p1, Apache 2.4.52, les ports Wazuh `1514`/`1515`,
   l'API `55000` et le Dashboard `8443` (HTTP 302, API HTTP 401). Les bannières
   et les versions sont cohérentes avec une pile Nagios + Wazuh à jour.
2. **Énumération web** ([`scripts/02-enumeration-web-nagios.sh`](scripts/02-enumeration-web-nagios.sh),
   [`logs/02-enumeration-web-nagios.txt`](logs/02-enumeration-web-nagios.txt),
   capture `02`) : `gobuster` sur `common.txt` révèle `index.html` (page par
   défaut Apache) et `/nagios` en **401 Unauthorized** avec
   `WWW-Authenticate: Basic realm="Nagios Access"`. La page authentifiée expose
   `Nagios Core 4.5.14` ; les CGIs `status`, `tac`, `config`, `extinfo`, `cmd`,
   `avail`, `trends` et `histogram` répondent **HTTP 200**. La vue `status.cgi`
   montre `lab-linux-01` en `DOWN` et `lab-linux-02` supervisé.
3. **Cassage du Basic Auth** ([`scripts/03-bruteforce-basic-auth.sh`](scripts/03-bruteforce-basic-auth.sh),
   [`logs/03-bruteforce-basic-auth.txt`](logs/03-bruteforce-basic-auth.txt),
   capture `03`) : `hydra -l nagiosadmin -P Top12Thousand-probable-v2.txt -t 4 -f -I http-get://192.168.99.12/nagios/`
   trouve le compte `nagiosadmin` en **48 secondes** (12 645 essais, mot de
   passe d'un seul caractère, masqué dans le journal). Le fichier
   [`configs/htpasswd.users.extrait`](configs/htpasswd.users.extrait) note que
   seul ce compte existe et que le fichier `htpasswd.users` est lisible par
   tous (`644 root:root`).
4. **Réutilisation du mot de passe sur SSH** ([`scripts/04-acces-ssh-test.sh`](scripts/04-acces-ssh-test.sh),
   [`logs/04-acces-ssh-test.txt`](logs/04-acces-ssh-test.txt),
   capture `04`) : le même mot de passe est testé sur dix comptes SSH
   (`root`, `ubuntu`, `admin`, `wazuh`, `nagios`, `nagiosadmin`, `user`, `test`,
   `debian`, `kali`). Hydra trouve `login: test` en **6 secondes**. La session
   donne `uid=1000(test)` et les groupes `adm`, `cdrom`, `sudo`, `dip`,
   `plugdev`, `lxd` ; `getent group sudo` confirme `sudo:x:27:test` et
   `sudo -l` affiche `(ALL : ALL) ALL`. `PasswordAuthentication yes` est activé
   dans [`configs/sshd-50-cloud-init.conf`](configs/sshd-50-cloud-init.conf).
5. **Élévation `root` et lecture des secrets** ([`scripts/05-elevation-root-et-secrets.sh`](scripts/05-elevation-root-et-secrets.sh),
   [`logs/05-elevation-root-et-secrets.txt`](logs/05-elevation-root-et-secrets.txt),
   capture `05`) : avec le mot de passe de `test` fourni via `sudo -S`, `id`
   retourne `uid=0(root)`. `/root` contient `wazuh-passwords.txt` (1 335
   octets, `600 root:root`), `wazuh-install-files/` (clés privées de la CA, de
   l'indexer, du serveur et du Dashboard), `wazuh-install-files.tar` et les
   journaux d'installation. Le fichier `wazuh-passwords.txt` livre les comptes
   `admin`, `anomalyadmin`, `kibanaserver`, `kibanaro`, `logstash`, `readall`,
   `snapshotrestore`, `wazuh` et `wazuh-wui`. `wazuh.yml` contient le mot de
   passe du compte `wazuh-wui` en clair ; les extraits publiés sont dans
   [`configs/wazuh.yml.exemple`](configs/wazuh.yml.exemple) et
   [`configs/comptes-wazuh-exposes.md`](configs/comptes-wazuh-exposes.md).
6. **Vérification des accès Wazuh** ([`scripts/06-acces-wazuh-api-dashboard.sh`](scripts/06-acces-wazuh-api-dashboard.sh),
   [`logs/06-acces-wazuh-api-dashboard.txt`](logs/06-acces-wazuh-api-dashboard.txt),
   capture `06`) : l'API `POST /security/user/authenticate` avec le compte
   `wazuh` répond **HTTP 200** avec un jeton JWT de 398 caractères (non
   publié) ; `GET /manager/info` retourne `version: v4.14.12`, `type: server`,
   `path: /var/ossec`. Le Dashboard accepte le compte `admin` sur
   `POST /auth/login` (HTTP 200) avec les rôles `own_index`, `all_access`, le
   rôle backend `admin` et les tenants `global_tenant`, `admin_tenant` et
   `admin`. La pile Wazuh est donc entièrement contrôlable depuis le compte
   compromis.
7. **Configuration Nagios, Telegram et durcissement** ([`scripts/07-configuration-nagios-telegram.sh`](scripts/07-configuration-nagios-telegram.sh),
   [`logs/07-configuration-nagios-telegram.txt`](logs/07-configuration-nagios-telegram.txt),
   capture `07`) : `telegram.conf` (`600 nagios:nagios`) contient le jeton de
   bot Telegram et le `chat_id` en clair, appelés par `notify_telegram.sh` et
   les commandes `notify-host-by-telegram` / `notify-service-by-telegram`
   ([`configs/nagios-commands-m1.extrait`](configs/nagios-commands-m1.extrait),
   [`configs/nagios-telegram.conf.exemple`](configs/nagios-telegram.conf.exemple)).
   `cgi.cfg` réserve tous les droits, dont `cmd.cgi`, au seul compte
   `nagiosadmin` ([`configs/cgi.cfg.extrait`](configs/cgi.cfg.extrait)).
   `/etc/hosts` et `hosts-m1.cfg` décrivent le parc du laboratoire
   ([`configs/hosts-m1.cfg.extrait`](configs/hosts-m1.cfg.extrait)) ; le
   fichier Apache [`configs/apache-nagios.conf`](configs/apache-nagios.conf)
   protège `/nagios` par Basic Auth. La matrice complète des constats et des
   correctifs se trouve dans
   [`configs/matrice-remédiation.md`](configs/matrice-remédiation.md).

## Résultat prouvé

Les captures ci-dessous sont des **copies réelles de la console** (qterminal
800 × 600) prises le 2 janvier 2027 pendant le rejeu des scripts sur
`192.168.99.12` ; elles ne sont pas des recréations graphiques. Les sorties
brutes horodatées correspondantes sont conservées dans [`logs/`](logs/), avec
les secrets masqués (`<masqué>` ou `***`). Le schéma d'architecture a été
produit en SVG puis exporté en PNG (1 200 × 760 px).

| Capture | Ce qu'elle montre |
|---|---|
| ![Reconnaissance des services](screenshots/01-reconnaissance-services.png) | `nmap` sur les six ports : OpenSSH 8.9p1, Apache 2.4.52, `1514`/`1515`, `8443` (Dashboard HTTP 302) et `55000` (API HTTP 401) |
| ![Énumération web Nagios](screenshots/02-enumeration-web-nagios.png) | `gobuster` : `/nagios` en 401 Basic Auth ; en-tête `WWW-Authenticate: Basic realm="Nagios Access"` ; version `4.5.14` ; CGIs `status`, `tac`, `config`, `extinfo`, `cmd`, `avail` en HTTP 200 |
| ![Brute force Basic Auth](screenshots/03-bruteforce-basic-auth.png) | Hydra `http-get` sur `/nagios/` : 12 645 essais, `login: nagiosadmin`, mot de passe masqué, succès en 48 s |
| ![Accès SSH et sudo](screenshots/04-acces-ssh-test-sudo.png) | Hydra SSH : `login: test` avec le mot de passe réutilisé (masqué) ; `uid=1000(test)` ; groupe `sudo:x:27:test` ; `sudo -l` affiche `(ALL : ALL) ALL` |
| ![Élévation root et secrets](screenshots/05-elevation-root-secrets.png) | `uid=0(root)` sur `lab-linux-02` ; fichiers `wazuh-*` dans `/root` ; neuf comptes Wazuh exposés par `wazuh-passwords.txt` (mots de passe non affichés) |
| ![Accès Wazuh](screenshots/06-acces-wazuh-api-dashboard.png) | API : HTTP 200, JWT de 398 caractères (non publié), `/manager/info` en `v4.14.12` ; Dashboard : HTTP 200 pour `admin`, rôles `own_index`, `all_access`, backend `admin`, trois tenants |
| ![Configuration Nagios et Telegram](screenshots/07-configuration-nagios-telegram.png) | `telegram.conf` et `htpasswd.users` : propriétaires et modes ; jeton Telegram et `chat_id` masqués ; `use_authentication=1` ; `authorized_for_system_commands=nagiosadmin` ; `%sudo ALL=(ALL:ALL) ALL` ; `PasswordAuthentication yes` |

Journaux horodatés (exécution réelle, secrets masqués) :

- [`logs/01-reconnaissance-services.txt`](logs/01-reconnaissance-services.txt)
  — `nmap -sV -sC` et bannières HTTP/HTTPS des services exposés.
- [`logs/02-enumeration-web-nagios.txt`](logs/02-enumeration-web-nagios.txt)
  — `gobuster`, 401 non authentifié, 200 authentifié, version Nagios et CGIs.
- [`logs/03-bruteforce-basic-auth.txt`](logs/03-bruteforce-basic-auth.txt)
  — Hydra `http-get` sur `/nagios/` (mot de passe masqué).
- [`logs/04-acces-ssh-test.txt`](logs/04-acces-ssh-test.txt) — Hydra SSH sur
  dix comptes, session `test`, groupes, `sudo -l` et extrait d'historique.
- [`logs/05-elevation-root-et-secrets.txt`](logs/05-elevation-root-et-secrets.txt)
  — `sudo -S`, `uid=0`, inventaire de `/root`, comptes Wazuh, `wazuh.yml`
  masqué, permissions des fichiers sensibles.
- [`logs/06-acces-wazuh-api-dashboard.txt`](logs/06-acces-wazuh-api-dashboard.txt)
  — authentification API, `/manager/info`, login Dashboard et rôles.
- [`logs/07-configuration-nagios-telegram.txt`](logs/07-configuration-nagios-telegram.txt)
  — `telegram.conf` masqué, `htpasswd.users`, `cgi.cfg`, commandes Telegram,
  `/etc/hosts`, `sudoers` et `sshd -T`.

Synthèse des constats :

| Constat | Gravité | Preuve principale |
|---|---|---|
| Mot de passe `nagiosadmin` d'un caractère, Basic Auth en HTTP, cassé par dictionnaire en 48 s | Critique | `logs/03`, `screenshots/03` |
| Même mot de passe réutilisé pour le compte Linux `test`, SSH par mot de passe autorisé | Critique | `logs/04`, `screenshots/04` |
| `test` membre du groupe `sudo` avec `(ALL:ALL) ALL` : élévation `root` immédiate | Critique | `logs/05`, `screenshots/05` |
| Secrets Wazuh en clair dans `/root` (`wazuh-passwords.txt`, `wazuh.yml`, clés privées) | Critique | `logs/05`, `configs/comptes-wazuh-exposes.md` |
| API et Dashboard Wazuh administrables avec ces secrets (`admin`, `all_access`) | Critique | `logs/06`, `screenshots/06` |
| Jeton de bot Telegram et `chat_id` en clair dans `telegram.conf` | Élevée | `logs/07`, `screenshots/07` |
| Tous les droits CGI, dont `cmd.cgi`, concentrés sur `nagiosadmin` | Élevée | `logs/02`, `configs/cgi.cfg.extrait` |
| `htpasswd.users` lisible par tous (`644 root:root`) | Moyenne | `logs/05`, `logs/07` |
| Aucune vulnérabilité logicielle exploitée ; versions à jour | Information | `logs/01`, `logs/05` |

## Problèmes rencontrés

| Problème | Cause | Traitement |
|---|---|---|
| Le premier essai Hydra SSH a échoué (`ssh_users.txt` introuvable) | La liste des dix comptes était écrite dans un appel parallèle pas encore terminé | Liste recréée et fixée avant le lancement ; le journal `logs/04` reprend le second essai réussi |
| `/etc/ssh/sshd_config.d/50-cloud-init.conf` refusait la lecture avec le compte `test` | Fichier `600 root:root`, donc illisible sans privilège | Lecture via `sudo` après l'élévation, puis confirmation par `sshd -T` ; contenu publié dans `configs/sshd-50-cloud-init.conf` |
| La version Nagios n'apparaissait pas avec un simple `grep 4.5.14` sur `index` | La page d'accueil ne contient pas la version ; c'est `main.php` qui affiche `Version <b>4.5.14</b>`, et `status.cgi` l'en-tête `Nagios Core 4.5.14` | Requêtes ciblées sur `main.php` et `status.cgi`, sorties conservées dans `logs/02` |
| `GET /api/security/authinfo` sur le Dashboard répondait 404 | L'endpoint Osd `/api/security/authinfo` n'est pas exposé sur cette version ; seule la réponse de `POST /auth/login` porte les rôles | Le journal `logs/06` signale le 404 et s'appuie sur la réponse 200 du login (`roles`, `backendroles`, `tenants`) |
| Les deux premières captures 05 et 07 étaient vides | Le script d'affichage refusait `SSH_PASS` vide au lieu de réutiliser `TEST_PASS` | Scripts d'affichage corrigés pour accepter `SSH_PASS` ou `TEST_PASS`, captures refaites |
| Le bandeau Hydra dépasse la largeur de 80 colonnes | L'en-tête légal de Hydra et les lignes `[DATA]` sont longs | Capture en 800 × 600 conservée telle quelle ; la ligne du résultat reste lisible et le mot de passe est masqué |
| Le poste Windows `192.168.99.22` est hors ligne | VM Windows arrêtée pendant la séance, hors périmètre du test | Aucun scan ni essai sur `.22` ; seuls `.12` et son réseau proche sont documentés |

## Durée et publication

- **Exécution réelle** : 2 janvier 2027, de 13:34 à 13:47 UTC+1 (environ
  13 minutes) pour la reconnaissance, le cassage Basic Auth (48 s), le
  dictionnaire SSH (6 s), l'élévation root, la vérification Wazuh et les
  captures ; rédaction et mise en forme comprises, environ 45 minutes.
- **Publication** : fiche `21-18` publiée le 2 janvier 2027 dans
  `sysadmin-lab`, catégorie *Projets personnels & académiques*
  (`21-projets-personnels`), statut `done`.
- **Auteur de la fiche** : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- **Nettoyage** : aucun changement n'a été apporté à la configuration de
  `lab-linux-02` ; les identifiants réels et secrets ne figurent pas dans le
  dépôt. Les mots de passe réutilisés et les secrets Wazuh/Telegram doivent
  être considérés comme compromis et révoqués.
- **Remédiation prioritaire** : voir
  [`configs/matrice-remédiation.md`](configs/matrice-remédiation.md) — mots de
  passe forts et uniques, `test` retiré de `sudo`, SSH par clés uniquement,
  rotation de tous les secrets Wazuh et du jeton Telegram, suppression de
  `wazuh-passwords.txt` et des clés privées après déploiement, `/nagios` en
  HTTPS derrière VPN ou liste d'IP, `cgi.cfg` en lecture seule, MFA et
  restriction réseau sur Wazuh.
- **Suite possible** : rejouer le test après correction pour vérifier qu'aucun
  des cinq maillons de la chaîne ne subsiste, ajouter une détection (échecs
  Basic Auth, connexions SSH anormales, accès API depuis le segment
  utilisateur) et compléter par un test Windows `.22` lorsqu'il sera rallumé,
  dans un périmètre séparé.
