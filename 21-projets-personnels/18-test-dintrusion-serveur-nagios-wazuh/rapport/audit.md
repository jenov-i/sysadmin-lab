# Rapport d'audit — test d'intrusion sur `lab-linux-02` (Nagios / Wazuh)

Projet `21-18` · *Projets personnels & académiques* · 2 janvier 2027

## Fiche 1 — Contexte et mandat

Le présent audit évalue la sécurité de `lab-linux-02` (`192.168.99.12`), serveur
Ubuntu 22.04.5 LTS du parc VMware `192.168.99.0/24` qui concentre deux
services sensibles : la supervision **Nagios Core 4.5.14** (interface web
`/nagios`, notifications Telegram) et la pile SIEM **Wazuh 4.14.12** (manager,
indexer, dashboard, API sur `55000`). Le test est autorisé et se déroule dans
un laboratoire fermé, sans aucune cible externe.

L'hypothèse de travail est celle d'un attaquant disposant seulement de
l'adresse IP de la cible, sans compte ni accès physique. L'objectif est de
déterminer s'il peut obtenir un accès administrateur, lire les secrets hébergés
et contrôler la supervision ou la pile Wazuh, puis de documenter les correctifs
nécessaires.

**Point d'entrée** : `lab-linux-02` uniquement. Le poste `lab-win-02`
(`192.168.99.22`) est hors périmètre et hors ligne ; aucun test, scan ou essai
ne le concerne. Aucun déni de service, aucune modification de configuration et
aucune donnée réelle ne sont employés.

## Fiche 2 — Périmètre et cible

| Élément | Valeur |
|---|---|
| Cible | `lab-linux-02`, `192.168.99.12/24` |
| Système | Ubuntu 22.04.5 LTS, noyau `5.15.0-198-generic` |
| Poste d'attaque | Kali GNU/Linux, `192.168.99.134/24` |
| Réseau | VMware NAT `192.168.99.0/24`, passerelle `192.168.99.2` |
| Services écoutant | `22/tcp` OpenSSH 8.9p1 Ubuntu 3ubuntu0.18, `80/tcp` Apache 2.4.52, `1514/tcp` wazuh-remoted, `1515/tcp` wazuh-authd, `8443/tcp` Dashboard Wazuh, `55000/tcp` API Wazuh |
| Services locaux | Wazuh Indexer `127.0.0.1:9200/9300` (non exposé) |
| Supervision | Nagios Core 4.5.14 ; CGIs `status`, `tac`, `config`, `extinfo`, `cmd`, `avail`, `trends`, `histogram` ; Apache protège `/nagios` par Basic Auth |
| Comptes Linux | `root` ; `test` (uid 1000, groupes `adm`, `cdrom`, `sudo`, `dip`, `plugdev`, `lxd`) ; `nagios` (uid 1001) |
| Outils | `nmap`, `gobuster` (liste `dirb/common.txt`), `hydra 9.7`, `curl`, `ssh`, liste `Top12Thousand-probable-v2.txt` (12 645 entrées) |
| Secrets | Aucun mot de passe, jeton, cookie, hash ou clé privée réel n'est publié : valeurs remplacées par `<masqué>` ou `***` |
| Fenêtre | 2 janvier 2027, 13:34 – 13:47 UTC+1 |

## Fiche 3 — Méthodologie

La démarche suit les phases classiques d'un test d'intrusion externe :

1. **Reconnaissance** ([`scripts/01-reconnaissance-services.sh`](../scripts/01-reconnaissance-services.sh),
   [`logs/01-reconnaissance-services.txt`](../logs/01-reconnaissance-services.txt)) :
   `nmap -Pn -sT -sV -sC --version-light -p 22,80,1514,1515,8443,55000`
   complété par les bannières HTTP/HTTPS de chaque service web.
2. **Énumération web** ([`scripts/02-enumeration-web-nagios.sh`](../scripts/02-enumeration-web-nagios.sh),
   [`logs/02-enumeration-web-nagios.txt`](../logs/02-enumeration-web-nagios.txt)) :
   découverte de répertoires avec `gobuster`, analyse de `/nagios`, lecture de
   la version, test des CGIs avec le compte web obtenu.
3. **Attaque par dictionnaire** ([`scripts/03-bruteforce-basic-auth.sh`](../scripts/03-bruteforce-basic-auth.sh),
   [`logs/03-bruteforce-basic-auth.txt`](../logs/03-bruteforce-basic-auth.txt)) :
   Hydra `http-get` sur `/nagios/`, avec un compte unique et une liste de
   12 645 mots de passe probables.
