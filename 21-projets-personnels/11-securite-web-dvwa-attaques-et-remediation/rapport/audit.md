# Rapport d’audit — Sécurité web : attaques et remédiation avec DVWA et OWASP ZAP

Projet `21-11` · *Projets personnels & académiques* · créé le 22 décembre 2026, refondu le 24 décembre 2026

## Fiche 1 — Contexte et besoin

Le guide pratique « Sécurité des protocoles web » (11 pages, niveau M1
Systèmes et Réseaux, juillet 2026) propose d’installer **DVWA** (Damn
Vulnerable Web Application) sur une VM Ubuntu Server LAMP isolée, puis de
dérouler cinq attaques web : **SQL Injection** en Low, **SQL Injection**
avancée en Medium via **OWASP ZAP**, **CSRF** en Low, contournement du jeton
**CSRF** en Medium et **CSP Bypass** en Low/Medium.

Le besoin documentaire est de conserver les commandes, configurations,
charges utiles, résultats attendus et causes racines du guide dans une fiche
reproductible, tout en signalant son statut de **support pédagogique** : il ne
contient aucune capture d’exécution ni journal horodaté. Le PDF n’est pas
publié car il imprime un identifiant de connexion et un mot de passe MySQL de
laboratoire en clair ; les rendus de pages publiés les masquent.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Cadre | Guide pratique « Sécurité des protocoles web — Installation de DVWA et Tests Pratiques de 5 Attaques Web », 11 pages, M1 Systèmes et Réseaux, juillet 2026 |
| Document source | `Guide_DVWA_Installation_5_Attaques.pdf`, 204 745 octets, SHA-256 `71a6c2e6f7f12523252dcb199445fdbba0ec3300390eabe16852c748b979b1e5`, PDF 1.7 A4, auteur « Un-named », ONLYOFFICE 9.3.1.8, créé et modifié le 11 juillet 2026 08:29:27 WAT — **non copié dans le dépôt** |
| VM cible | Ubuntu Server 20.04/22.04, accès root/sudo, réseau Host-Only ou NAT ; adressage et dimensionnement non précisés |
| Pile LAMP | Apache2, MySQL, PHP, extensions `php-mysqli` et `php-gd`, `libapache2-mod-php`, `git` |
| Application | DVWA (`github.com/digininja/DVWA`), clonée dans `/var/www/html/DVWA`, configurée par `config/config.inc.php` |
| Base | MySQL, base `dvwa`, utilisateur dédié (`GRANT ALL PRIVILEGES ON dvwa.*`), tables `guestbook` et `users` |
| Outils | Navigateur web, OWASP ZAP (proxy `127.0.0.1:8080`, mode « Break »), Java `openjdk-11-jdk` |
| Attaques | SQLi Low ; SQLi Medium/ZAP ; CSRF Low ; CSRF Medium ; CSP Bypass Low/Medium |
| Niveaux | Low, Medium, High, Impossible ; le guide utilise surtout Low et Medium |
| Secrets | Identifiant de connexion et mot de passe MySQL du laboratoire non publiés : `<DB_USER>`, `<DB_PASSWORD>`, variables d’environnement ; rendus de pages avec `lab` / `<MDP>` |
| Livrables | 11 captures (rendus de pages 993 × 1404), 7 configurations, 8 scripts bash, 3 extraits de synthèse, schéma SVG + PNG 1440 × 1000, README et audit |
| Hors périmètre | Exécution réelle, captures d’écran du labo, journaux horodatés, adressage/versions exactes, durée de projet, modules autres que SQLi/CSRF/CSP |

## Fiche 3 — Prérequis

- VM Ubuntu Server 20.04 ou 22.04 avec accès root/sudo et connectivité vers
  le poste client (Host-Only ou NAT).
- Pile LAMP : `apache2`, `mysql-server`, `php`, `php-mysqli`, `php-gd`,
  `libapache2-mod-php`, plus `git` pour récupérer DVWA.
- Accès Internet temporaire pour `apt` et le clonage GitHub de DVWA.
- Poste client avec navigateur web ; OWASP ZAP installé (prérequis
  `openjdk-11-jdk`) pour l’attaque 2 et l’observation du jeton CSRF.
