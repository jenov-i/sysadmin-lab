# Réaliser un test d’intrusion complet sur une application volontairement vulnérable (Juice Shop)

## Objectif

Juice Shop est une application web volontairement vulnérable : elle sert à
apprendre à chercher, exploiter et qualifier des failles dans un cadre légal.
L’objectif est d’en faire un **audit HTTP complet et reproductible**, pas une
démonstration isolée : reconnaissance, exploitation contrôlée, preuve de chaque
constat, qualification et recommandation.

Dix vulnérabilités distinctes sont prouvées dans le rapport : injection SQL
d’authentification et d’extraction, mot de passe administrateur faible, XSS
exécuté dans un navigateur, contrôle d’accès horizontal sur les paniers,
fichiers sensibles exposés, énumération de comptes, absence de limitation des
tentatives, quantité négative et en-têtes de sécurité manquants.

Tout se passe dans une VM jetable, sans donnée réelle et sans cible extérieure.
Chaque constat renvoie à une requête réelle, à sa réponse et à une capture ou un
journal brut.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | QEMU/KVM, VM jetable `srv-juice` (2 vCPU, 2 Gio, disque 20 Gio) |
| Système | Debian GNU/Linux 13.2 « trixie », noyau 6.12.57+deb13-amd64 |
| Cible | OWASP Juice Shop **20.5.0**, image `bkimminich/juice-shop:latest` |
| Digest de l’image | `sha256:bf5cb00387fe6dee800d8171cd99ede78a9096d59aa88875d39ad48e9558148f` |
| Conteneur | Docker **26.1.5+dfsg1**, publication `3000:3000`, unité `juice-shop.service` |
| Réseau | NAT QEMU `10.0.2.15/24`, SSH hôte `127.0.0.1:2300`, HTTP hôte `127.0.0.1:3000` |
| Outils | `curl`, `jq` 1.7, `nmap` 7.95, Chromium **156.0.8078.114**, chromedriver |
| Comptes de test | créés par les scripts, mot de passe de laboratoire `Audit2026!` |
| Compte administrateur | `admin@juice-sh.op` / `admin123` — faiblesse volontaire de la cible |
| Isolation | aucun accès entrant depuis l’extérieur de l’hôte ; aucune cible réelle |

Les identifiants ci-dessus sont ceux de l’application d’entraînement, recréés
par les scripts. Ils ne donnent accès à rien d’autre.

## Architecture

![Architecture : poste d’audit, VM, conteneur Juice Shop, dix constats](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg).

La VM Debian exécute Docker et un seul conteneur : Juice Shop sur le port 3000.
Le conteneur est construit sur une image **distroless** (pas de shell, pas de
`cat`, pas de `ls`), ce qui limite l’inspection depuis l’intérieur : la version
applicative est lue dans l’étiquette OCI de l’image, pas dans un fichier du
conteneur.

Les outils d’audit (`curl`, `jq`, `nmap`, Chromium headless et chromedriver)
sont installés **dans la même VM** et attaquent `127.0.0.1:3000` par la boucle
locale. QEMU ne sert qu’à installer la VM et à permettre un contrôle depuis
l’hôte, via les redirections `2300` (SSH) et `3000` (HTTP). Il n’y a ni proxy,
ni WAF, ni séparation réseau supplémentaire.

Le conteneur est lancé par une unité systemd `enabled` avec
`Restart=always` : le service est prévu pour revenir au démarrage de la VM.
Ce redémarrage complet n’a pas été rejoué dans cet audit ; seul l’état
`enabled / active` est constaté dans les journaux.

## Étapes clés

1. **Installer la VM** ([`logs/01-preparation.txt`](logs/01-preparation.txt),
   [`logs/01b-nom-hote.txt`](logs/01b-nom-hote.txt)) : preseed Debian, disque
   20 Gio, 2 Gio de RAM, SSH sur `2300`, redirection `3000:3000`. Le preseed
   n’applique pas le nom d’hôte ; il est corrigé par
   [`scripts/01b-nom-hote.sh`](scripts/01b-nom-hote.sh).
2. **Installer Docker et les outils**
   ([`scripts/02-installer-docker.sh`](scripts/02-installer-docker.sh),
   [`logs/02-paquets.txt`](logs/02-paquets.txt)) : `docker.io`, `jq`, `nmap`.