4. **Réutilisation de credentials** ([`scripts/04-acces-ssh-test.sh`](../scripts/04-acces-ssh-test.sh),
   [`logs/04-acces-ssh-test.txt`](../logs/04-acces-ssh-test.txt)) :
   mot de passe découvert rejoué sur dix comptes SSH ; énumération locale
   (`id`, `groups`, `/etc/os-release`, `uname`, `sudo -l`).
5. **Élévation de privilèges** ([`scripts/05-elevation-root-et-secrets.sh`](../scripts/05-elevation-root-et-secrets.sh),
   [`logs/05-elevation-root-et-secrets.txt`](../logs/05-elevation-root-et-secrets.txt)) :
   `sudo -S` avec le mot de passe de `test`, inventaire de `/root`, lecture des
   fichiers de secrets et des permissions.
6. **Validation des accès** ([`scripts/06-acces-wazuh-api-dashboard.sh`](../scripts/06-acces-wazuh-api-dashboard.sh),
   [`logs/06-acces-wazuh-api-dashboard.txt`](../logs/06-acces-wazuh-api-dashboard.txt)) :
   authentification API Wazuh, lecture de `/manager/info`, connexion au
   Dashboard et relevé des rôles.
7. **Analyse de configuration** ([`scripts/07-configuration-nagios-telegram.sh`](../scripts/07-configuration-nagios-telegram.sh),
   [`logs/07-configuration-nagios-telegram.txt`](../logs/07-configuration-nagios-telegram.txt)) :
   `cgi.cfg`, `telegram.conf`, `htpasswd.users`, `sudoers`, `sshd`, `hosts`,
   `nagios.conf`, commandes de notification.

Les journaux sont des sorties réelles horodatées ; les captures de console
(`screenshots/01` à `07`) sont des copies de la console qterminal 800 × 600
lors du rejeu des scripts, pas des recréations graphiques.

## Fiche 4 — Architecture et surface d'attaque

Le schéma [`schemas/architecture.svg`](../schemas/architecture.svg) (rendu PNG
[`schemas/architecture.png`](../schemas/architecture.png)) résume le chemin
d'attaque :

- **Port 80 — Apache 2.4.52** : page par défaut sur `/`, interface `/nagios`
  protégée par Basic Auth, CGIs Nagios sous `/nagios/cgi-bin/`, aucune
  contrainte d'origine ni de chiffrement.
- **Port 22 — OpenSSH 8.9p1** : authentification par mot de passe autorisée par
  `/etc/ssh/sshd_config.d/50-cloud-init.conf` (`PasswordAuthentication yes`),
  connexion `root` limitée aux clés (`permitrootlogin without-password`).
- **Ports 8443 et 55000 — Wazuh** : Dashboard et API accessibles depuis le
  réseau `192.168.99.0/24`, sans filtrage de source ; l'indexer reste en
  boucle locale.
- **Hôtes supervisés** : `status.cgi` affiche `lab-linux-01` (`192.168.99.11`,
  `DOWN`) et `lab-linux-02` (`UP`) ; `hosts-m1.cfg` documente l'ancien
  adressage (`nagios-srv .10` → `lab-linux-02 .12`, `srv-linux .20` →
  `lab-linux-01 .11`, `pc-w10 .30` → `lab-win-02 .22`, désactivé).

La surface est donc étroite mais critique : deux points d'entrée grand public
(HTTP Basic Auth et SSH par mot de passe) et des secrets d'infrastructure
stockés sur le même hôte que le service exposé.

## Fiche 5 — Déroulé de la compromission

### 5.1 Reconnaissance

`nmap` identifie six ports ouverts : `22`, `80`, `1514`, `1515`, `8443` et
`55000`. Les bannières confirment Apache 2.4.52 (Ubuntu), OpenSSH 8.9p1 et
deux services Wazuh (remoted et authd). Le Dashboard Wazuh répond `302` sur
`/` et l'API `401` sans authentification. Aucune version vulnérable connue
n'est détectée ; l'audit se poursuit sur les contrôles d'accès et la gestion
des identifiants.

### 5.2 Interface Nagios

`gobuster` découvre `/nagios` (401) et `index.html` (page par défaut). Sans
identifiants, Apache répond :

```
HTTP/1.1 401 Unauthorized
WWW-Authenticate: Basic realm="Nagios Access"
```

La version `4.5.14` est confirmée par `main.php` et par l'en-tête de
`status.cgi`. Hors authentification, aucun CGI n'est accessible ; avec le
compte `nagiosadmin`, les huit CGIs testés répondent HTTP 200, y compris
`cmd.cgi`, qui permet d'envoyer des commandes externes à Nagios.