- Un environnement **strictement isolé** : DVWA est volontairement vulnérable,
  servi en HTTP, avec `allow_url_include = On` ; ne jamais l’exposer sur
  Internet ni tester ces attaques sur un système non autorisé.
- Secrets : aucun mot de passe réel n’est publié ; les scripts attendent
  `DVWA_DB_PASSWORD`, `DVWA_DB_USER`, `DVWA_COOKIE` ou `DVWA_BASE_URL` selon
  l’étape.

## Fiche 4 — Architecture et flux

```
Poste d'attaque (navigateur + OWASP ZAP 127.0.0.1:8080)
   │ HTTP
   ▼
VM Ubuntu Server 20.04/22.04 — Apache2 + PHP (mod_php)
   └── /var/www/html/DVWA
          ├── config/config.inc.php (base dvwa)
          ├── modules SQL Injection, CSRF, CSP Bypass
          └── « DVWA Security » : Low / Medium / High / Impossible
                 │ SQL
                 ▼
MySQL — base « dvwa » (tables guestbook, users…)
```

- **Flux HTTP** : le navigateur charge `http://<IP_DE_LA_VM>/DVWA/` ; Apache2
  exécute PHP et DVWA ; pour l’attaque 2, la requête passe par ZAP qui peut
  être mise en pause (« Break ») et modifiée avant envoi au serveur.
- **Flux SQL** : PHP interroge MySQL sur la base `dvwa` ; le niveau Low de
  SQL Injection concatène l’entrée dans la requête, ce qui permet l’UNION
  injection et la lecture de `information_schema`.
- **Flux CSRF** : un lien piégé exploite le cookie de session de la victime
  pour déclencher `vulnerabilities/csrf/?password_new=…&password_conf=…`.
- **Flux CSP** : le navigateur charge `app.js` depuis le serveur DVWA ; en
  Low aucune restriction n’empêche l’exécution ; en Medium le guide montre un
  nonce dans la balise `<script>`.
- **Défenses** : requêtes préparées, jeton CSRF unique et aléatoire,
  vérification de l’ancien mot de passe, CSP stricte à nonce aléatoire sans
  `'unsafe-inline'`, validation serveur systématique.
- **Schéma** : [`../schemas/architecture.svg`](../schemas/architecture.svg) et
  [`../schemas/architecture.png`](../schemas/architecture.png).

## Fiche 5 — Installation LAMP, MySQL et DVWA

- **Pile LAMP (p. 3, § 3.1)** : `apt update && sudo apt upgrade`, puis
  `apt -y install apache2 mysql-server php php-mysqli php-gd
  libapache2-mod-php`. Rôle : Apache2, MySQL, PHP, extension `mysqli` pour la
  base et `gd` pour les images CAPTCHA.
- **MySQL (p. 4, § 3.2)** : `sudo mysql_secure_installation` (mot de passe root,
  suppression des comptes anonymes et de la base de test), puis
  `mysql -u root -p` et création de la base `dvwa`, de l’utilisateur dédié et
  des droits `ALL PRIVILEGES ON dvwa.*`. Fichier :
  [`../configs/mysql-creation-dvwa.sql`](../configs/mysql-creation-dvwa.sql)
  (placeholders) ; script :
  [`../scripts/02-preparer-base-mysql.sh`](../scripts/02-preparer-base-mysql.sh).
- **DVWA (p. 4, § 3.3–3.4)** : `sudo git clone
  https://github.com/digininja/DVWA.git` dans `/var/www/html` ; le guide
  applique `sudo chown -R www-data:www-data /var/www/html/*` (le script 03
  restreint à `DVWA`), puis `cp config/config.inc.php.dist
  config/config.inc.php` et renseigne `db_user`, `db_password`,
  `db_database`. Extrait : [`../configs/config.inc.php`](../configs/config.inc.php)
  (placeholders) ; script :
  [`../scripts/03-installer-dvwa.sh`](../scripts/03-installer-dvwa.sh).
- **PHP (p. 4, § 3.5)** : passer `allow_url_include` de `Off` à `On` dans
  `/etc/php/7.4/apache2/php.ini` puis `sudo systemctl restart apache2`. Le
  chemin 7.4 correspond à Ubuntu 20.04 ; sur 22.04, PHP par défaut est 8.1.
  Fichier : [`../configs/php-allow-url-include.ini`](../configs/php-allow-url-include.ini) ;
  script : [`../scripts/04-configurer-php.sh`](../scripts/04-configurer-php.sh).
