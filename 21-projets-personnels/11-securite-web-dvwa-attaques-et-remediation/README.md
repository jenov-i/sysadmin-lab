# Sécurité web : attaques et remédiation avec DVWA et OWASP ZAP

## Objectif

Installer **DVWA** (Damn Vulnerable Web Application) sur une VM Ubuntu Server
LAMP isolée, puis dérouler les **cinq scénarios d'attaque** d'un guide
pratique de sécurité web : **SQL Injection** (niveau Low, puis Medium avec
interception **OWASP ZAP**), **CSRF** (Low, puis contournement du jeton en
Medium) et **CSP Bypass** (niveaux Low et Medium). Pour chaque attaque, la
fiche reprend le principe, les étapes, le résultat attendu, la cause racine et
les bonnes pratiques de remédiation (requêtes préparées, jetons CSRF,
vérification de l'ancien mot de passe, CSP à nonce aléatoire, validation
serveur).

La fiche s'appuie sur le guide `Guide_DVWA_Installation_5_Attaques.pdf`
(**11 pages**, 204 745 octets, juillet 2026, niveau M1 Systèmes et Réseaux).
Ce guide est un **support pédagogique sans capture ni journal d'exécution** :
les résultats y sont des « résultats attendus », clairement distingués ici de
mesures réelles. Le PDF source **n'est pas copié dans le dépôt** (identifiant
de connexion et mot de passe de laboratoire en clair) ; les **11 rendus de
pages** publiés dans `screenshots/` masquent ces deux valeurs.

## Environnement

| Élément | Détail |
|---|---|
| Cadre | Guide pratique « Sécurité des protocoles web — Installation de DVWA et Tests Pratiques de 5 Attaques Web », 11 pages, M1 Systèmes et Réseaux, juillet 2026 — PDF source non joint |
| Métadonnées source | `Guide_DVWA_Installation_5_Attaques.pdf`, 204 745 octets, SHA-256 `71a6c2e6f7f12523252dcb199445fdbba0ec3300390eabe16852c748b979b1e5`, PDF 1.7 A4, 11 pages, auteur « Un-named », créé et modifié le 11 juillet 2026 08:29:27 WAT avec ONLYOFFICE 9.3.1.8 |
| VM cible | Ubuntu Server 20.04/22.04 (prérequis), accès root/sudo, réseau Host-Only ou NAT ; aucune adresse réelle ni dimensionnement précisés dans le guide |
| Pile LAMP | `apache2`, `mysql-server`, `php`, `php-mysqli`, `php-gd`, `libapache2-mod-php`, `git` ; configuration PHP `allow_url_include = On` |
| Application | DVWA clonée depuis `https://github.com/digininja/DVWA.git` dans `/var/www/html/DVWA`, configuration `config/config.inc.php` (copiée depuis `.dist`) |
| Base de données | MySQL, base `dvwa`, utilisateur dédié avec droits `ALL PRIVILEGES ON dvwa.*`, tables `guestbook` et `users` créées via « Create / Reset Database » |
| Accès web | `http://<IP_DE_LA_VM>/DVWA/` ; identifiants par défaut publics de DVWA : `admin` / `password` |
| Outils d'attaque | Navigateur web, **OWASP ZAP** (proxy local `127.0.0.1:8080`, mode « Break »), prérequis Java `openjdk-11-jdk` |
| Niveaux de sécurité | `Low`, `Medium`, `High`, `Impossible` ; le guide porte sur Low et Medium |
| Secrets | Le PDF imprime un identifiant de connexion et un mot de passe MySQL de laboratoire : non publiés, remplacés par `<DB_USER>` / `<DB_PASSWORD>`, variables d'environnement ou `lab` / `<MDP>` sur les rendus de pages |
| Livrables publiés | 11 captures (rendus de pages 993 × 1404), 7 configurations, 8 scripts bash, 3 extraits de synthèse, schéma SVG + PNG 1440 × 1000, `README.md` (7 sections) et `rapport/audit.md` (10 fiches) |

## Architecture