### 5.3 Cassage du Basic Auth

Hydra teste le compte unique `nagiosadmin` contre la liste
`Top12Thousand-probable-v2.txt`. Le mot de passe est trouvé en **48 secondes**
(12 645 essais, 4 tâches). Sa valeur, d'un seul caractère, est masquée dans
tous les fichiers publiés. La faiblesse est double : politique de mot de passe
inexistante et absence de limitation des tentatives (aucun verrouillage, aucun
`fail2ban` visible côté Apache).

### 5.4 Réutilisation sur SSH

Le même mot de passe est rejoué sur dix comptes SSH. En **6 secondes**, Hydra
retourne `login: test`. La session ouverte confirme :

- `uid=1000(test)` ; groupes `test`, `adm`, `cdrom`, `sudo`, `dip`, `plugdev`,
  `lxd` ;
- `sudo:x:27:test` ; `sudo -l` affiche `(ALL : ALL) ALL` ;
- `PasswordAuthentication yes` (`sshd -T`) ;
- `/etc/hosts` liste les machines du parc (`lab-linux-01` à `.14`,
  `lab-win-01`/`.22`) — information utile pour une phase de mouvement latéral,
  non exploitée ici.

### 5.5 De `test` à `root`

Le mot de passe de `test` suffit à `sudo -S` : `id` retourne
`uid=0(root) gid=0(root)`. Le compte n'a pas de faille SUID ni de cron
détourné : c'est la règle `%sudo ALL=(ALL:ALL) ALL` couplée à un mot de passe
faible et réutilisé qui donne le contexte root.

### 5.6 Secrets exposés en root

`/root` contient :

- `wazuh-passwords.txt` (`-rw------- root:root`, 1 335 octets) : mots de passe
  en clair des comptes `admin`, `anomalyadmin`, `kibanaserver`, `kibanaro`,
  `logstash`, `readall`, `snapshotrestore` (indexer/dashboard) et `wazuh`,
  `wazuh-wui` (API) ;
- `wazuh-install-files/` : clés privées `root-ca.key`, `admin-key.pem`,
  `wazuh-server-key.pem`, `wazuh-dashboard-key.pem`,
  `wazuh-indexer-key.pem` et fichiers d'installation ;
- `wazuh-install-files.tar` et `wazuh-install-raw.log` (installation
  4.14.12 du 2 janvier 2027 à 10:50:51) ;
- `/usr/share/wazuh-dashboard/data/wazuh/config/wazuh.yml`
  (`-rw------- wazuh-dashboard:wazuh-dashboard`) avec le mot de passe du
  compte `wazuh-wui` en clair.

Sur Nagios, `telegram.conf` (`-rw------- nagios:nagios`) contient le jeton de
bot Telegram et le `chat_id` en clair ; `htpasswd.users` est en `644
root:root`, lisible par tout utilisateur local.

### 5.7 Contrôle de Wazuh

Avec les secrets lus dans `/root` :

- `POST https://192.168.99.12:55000/security/user/authenticate` avec le compte
  `wazuh` retourne **HTTP 200** et un JWT de 398 caractères (non publié) ;
- `GET /manager/info` confirme `version: v4.14.12`, `type: server`,
  `path: /var/ossec`, `max_agents: unlimited` ;
- `POST https://192.168.99.12:8443/auth/login` avec `admin` retourne **HTTP
  200** avec les rôles `own_index` et `all_access`, le rôle backend `admin` et
  les tenants `global_tenant`, `admin_tenant`, `admin` ; le cookie de session
  `security_authentication` est émis (valeur non publiée) ;
- l'endpoint Osd `/api/security/authinfo` renvoie 404 sur cette version ; les
  rôles utiles sont déjà dans la réponse de login.

L'attaquant contrôle donc l'ensemble de la pile SIEM : lecture des alertes,
modification des règles, gestion des agents, accès aux index et aux
configurations.

## Fiche 6 — Synthèse des vulnérabilités