- **Premier accès (p. 5, § 3.6)** : `http://<IP_DE_LA_VM>/DVWA/`, connexion
  `admin` / `password` (identifiants par défaut publics), bouton « Create /
  Reset Database » pour générer les tables `guestbook` et `users` ; contrôle
  `mysql> USE dvwa; mysql> SHOW TABLES;`. Script :
  [`../scripts/05-verifier-acces-et-tables.sh`](../scripts/05-verifier-acces-et-tables.sh).
- **Niveaux (p. 5, § 4)** : Low (aucune protection), Medium (protections
  partielles contournables), High (robustes), Impossible (bonnes pratiques).
- **Captures** : 01 à 05 ; journaux : extrait 01 et extrait 03.

## Fiche 6 — Attaques 1 et 2 : injection SQL (Low, puis Medium avec OWASP ZAP)

- **Attaque 1 — SQL Injection Low (p. 6, § 5 ; capture 06)** :
  1. Se connecter à DVWA, régler la sécurité sur Low, ouvrir « SQL Injection ».
  2. Tester `User ID = 1` pour observer le comportement normal.
  3. Injecter `%' or '1'='1'` : la clause `WHERE` est neutralisée et toutes
     les lignes sont renvoyées.
  4. Injecter `%' or 0=0 union select null, version() #` pour obtenir la
     version du SGBD.
  5. Injecter `%' and 1=0 union select null, table_name from
     information_schema.tables #` pour lister les tables.
  - Résultat attendu : utilisateurs, version du serveur et cartographie des
    tables sans identifiant valide.
  - Cause racine : concaténation directe de l’entrée dans la requête SQL, sans
    requête préparée ni échappement.
- **Attaque 2 — SQL Injection Medium via OWASP ZAP (p. 7, § 6 ; capture 07)** :
  - En Medium, le champ devient une liste déroulante (`select`) qui bloque la
    saisie libre côté navigateur.
  - Installer `openjdk-11-jdk` et OWASP ZAP ; configurer le navigateur pour
    utiliser ZAP comme proxy local (`127.0.0.1:8080`).
  - Activer « Break » dans ZAP, soumettre le formulaire DVWA, remplacer dans la
    requête interceptée la valeur de `id` par `%' or '1'='1`, puis
    « Continue ».
  - Résultat attendu : même comportement qu’en Low ; la protection côté
    interface HTML n’a aucune valeur de sécurité.
  - Cause racine : le traitement serveur reste vulnérable ; seule l’interface
    a été restreinte.
- **Scripts et configs** : [`../scripts/06-rejouer-sqli-session.sh`](../scripts/06-rejouer-sqli-session.sh)
  (rejeu avec cookie de session, sans identifiants stockés) ; extrait 02.

## Fiche 7 — Attaques 3 et 4 : CSRF (Low, puis jeton en Medium)

- **Attaque 3 — CSRF Low (p. 8, § 7 ; capture 08)** :
  1. Régler DVWA sur Low et ouvrir le module CSRF.
  2. Changer le mot de passe pour observer l’URL sans jeton :
     `http://<IP_VM>/DVWA/vulnerabilities/csrf/?password_new=123&password_conf=123&Change=Change#`.
  3. Construire une page HTML piégée avec un lien vers cette URL (le guide
     utilise `password_new=12345&password_conf=12345`), déguisé en
     « Télécharger le fichier ».
  4. Faire cliquer la victime déjà connectée à DVWA.
  5. Résultat attendu : mot de passe modifié à son insu ; l’attaquant se
     connecte avec le compte et le nouveau mot de passe.
  - Cause racine : aucun jeton, aucune vérification du referer, aucune
    confirmation de l’ancien mot de passe.
  - Fichiers : [`../configs/page-piegee-csrf.html`](../configs/page-piegee-csrf.html),
    [`../configs/url-csrf-low.example`](../configs/url-csrf-low.example) ;
    script : [`../scripts/07-generer-page-piegee-csrf.sh`](../scripts/07-generer-page-piegee-csrf.sh).