3. **Installer le navigateur d’audit**
   ([`scripts/02b-navigateur.sh`](scripts/02b-navigateur.sh),
   [`logs/02b-navigateur.txt`](logs/02b-navigateur.txt)) : Chromium et
   chromedriver, pour prouver l’exécution du XSS autrement que par une réponse
   HTTP.
4. **Déployer la cible**
   ([`scripts/03-deployer-juice-shop.sh`](scripts/03-deployer-juice-shop.sh),
   [`configs/juice-shop.service`](configs/juice-shop.service),
   [`logs/03-deploiement.txt`](logs/03-deploiement.txt)) : récupération de
   l’image, unité systemd, attente du `HTTP 200`, version et digest.
5. **Reconnaître la surface**
   ([`scripts/04-reconnaissance.sh`](scripts/04-reconnaissance.sh),
   [`logs/04-reconnaissance.txt`](logs/04-reconnaissance.txt)) : `nmap`,
   en-têtes, `robots.txt`, listing `/ftp/`, endpoint de version.
6. **Exploiter l’injection SQL**
   ([`scripts/05-injection-sql.sh`](scripts/05-injection-sql.sh),
   [`logs/05-injection-sql.txt`](logs/05-injection-sql.txt)) : contournement du
   login, extraction `UNION`, comparaison du hash avec `md5("admin123")`.
7. **Tester le contrôle d’accès**
   ([`scripts/06-controle-acces.sh`](scripts/06-controle-acces.sh),
   [`logs/06-controle-acces.txt`](logs/06-controle-acces.txt)) : deux comptes,
   lecture et modification du panier de l’autre.
8. **Exploiter les fichiers exposés**
   ([`scripts/07-fichiers-exposes.sh`](scripts/07-fichiers-exposes.sh),
   [`logs/07-fichiers-exposes.txt`](logs/07-fichiers-exposes.txt)) : document
   confidentiel, base KeePass, sauvegarde contournée par octet nul.
9. **Tester les comptes et la logique métier**
   ([`scripts/08-comptes-faibles.sh`](scripts/08-comptes-faibles.sh),
   [`scripts/09-logique-metier.sh`](scripts/09-logique-metier.sh),
   [`logs/08-comptes-faibles.txt`](logs/08-comptes-faibles.txt),
   [`logs/09-logique-metier.txt`](logs/09-logique-metier.txt)) : mot de passe
   faible, énumération, vingt tentatives sans limite, quantité négative.
10. **Prouver le XSS et relever les en-têtes**
    ([`scripts/10-xss-entetes.sh`](scripts/10-xss-entetes.sh),
    [`scripts/11-preuve-xss-navigateur.sh`](scripts/11-preuve-xss-navigateur.sh),
    [`logs/10-xss-entetes.txt`](logs/10-xss-entetes.txt),
    [`logs/11-preuve-xss.txt`](logs/11-preuve-xss.txt)) : chargement de la
    charge utile dans Chromium, vérification du titre et du DOM, capture
    visuelle, contrôle des en-têtes et des versions.

## Résultat prouvé

| Capture | Ce qu’elle montre |
|---|---|
| ![cible](screenshots/01-cible-docker.png) | `srv-juice`, Debian 13.2 ; conteneur `juice` actif ; version **20.5.0** ; digest `sha256:bf5cb003…` ; `/`, `/ftp/` et `/robots.txt` en **HTTP 200** |
| ![injection SQL](screenshots/02-injection-sql.png) | Login `' OR 1=1--` → **HTTP 200**, JWT `rôle admin` ; recherche `UNION` → **35 comptes** ; `md5("admin123")` égal au hash de l’administrateur |
| ![panier](screenshots/03-panier-idor.png) | Deux comptes, paniers **12** et **13** ; le jeton de C lit le panier de D ; `PUT /api/BasketItems/14` → quantité **3**, panier de D modifié |
| ![fichiers](screenshots/04-fichiers-exposes.png) | `robots.txt` : `Disallow: /ftp` ; `acquisitions.md` **200**, 909 octets ; `incident-support.kdbx` **200**, signature `03d9a29a67fb4bb5` ; `package.json.bak` **403** mais **200** via `%2500.md` |
| ![comptes](screenshots/05-comptes-faibles.png) | `admin123` → **HTTP 200**, rôle admin ; hash identique à `md5("admin123")` ; compte existant → question secrète, compte inconnu → réponse vide |
| ![limites](screenshots/06-sans-limite-quantite.png) | **20 × HTTP 401 en 1 s**, aucune limitation, connexion valide juste après ; quantité **-5** acceptée, panier négatif |
| ![XSS et en-têtes](screenshots/07-xss-entetes.png) | CSP, HSTS et `Referrer-Policy` **absents** ; version **20.5.0** et `Express ^4.22.1` divulguées ; titre du document **XSS-PROUVE**, **1 iframe** injectée |
| ![XSS navigateur](screenshots/08-xss-navigateur.png) | Preuve visuelle dans Chromium : la charge utile affiche **XSS-PROUVE** dans la page de résultats, bannière d’accueil masquée |