| ID | Constat | Gravité | Preuve | Remédiation |
|---|---|---|---|---|
| F1 | `nagiosadmin` : mot de passe d'un caractère, Basic Auth en HTTP, aucune limitation des essais | Critique | [`logs/03`](../logs/03-bruteforce-basic-auth.txt), [`logs/02`](../logs/02-enumeration-web-nagios.txt) | Mot de passe aléatoire ≥ 16 caractères, HTTPS obligatoire, VPN ou liste d'IP, `fail2ban`, SSO/MFA |
| F2 | Mot de passe réutilisé pour `test` ; SSH par mot de passe activé | Critique | [`logs/04`](../logs/04-acces-ssh-test.txt), [`configs/sshd-50-cloud-init.conf`](../configs/sshd-50-cloud-init.conf) | `PasswordAuthentication no`, clés SSH, mots de passe uniques, compte `test` renommé ou supprimé |
| F3 | `test` dans le groupe `sudo` avec `(ALL:ALL) ALL` | Critique | [`logs/04`](../logs/04-acces-ssh-test.txt), [`logs/05`](../logs/05-elevation-root-et-secrets.txt), [`configs/sudoers-groupe-sudo.extrait`](../configs/sudoers-groupe-sudo.extrait) | Retirer `test` de `sudo` ou liste blanche de commandes ; compte d'administration séparé |
| F4 | Secrets Wazuh en clair dans `/root` et `wazuh.yml` | Critique | [`logs/05`](../logs/05-elevation-root-et-secrets.txt), [`configs/comptes-wazuh-exposes.md`](../configs/comptes-wazuh-exposes.md) | Rotation complète, suppression après déploiement, coffre de secrets, permissions minimales |
| F5 | API et Dashboard Wazuh administrables avec les secrets lus | Critique | [`logs/06`](../logs/06-acces-wazuh-api-dashboard.txt) | Segmentation réseau, MFA, restriction des sources, moindre privilège, journalisation |
| F6 | Tous les droits CGI (dont `cmd.cgi`) pour `nagiosadmin` | Élevée | [`logs/02`](../logs/02-enumeration-web-nagios.txt), [`configs/cgi.cfg.extrait`](../configs/cgi.cfg.extrait) | Comptes nominatifs en lecture, retirer `authorized_for_system_commands`, restreindre `cmd.cgi` |
| F7 | `htpasswd.users` lisible par tous (`644`) | Moyenne | [`logs/07`](../logs/07-configuration-nagios-telegram.txt), [`configs/htpasswd.users.extrait`](../configs/htpasswd.users.extrait) | `640 root:nagios`, hachage fort, rotation |
| F8 | Jeton Telegram et `chat_id` en clair dans `telegram.conf` | Élevée | [`logs/07`](../logs/07-configuration-nagios-telegram.txt), [`configs/nagios-telegram.conf.exemple`](../configs/nagios-telegram.conf.exemple) | Révocation BotFather, nouveau jeton dans un coffre, droits restreints |
| F9 | Inventaire du parc exposé dans `/etc/hosts` et `hosts-m1.cfg` | Faible | [`logs/07`](../logs/07-configuration-nagios-telegram.txt), [`configs/hosts-m1.cfg.extrait`](../configs/hosts-m1.cfg.extrait) | Inventaire dans une CMDB protégée, `/etc/hosts` minimal |
| F10 | Versions à jour, aucune CVE exploitée | Information | [`logs/01`](../logs/01-reconnaissance-services.txt), [`logs/06`](../logs/06-acces-wazuh-api-dashboard.txt) | Veille CVE, mises à jour planifiées, sauvegardes testées |

La matrice détaillée, avec les contrôles de remédiation, est disponible dans
[`configs/matrice-remédiation.md`](../configs/matrice-remédiation.md).

## Fiche 7 — Impact

La compromission donne successivement :