- **Attaque 4 — CSRF Medium (p. 9, § 8 ; capture 09)** :
  - Le guide indique qu’en Medium DVWA ajoute un jeton unique dans chaque
    requête légitime et rejette les requêtes sans jeton.
  - Rejouer l’URL piégée : requête refusée.
  - Observer la requête légitime via ZAP pour identifier le nom et la valeur
    du paramètre jeton.
  - Récupérer dynamiquement le jeton (requête préalable ou script dans le
    contexte de la victime), l’inclure dans la requête de changement de mot
    de passe et vérifier que l’opération n’aboutit qu’avec un jeton valide.
  - Résultat attendu : le lien statique est bloqué, mais un attaquant capable
    d’observer ou d’extraire le jeton peut contourner la protection.
  - Cause racine : jeton vérifié mais obtention non protégée.
  - **Réserve** : selon les versions de DVWA, le niveau Medium repose plutôt
    sur une vérification du `Referer` et le jeton apparaît en High/Impossible ;
    le scénario doit être confronté au code de la version clonée.

## Fiche 8 — Attaque 5 : contournement de la CSP (Low et Medium)

- **Principe (p. 10, § 9 ; capture 10)** : la Content Security Policy est un
  en-tête HTTP qui restreint les sources autorisées à charger du contenu actif
  (scripts, images, styles). Une politique mal configurée peut être contournée
  par une source autorisée par erreur ou l’absence de restriction.
- **Niveau Low** : déposer un script de démonstration dans
  `/var/www/html/DVWA/app.js` (alerte utilisant `document.domain`), régler DVWA
  sur Low, ouvrir le module CSP Bypass, saisir `http://<IP_VM>/DVWA/app.js` et
  vérifier dans l’onglet Réseau du navigateur que le script est chargé et
  exécuté.
- **Niveau Medium** : la politique tente d’utiliser un **nonce** (jeton à usage
  unique). Le guide montre la récupération du nonce dans le source de la page,
  par exemple `<script nonce="TmV2ZXIgZ29pbmcgdG8gZ2l2ZSB5b3UgdXA="
  src="/DVWA/app.js"></script>`, puis sa réutilisation pour tester si la
  protection est contournée lorsque le nonce est prévisible ou exposé.
- **Résultat attendu** : en Low le script externe s’exécute librement ; en
  Medium l’exécution n’est possible qu’avec un nonce valide, ce qui illustre
  l’exigence d’un nonce aléatoire, à usage unique et non exposé.
- **Cause racine** : Low ne restreint pas les sources de script ; Medium
  introduit un nonce qui doit rester imprévisible et généré côté serveur à
  chaque chargement.
- **Tableau récapitulatif et bonnes pratiques (p. 11, § 6 ; capture 11)** :
  requêtes préparées PDO/mysqli ; jeton CSRF unique, aléatoire et à usage
  unique par formulaire sensible ; vérification de l’ancien mot de passe ;
  CSP stricte avec nonces aléatoires par requête et sans `'unsafe-inline'` ;
  ne jamais faire confiance à une validation seulement côté client.
- **Fichiers** : [`../configs/app.js`](../configs/app.js),
  [`../configs/csp-bypass-exemple.html`](../configs/csp-bypass-exemple.html) ;
  script : [`../scripts/08-generer-script-csp.sh`](../scripts/08-generer-script-csp.sh).

## Fiche 9 — Sécurité, limites et écarts

- **Niveau de preuve** : support pédagogique sans capture ni journal
  d’exécution ; aucune image n’est embarquée dans le PDF (0 image sur 11
  pages). Les 11 PNG publiés sont des **rendus fidèles de pages**, pas des
  preuves d’exécution. Les résultats du guide sont des résultats attendus.
- **Secrets** : le PDF contient un identifiant de connexion et un mot de passe
  MySQL en clair ; ils ne sont pas publiés (PDF exclu, rendus masqués par
  `lab` et `<MDP>`, fichiers texte à placeholders/variables). Les identifiants
  par défaut `admin` / `password` de DVWA sont publics et mentionnés comme
  tels.
- **Écarts** :
  - chemin PHP 7.4 alors que les prérequis citent aussi Ubuntu 22.04 (PHP 8.1) ;
  - jeton CSRF décrit en Medium contre `Referer`/jeton High selon les versions
    de DVWA ;
  - nonce CSP exemple constant, à confronter au code de la version installée ;
  - `chown -R www-data:www-data /var/www/html/*` trop large (restreint à DVWA
    dans le script 03) ;
  - numérotation des étapes continue (11, 17, 23, 28, 33, 37) ;
  - `<IP_DE_LA_VM>` / `<IP_VM>` sans adressage réel ni dimensionnement ;
  - installation de ZAP non détaillée par des commandes ;
  - portée limitée à 5 scénarios Low/Medium, sans High/Impossible ni autres
    modules ;
  - aucune durée de projet.