Le rapport détaillé, fiche par fiche, est dans
[`rapport/audit.md`](rapport/audit.md). Chaque fiche donne la requête, la
réponse observée, l’impact et la recommandation.

Journaux :

- [`logs/01-preparation.txt`](logs/01-preparation.txt) — système, ressources,
  réseau, accès aux dépôts et à Docker Hub, outils présents.
- [`logs/01b-nom-hote.txt`](logs/01b-nom-hote.txt) — correction du nom d’hôte
  `debian` → `srv-juice`.
- [`logs/02-paquets.txt`](logs/02-paquets.txt) — Docker 26.1.5, jq 1.7,
  nmap 7.95 ; service `enabled / active`.
- [`logs/02b-navigateur.txt`](logs/02b-navigateur.txt) — Chromium et
  chromedriver 156.0.8078.114.
- [`logs/03-deploiement.txt`](logs/03-deploiement.txt) — image, unité systemd,
  `HTTP 200`, version 20.5.0, digest.
- [`logs/04-reconnaissance.txt`](logs/04-reconnaissance.txt) — `nmap`, en-têtes,
  `robots.txt`, listing `/ftp/`, version applicative.
- [`logs/05-injection-sql.txt`](logs/05-injection-sql.txt) — login contourné,
  35 comptes extraits, hash vérifié hors ligne.
- [`logs/06-controle-acces.txt`](logs/06-controle-acces.txt) — lecture et
  modification du panier d’un autre utilisateur.
- [`logs/07-fichiers-exposes.txt`](logs/07-fichiers-exposes.txt) — document
  confidentiel, KeePass, sauvegarde et contournement par octet nul.
- [`logs/08-comptes-faibles.txt`](logs/08-comptes-faibles.txt) — mot de passe
  administrateur et énumération.
- [`logs/09-logique-metier.txt`](logs/09-logique-metier.txt) — vingt échecs sans
  limitation, quantité négative.
- [`logs/10-xss-entetes.txt`](logs/10-xss-entetes.txt) — en-têtes, versions,
  exécution du XSS dans chromedriver.
- [`logs/11-preuve-xss.txt`](logs/11-preuve-xss.txt) — capture navigateur de la
  preuve visuelle.

## Les dix constats

| # | Constat | Gravité | Recommandation principale |
|---|---|---|---|
| 1 | Contournement d’authentification par injection SQL | Critique | Requêtes préparées, validation de l’e-mail |
| 2 | Extraction de la table `Users` par `UNION SELECT` | Critique | Requêtes préparées, hachage Argon2id, erreurs masquées |
| 3 | Mot de passe administrateur faible (`admin123`) | Critique | Mot de passe aléatoire, MFA, contrôle de compromission |
| 4 | XSS dans la recherche, exécuté dans Chromium | Élevé | Échappement, suppression des URL `javascript:`, CSP |
| 5 | Contrôle d’accès horizontal sur les paniers | Élevé | Vérifier la propriété côté serveur à chaque requête |
| 6 | Fichiers sensibles exposés sous `/ftp/` | Élevé | Sortir les fichiers de la racine web, supprimer le listing |
| 7 | Énumération des comptes par la question secrète | Élevé | Réponse générique, limitation, second facteur |
| 8 | Aucune limitation des tentatives de connexion | Moyen | Limitation par compte et par IP, verrouillage temporaire |
| 9 | Quantité négative acceptée dans le panier | Moyen | Validation serveur `quantité > 0`, total recalculé |
| 10 | En-têtes de sécurité absents, versions divulguées | Moyen | CSP, HSTS, `Referrer-Policy`, versions masquées |