1. **Accès à la supervision** : lecture de l'état de tout le parc supervisé,
   configuration Nagios, et capacité d'envoi de commandes via `cmd.cgi`
   (désactivation de contrôles ou de notifications, réinitialisation d'états).
2. **Accès au serveur** : compte Linux `test` puis `root`, avec lecture des
   clés privées et des journaux d'installation.
3. **Accès au SIEM** : API Wazuh et Dashboard administrateur (`all_access`),
   donc contrôle des règles de détection, des agents et des données de logs.
4. **Accès à la messagerie d'alerte** : jeton du bot Telegram, permettant
   d'envoyer des messages au chat d'administration ou de l'utiliser pour une
   future campagne de phishing interne.
5. **Connaissance du parc** : `/etc/hosts` et `hosts-m1.cfg` révèlent les
   autres machines (`lab-linux-01` à `.14`, `lab-win-01/02`), facilitant une
   phase ultérieure non réalisée dans ce périmètre.

L'impact maximal est la perte de confidentialité, d'intégrité et de
disponibilité de la supervision et du SIEM, alors même que ces outils sont
censés détecter les incidents.

## Fiche 8 — Limites de l'audit

- Aucun test d'exploitation de CVE n'a été mené : les versions sont à jour et
  l'hypothèse de faiblesses de configuration a été privilégiée.
- Le poste `lab-win-02` (`192.168.99.22`) était hors ligne et hors périmètre ;
  aucune conclusion ne peut être tirée sur son durcissement.
- Aucun test de déni de service, d'ingénierie sociale ni de mouvement latéral
  vers les autres machines n'a été exécuté.
- Les mots de passe et secrets n'ont pas été modifiés sur la cible ; les
  secrets publiés sont donc à considérer comme compromis et doivent être
  révoqués.
- Les captures sont des copies de la console qterminal issues du rejeu des
  scripts sur la cible ; le contexte graphique de la VM n'a pas été capturé.

## Fiche 9 — Recommandations

### Immédiat (0 – 48 h)

1. Changer le mot de passe `nagiosadmin` (≥ 16 caractères aléatoires, unique)
   et celui de `test` ; révoquer le jeton Telegram via BotFather.
2. Retirer `test` du groupe `sudo` (`deluser test sudo`) ou supprimer le compte
   s'il n'est pas nécessaire.
3. Passer `PasswordAuthentication no` dans
   `/etc/ssh/sshd_config.d/50-cloud-init.conf`, redémarrer `ssh` et vérifier
   `sshd -T`.
4. Faire tourner tous les comptes Wazuh (`wazuh-passwords.txt`), régénérer les
   certificats et supprimer `/root/wazuh-passwords.txt`,
   `/root/wazuh-install-files/`, `wazuh-install-files.tar` et
   `wazuh-install-raw.log`.
5. Restreindre l'accès à `/nagios`, `8443` et `55000` au réseau
   d'administration (pare-feu / VPN) et activer HTTPS avec redirection.

### Court terme (1 – 2 semaines)

6. Durcir `cgi.cfg` : comptes nominatifs, lecture seule, retrait de
   `authorized_for_system_commands` si `cmd.cgi` est inutile, journalisation
   des accès.
7. `chmod 640 /usr/local/nagios/etc/htpasswd.users`, propriétaire
   `root:nagios`, hachage fort ; vérifier qu'aucun secret n'est lisible par
   un compte non privilégié.
8. Déplacer les secrets (Wazuh, Telegram) dans un coffre (Ansible Vault, sops
   ou solution d'entreprise) et les injecter au déploiement.
9. Ajouter `fail2ban` ou une limitation sur `/nagios` et SSH ; surveiller les
   échecs d'authentification et les accès API depuis le segment utilisateur.
10. Mettre à jour `wazuh.yml` pour ne plus contenir de mot de passe en clair
    (variables protégées ou fichier chiffré) et appliquer le moindre privilège
    aux rôles Wazuh.

### Moyen terme (1 mois)

11. MFA sur le Dashboard Wazuh, comptes nominatifs et revue périodique des
    accès ; segmentation du réseau d'administration.
12. Réduire `/etc/hosts` au strict nécessaire et déplacer l'inventaire dans une
    CMDB protégée.
13. Mettre en place une veille CVE, des sauvegardes testées et un exercice de
    restauration pour la pile Wazuh et Nagios.
14. Rejouer ce test après correction : `hydra` doit échouer sur `/nagios/` et
    sur SSH, `test` ne doit plus obtenir `root`, et les anciens secrets doivent
    être refusés par l'API et le Dashboard.

## Fiche 10 — Conclusion

Le test d'intrusion atteint son objectif : à partir de la seule adresse
`192.168.99.12`, l'attaquant obtient un shell `root`, lit les secrets de la
pile Wazuh et contrôle l'API et le Dashboard Wazuh, ainsi que la supervision
Nagios et son bot Telegram. Le chemin complet a été exécuté en moins de treize
minutes, dont 48 secondes pour le Basic Auth et 6 secondes pour SSH.

Aucune faille logicielle n'est en cause : les composants sont à jour. La
compromission résulte d'une chaîne de faiblesses organisationnelles et de
configuration — mot de passe d'un caractère, réutilisation, `sudo` total,
authentification SSH par mot de passe, secrets en clair sur le serveur exposé,
absence de filtrage réseau. Les correctifs des fiches 9 et de
[`configs/matrice-remédiation.md`](../configs/matrice-remédiation.md) traitent
la cause racine : identifiants forts et uniques, moindre privilège, réduction
de la surface d'exposition et gestion des secrets hors du serveur.

Une fois ces mesures appliquées et le test rejoué sans succès, `lab-linux-02`
pourra servir de plateforme de supervision et de SIEM dans des conditions
conformes à son rôle de détection.