- **Risques du montage** : DVWA volontairement vulnérable, HTTP en clair,
  `allow_url_include = On` et identifiants par défaut ; à n’utiliser que dans
  une VM de laboratoire isolée, sans exposition Internet.
- **Données personnelles** : aucun nom de tiers, e-mail ou secret réel dans
  les fichiers publiés ; le PDF source reste hors dépôt.

## Fiche 10 — Traçabilité

- **Source documentaire** : `/home/jenos/Documents/Guide_DVWA_Installation_5_Attaques.pdf`
  — 204 745 octets, SHA-256
  `71a6c2e6f7f12523252dcb199445fdbba0ec3300390eabe16852c748b979b1e5`,
  11 pages, PDF 1.7, A4 (595,3 × 841,9 pt), auteur « Un-named », producteur
  ONLYOFFICE/9.3.1.8, créé et modifié le 11 juillet 2026 08:29:27 WAT. Le PDF
  n’est **pas copié** dans le dépôt.
- **Captures** : 11 rendus de pages à 120 dpi (993 × 1404 px) dans
  `screenshots/`, nommés `01-couverture.png` à
  `11-tableau-recapitulatif-bonnes-pratiques.png` ; identifiant et mot de
  passe de laboratoire masqués sur les pages 3, 4 et 10 ; toutes ≥ 800 × 400.
- **Configurations (7)** : [`../configs/config.inc.php`](../configs/config.inc.php),
  [`../configs/php-allow-url-include.ini`](../configs/php-allow-url-include.ini),
  [`../configs/mysql-creation-dvwa.sql`](../configs/mysql-creation-dvwa.sql),
  [`../configs/url-csrf-low.example`](../configs/url-csrf-low.example),
  [`../configs/page-piegee-csrf.html`](../configs/page-piegee-csrf.html),
  [`../configs/app.js`](../configs/app.js),
  [`../configs/csp-bypass-exemple.html`](../configs/csp-bypass-exemple.html).
- **Scripts (8, `bash -n` OK)** : [`../scripts/01-installer-lamp.sh`](../scripts/01-installer-lamp.sh),
  [`../scripts/02-preparer-base-mysql.sh`](../scripts/02-preparer-base-mysql.sh),
  [`../scripts/03-installer-dvwa.sh`](../scripts/03-installer-dvwa.sh),
  [`../scripts/04-configurer-php.sh`](../scripts/04-configurer-php.sh),
  [`../scripts/05-verifier-acces-et-tables.sh`](../scripts/05-verifier-acces-et-tables.sh),
  [`../scripts/06-rejouer-sqli-session.sh`](../scripts/06-rejouer-sqli-session.sh),
  [`../scripts/07-generer-page-piegee-csrf.sh`](../scripts/07-generer-page-piegee-csrf.sh),
  [`../scripts/08-generer-script-csp.sh`](../scripts/08-generer-script-csp.sh).
- **Journaux (3)** : [`../logs/01-extrait-installation-lamp-dvwa.log`](../logs/01-extrait-installation-lamp-dvwa.log),
  [`../logs/02-extrait-attaques-sqli-csrf-csp.log`](../logs/02-extrait-attaques-sqli-csrf-csp.log),
  [`../logs/03-extrait-limites-ecarts.log`](../logs/03-extrait-limites-ecarts.log) —
  extraits de synthèse clairement libellés, remplaçant l’ancien
  `logs/00-source.txt`.
- **Schéma** : [`../schemas/architecture.svg`](../schemas/architecture.svg)
  (écrit pour la fiche) rendu en PNG 1440 × 1000 avec Chromium headless ;
  vérifié visuellement.
- **Publication** : fiche `21-11` dans `sysadmin-lab`, catégorie *Projets
  personnels & académiques* (`21-projets-personnels`), créée le 22 décembre
  2026 et refondue le 24 décembre 2026. Catalogue et README racine inchangés
  (entrée et lien déjà présents).