## Ce que le laboratoire ne reproduit pas

- **Une cible réelle.** Juice Shop est conçue pour être vulnérable ; les
  constats sont connus et documentés par les auteurs. Le travail porte sur la
  méthode, la preuve et la qualification, pas sur la découverte.
- **Un environnement de production.** Pas de HTTPS, pas de WAF, pas de reverse
  proxy, pas de SIEM, pas de sondes de détection : le volet « détection et
  réponse » n’est pas évalué.
- **Une revue de code.** L’audit est en boîte noire, à partir du HTTP et des
  fichiers exposés ; le code source de l’application n’a pas été relu.
- **Des tests exhaustifs.** Pas de scan automatisé type Burp/ZAP, pas de
  fuzzing de tous les paramètres, pas de test de charge, pas de test mobile.
- **Une remédiation déployée.** Les corrections sont des recommandations : les
  appliquer demanderait de reconstruire l’application, qui est volontairement
  vulnérable.
- **Une isolation parfaite des données.** Les comptes et paniers de test
  persistent dans la base SQLite du conteneur jusqu’à sa recréation ; aucun
  utilisateur réel n’est présent.

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| La VM s’appelait `debian` au lieu de `srv-juice` | Le preseed est lu après `netcfg` : `netcfg/get_hostname` arrive trop tard | [`scripts/01b-nom-hote.sh`](scripts/01b-nom-hote.sh) réapplique `hostnamectl` et `/etc/hosts` |
| `systemctl enable juice` échouait | Le fichier d’unité s’appelle `juice-shop.service`, pas `juice.service` | Le script active explicitement `juice-shop` ; le conteneur garde le nom court `juice` |
| Impossible de lire `package.json` dans le conteneur | L’image est **distroless** : ni `sh`, ni `cat`, ni `ls` | Version lue dans l’étiquette OCI `org.opencontainers.image.version` avec `docker inspect` |
| `nmap -sV` ne reconnaissait pas le service sur `3000/tcp` | Le service HTTP renvoie une page Angular, pas une empreinte de serveur classique | Empreinte manuelle par `curl -I`, `robots.txt` et endpoint de version |
| L’injection `UNION` échouait sur `near "UNION": syntax error` | La requête d’origine enferme le terme dans deux parenthèses | Charge utile `a')) UNION SELECT …` ; le nombre de colonnes est déterminé par essais successifs (9, 10, 11) |
| Le XSS ne pouvait pas être prouvé par `alert()` | Une boîte de dialogue bloque le navigateur headless | Preuve par `document.title` et comptage d’iframe, puis capture visible avec `document.write` |
| La capture sur le terminal virtuel restait figée | Un VT occupé par la capture précédente refusait `openvt` ; le processus `sleep` restait attaché | VT libre différent pour chaque capture, nettoyage des processus du VT avant de recommencer |
| Le script de panier échouait à la deuxième exécution | Les comptes fixes existaient déjà et l’article était déjà dans le panier (`HTTP 500`) | Comptes uniques par exécution (`date +%s`), ajout d’article neuf à chaque passage |
| `printf '--- Base KeePass…'` affichait une erreur d’option | `printf` interprète un format commençant par `-` comme une option | Format `printf '%s\n' "--- …"` |
| Les compteurs de comptes diffèrent entre journal et capture | Les scripts créent des comptes de test à chaque passage | Les fichiers disent « 35 comptes » au moment de leur exécution ; le rapport précise que les passages successifs font varier le total |

## Durée et publication

- Durée : environ 2 h de travail effectif le 30 novembre 2026 — installation de
  la VM, déploiement du conteneur, dix constats, captures, rapport et
  publication.
- VM `srv-juice` arrêtée proprement après les captures ; aucun conteneur ni
  processus laissé actif sur l’hôte.
- Publication : commit `a2542cb` sur `main` du dépôt public `sysadmin-lab`.
- Post LinkedIn : à venir.