![Architecture DVWA : poste d'attaque avec navigateur et OWASP ZAP, VM Ubuntu isolée Apache2/PHP/DVWA et MySQL dvwa, défenses recommandées](schemas/architecture.png)

Source vectorielle : [`schemas/architecture.svg`](schemas/architecture.svg).
Configurations : [`configs/`](configs/) · scripts : [`scripts/`](scripts/) ·
journaux de synthèse : [`logs/`](logs/).

```
Poste d'attaque (navigateur + OWASP ZAP 127.0.0.1:8080)
   │ HTTP
   ▼
VM Ubuntu Server 20.04/22.04 — Apache2 + PHP (mod_php)
   └── /var/www/html/DVWA  (config/config.inc.php)
          ├── SQL Injection  Low / Medium (requête interceptée par ZAP)
          ├── CSRF           Low / Medium (lien piégé, jeton)
          └── CSP Bypass     Low / Medium (script externe, nonce)
                 │ SQL
                 ▼
MySQL — base « dvwa » (tables guestbook, users…)
Remédiation : requêtes préparées, jeton CSRF unique, ancien mot de passe,
CSP stricte à nonce aléatoire, validation systématique côté serveur
```

- **Poste d'attaque** : le navigateur ouvre l'application exposée sur
  `http://<IP_DE_LA_VM>/DVWA/` ; pour l'attaque 2, il passe par le proxy
  OWASP ZAP (`127.0.0.1:8080`) qui intercepte et modifie la requête HTTP.
- **Serveur** : Apache2 exécute le code PHP de DVWA ; la configuration
  `config.inc.php` désigne la base MySQL `dvwa` ; `allow_url_include = On`
  est requis par certains modules mais affaiblit PHP (laboratoire isolé).
- **Base** : MySQL stocke les comptes et le contenu des modules ; les tables
  sont créées par le bouton « Create / Reset Database » de DVWA.
- **Niveaux** : Low ne met aucune protection ; Medium ajoute des protections
  partielles ; High et Impossible ne sont pas exploités dans ce guide.
- **Défenses** : chaque attaque est mise en regard de sa remédiation
  (voir le bandeau de droite du schéma et `rapport/audit.md`).

## Étapes clés

1. **Pile LAMP** (§ 3.1) — `apt update && apt upgrade` puis installation de
   `apache2`, `mysql-server`, `php`, `php-mysqli`, `php-gd` et
   `libapache2-mod-php`. Captures 03 et 04 ; script
   [`scripts/01-installer-lamp.sh`](scripts/01-installer-lamp.sh).
2. **Base MySQL** (§ 3.2) — `mysql_secure_installation`, puis création de la
   base `dvwa`, de l'utilisateur dédié et des droits. Valeurs réelles
   remplacées par des placeholders dans
   [`configs/mysql-creation-dvwa.sql`](configs/mysql-creation-dvwa.sql) ;
   script [`scripts/02-preparer-base-mysql.sh`](scripts/02-preparer-base-mysql.sh).
3. **Installation de DVWA** (§ 3.3–3.4) — clonage du dépôt dans
   `/var/www/html/DVWA`, permissions `www-data` et copie de
   `config/config.inc.php.dist` vers `config/config.inc.php`. Extrait
   [`configs/config.inc.php`](configs/config.inc.php) ; script
   [`scripts/03-installer-dvwa.sh`](scripts/03-installer-dvwa.sh).
4. **Paramètres PHP et premier accès** (§ 3.5–3.6) — passage de
   `allow_url_include` à `On`, redémarrage d'Apache2, ouverture de
   `http://<IP_DE_LA_VM>/DVWA/`, connexion `admin` / `password`, puis
   « Create / Reset Database » et contrôle `USE dvwa; SHOW TABLES;`. Captures
   04 et 05 ; [`configs/php-allow-url-include.ini`](configs/php-allow-url-include.ini) ;
   scripts [`scripts/04-configurer-php.sh`](scripts/04-configurer-php.sh) et
   [`scripts/05-verifier-acces-et-tables.sh`](scripts/05-verifier-acces-et-tables.sh).
5. **Attaque 1 — SQL Injection Low** (§ 5) — réglage sur Low, module SQL
   Injection, observation de `User ID = 1`, puis charges `%' or '1'='1'`,
   `%' or 0=0 union select null, version() #` et
   `%' and 1=0 union select null, table_name from information_schema.tables #`.
   Capture 06 ; script
   [`scripts/06-rejouer-sqli-session.sh`](scripts/06-rejouer-sqli-session.sh).
6. **Attaque 2 — SQL Injection Medium via OWASP ZAP** (§ 6) — installation de
   `openjdk-11-jdk` et de ZAP, proxy navigateur sur `127.0.0.1:8080`, passage
   en Medium, interception « Break », remplacement du paramètre `id` par
   `%' or '1'='1`, transmission. Capture 07.
7. **Attaque 3 — CSRF Low** (§ 7) — URL vulnérable
   [`configs/url-csrf-low.example`](configs/url-csrf-low.example) et page HTML
   piégée [`configs/page-piegee-csrf.html`](configs/page-piegee-csrf.html) ;
   clic de la victime connectée, changement de mot de passe imposé. Capture
   08 ; script [`scripts/07-generer-page-piegee-csrf.sh`](scripts/07-generer-page-piegee-csrf.sh).
8. **Attaque 4 — CSRF Medium** (§ 8) — rejeu de l'URL piégée refusé faute de
   jeton, observation de la requête légitime avec ZAP, récupération dynamique
   du jeton puis validation. Capture 09.
9. **Attaque 5 — CSP Bypass** (§ 9) — dépôt de `app.js` dans
   `/var/www/html/DVWA`, test en Low avec
   `http://<IP_VM>/DVWA/app.js`, puis en Medium observation du nonce dans le
   code source et tentative de réutilisation. Captures 10 et 11 ;
   [`configs/app.js`](configs/app.js), [`configs/csp-bypass-exemple.html`](configs/csp-bypass-exemple.html) ;
   script [`scripts/08-generer-script-csp.sh`](scripts/08-generer-script-csp.sh).

## Résultat prouvé

**Ce que la source établit réellement.** Le guide de 11 pages décrit les
commandes et les étapes des cinq attaques avec leurs **résultats attendus**
et leurs causes racines. Il ne contient **aucune capture d'écran, aucun
journal horodaté ni aucune sortie de terminal** : les 11 PNG de `screenshots/`
sont des rendus fidèles de ses pages (120 dpi, 993 × 1404 px), pas des
preuves d'exécution. Les identifiants de laboratoire du PDF sont masqués sur
ces rendus (`lab`, `<MDP>`), et le PDF n'est pas joint.

**Rendu de pages publiés (11) :**

| Capture | Page | Contenu |
|---|---|---|
| [![Couverture](screenshots/01-couverture.png)](screenshots/01-couverture.png) | 1 | Page de garde : titre, environnement, cible DVWA, outils, attaques, niveau M1 |
| [![Sommaire](screenshots/02-sommaire.png)](screenshots/02-sommaire.png) | 2 | Sommaire en 10 chapitres |
| [![Introduction](screenshots/03-introduction-dvwa.png)](screenshots/03-introduction-dvwa.png) | 3 | Introduction à DVWA, familles de failles, avertissement, prérequis, § 3.1 LAMP |
| [![Installation MySQL](screenshots/04-installation-lamp-mysql.png)](screenshots/04-installation-lamp-mysql.png) | 4 | § 3.2 MySQL (base `dvwa`, utilisateur dédié), § 3.3–3.5 clonage, config, php.ini |
| [![Configuration DVWA](screenshots/05-configuration-dvwa-niveaux.png)](screenshots/05-configuration-dvwa-niveaux.png) | 5 | § 3.6 premier accès et tables, § 4 niveaux Low/Medium/High/Impossible |
| [![Attaque 1 SQLi Low](screenshots/06-attaque1-injection-sql-low.png)](screenshots/06-attaque1-injection-sql-low.png) | 6 | Attaque 1 — Injection SQL Low : principe, étapes, charges, résultat attendu, cause racine |
| [![Attaque 2 SQLi ZAP](screenshots/07-attaque2-injection-sql-zap-medium.png)](screenshots/07-attaque2-injection-sql-zap-medium.png) | 7 | Attaque 2 — SQLi Medium avec OWASP ZAP : interception et modification de `id` |
| [![Attaque 3 CSRF Low](screenshots/08-attaque3-csrf-low.png)](screenshots/08-attaque3-csrf-low.png) | 8 | Attaque 3 — CSRF Low : URL sans jeton, page HTML piégée, changement de mot de passe |
| [![Attaque 4 CSRF Medium](screenshots/09-attaque4-csrf-jeton-medium.png)](screenshots/09-attaque4-csrf-jeton-medium.png) | 9 | Attaque 4 — CSRF Medium : rejeu refusé, observation ZAP, récupération du jeton |
| [![Attaque 5 CSP](screenshots/10-attaque5-contournement-csp.png)](screenshots/10-attaque5-contournement-csp.png) | 10 | Attaque 5 — CSP Bypass : `app.js`, URL `http://<IP_VM>/DVWA/app.js`, nonce Medium |
| [![Tableau récapitulatif](screenshots/11-tableau-recapitulatif-bonnes-pratiques.png)](screenshots/11-tableau-recapitulatif-bonnes-pratiques.png) | 11 | § 6 tableau récapitulatif des 5 attaques et bonnes pratiques de remédiation |

**Synthèse des attaques (résultats attendus du guide, non mesurés) :**

| # | Attaque | Niveau | Résultat attendu | Cause racine / remédiation |
|---|---|---|---|---|
| 1 | Injection SQL | Low | Extraction de tous les utilisateurs, version du SGBD, liste des tables via `UNION` et `information_schema` | Concaténation directe de l'entrée → requêtes préparées PDO/mysqli |
| 2 | Injection SQL via OWASP ZAP | Medium | Même injection malgré la liste déroulante, en modifiant `id` dans la requête interceptée | Restriction uniquement côté interface HTML → valider et préparer côté serveur |
| 3 | CSRF | Low | Changement du mot de passe de la victime à son insu via un lien piégé, puis connexion de l'attaquant | Aucun jeton, aucun controle de referer → jeton CSRF unique et aléatoire, vérification de l'ancien mot de passe |
| 4 | Contournement du jeton CSRF | Medium | Lien statique rejeté, mais contournement possible si le jeton peut être observé/extrait dynamiquement | Jeton vérifié mais obtenable → protection de l'obtention, usage unique, contrôle d'origine |
| 5 | Contournement CSP | Low / Medium | Low : script externe exécuté sans restriction ; Medium : exécution si le nonce est prévisible ou exposé | Low sans restriction ; Medium à nonce constant → nonce aléatoire par requête, sans `'unsafe-inline'` |

**Configurations, scripts et journaux publiés :**

- Configurations (7) : [`config.inc.php`](configs/config.inc.php),
  [`php-allow-url-include.ini`](configs/php-allow-url-include.ini),
  [`mysql-creation-dvwa.sql`](configs/mysql-creation-dvwa.sql),
  [`url-csrf-low.example`](configs/url-csrf-low.example),
  [`page-piegee-csrf.html`](configs/page-piegee-csrf.html),
  [`app.js`](configs/app.js),
  [`csp-bypass-exemple.html`](configs/csp-bypass-exemple.html).
- Scripts (8, syntaxe `bash -n` validée) :
  [`01-installer-lamp.sh`](scripts/01-installer-lamp.sh),
  [`02-preparer-base-mysql.sh`](scripts/02-preparer-base-mysql.sh),
  [`03-installer-dvwa.sh`](scripts/03-installer-dvwa.sh),
  [`04-configurer-php.sh`](scripts/04-configurer-php.sh),
  [`05-verifier-acces-et-tables.sh`](scripts/05-verifier-acces-et-tables.sh),
  [`06-rejouer-sqli-session.sh`](scripts/06-rejouer-sqli-session.sh),
  [`07-generer-page-piegee-csrf.sh`](scripts/07-generer-page-piegee-csrf.sh),
  [`08-generer-script-csp.sh`](scripts/08-generer-script-csp.sh).
- Extraits de synthèse (3, pas des journaux bruts) :
  [`logs/01-extrait-installation-lamp-dvwa.log`](logs/01-extrait-installation-lamp-dvwa.log),
  [`logs/02-extrait-attaques-sqli-csrf-csp.log`](logs/02-extrait-attaques-sqli-csrf-csp.log),
  [`logs/03-extrait-limites-ecarts.log`](logs/03-extrait-limites-ecarts.log).

**Réserve majeure :** aucune capture d'exécution, aucun journal horodaté ni
aucune mesure réelle n'est joint ; le caractère reproductible est porté par
les scripts et les configurations, pas par une preuve d'exécution.

## Problèmes rencontrés

- **Support sans preuve d'exécution** — le guide ne contient ni image ni
  journal ; les résultats sont présentés comme attendus. Aucune capture n'a
  été inventée ; les 11 PNG sont des rendus de pages, signalés comme tels.
- **Identifiant et mot de passe en clair dans le PDF** — l'invite root et le
  compte MySQL du laboratoire sont masqués sur les rendus ; le PDF n'est pas
  copié dans le dépôt ; tous les fichiers texte utilisent des placeholders ou
  des variables d'environnement.
- **Chemin PHP 7.4** — le guide édite `/etc/php/7.4/apache2/php.ini` (Ubuntu
  20.04) alors que les prérequis citent aussi Ubuntu 22.04 (PHP 8.1 par
  défaut) ; le script 04 détecte le `php.ini` Apache installé.
- **CSRF Medium** — le guide décrit un jeton anti-CSRF en Medium ; selon la
  version de DVWA, Medium vérifie plutôt le `Referer` et le jeton intervient
  en High/Impossible. Le scénario est donc à confronter au code cloné.
- **Nonce CSP Medium** — l'exemple de nonce imprimé est constant ; un nonce
  sûr doit être aléatoire et à usage unique. La façon dont DVWA l'expose
  dépend de la version.
- **Paramètre `allow_url_include = On`** — nécessaire à certains modules DVWA
  mais affaiblit PHP ; à réserver à une VM de laboratoire isolée.
- **Identifiants par défaut `admin` / `password`** — publics et propres à
  DVWA, à changer dès que l'application n'est plus strictement isolée.
- **Commande `chown -R www-data:www-data /var/www/html/*`** — trop large ;
  le script 03 la restreint à `/var/www/html/DVWA`.
- **Numérotation continue des étapes** — le guide commence ses listes à 11,
  17, 23, 28, 33 et 37 ; la fiche rétablit un découpage par étape.
- **Adresses et dimensionnement absents** — seuls `<IP_DE_LA_VM>` et
  `<IP_VM>` sont fournis ; aucun plan d'adressage, hyperviseur, RAM/CPU ou
  versions logicielles précises ne figure dans le guide.
- **ZAP non détaillé** — l'installation de ZAP est renvoyée au site officiel
  et aucune capture d'interception ne prouve l'attaque 2.
- **Périmètre limité** — cinq scénarios seulement (SQLi, CSRF, CSP) ; pas de
  XSS, upload, command injection, ni de contournement High/Impossible.
- **Aucune durée** — le guide n'indique pas de durée de projet ; la fiche n'en
  avance aucune.

## Durée et publication

- **Source** : `Guide_DVWA_Installation_5_Attaques.pdf`, 11 pages, 204 745
  octets, SHA-256 `71a6c2e6f7f12523252dcb199445fdbba0ec3300390eabe16852c748b979b1e5`,
  PDF 1.7 A4, auteur « Un-named », créé et modifié le **11 juillet 2026 à
  08:29:27 WAT** avec ONLYOFFICE 9.3.1.8. **Non copié dans le dépôt**.
- **Durée** : aucune durée globale n'est documentée dans le guide ; seules les
  dates du PDF (création/modification le 11 juillet 2026) sont connues.
- **Publication** : fiche créée le **22 décembre 2026** dans `sysadmin-lab`,
  catégorie *Projets personnels & académiques* (`21-projets-personnels`,
  projet `21-11`) ; **refondue le 24 décembre 2026** avec les 11 rendus de
  pages, 7 configurations, 8 scripts, 3 extraits de synthèse et le schéma
  d'architecture, à partir du guide PDF fourni.
- **Auteur de la fiche** : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- **Suite possible** : exécuter réellement le laboratoire dans une VM isolée
  et joindre des captures horodatées, confronter les attaques 4 et 5 au code
  de la version DVWA installée, puis appliquer et vérifier les remédiations
  (requêtes préparées, jetons, nonce aléatoire).

Traçabilité détaillée : [`rapport/audit.md`](rapport/audit.md).
