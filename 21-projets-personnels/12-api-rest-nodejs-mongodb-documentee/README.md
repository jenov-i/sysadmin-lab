# API REST Node.js / MongoDB documentée avec Swagger

## Objectif

Construire, documenter et tester une **API REST bancaire complète** en
partant d'une VM Ubuntu Server 22.04 : installer et administrer **MongoDB
7.0**, prendre en main la base `banque` avec `mongosh`, structurer un projet
**Node.js / Express** avec l'ODM **Mongoose**, exposer cinq endpoints CRUD
(`POST /client`, `GET /get_clients`, `PUT /client/:id`,
`DELETE /client/:id`, `PUT /client/versement/:numcompte`), puis générer une
documentation interactive **Swagger UI** et valider l'API par des tests réels
dans Swagger et en `curl`.

La fiche s'appuie uniquement sur le **rapport détaillé TP3** de 13 pages
rédigé par DANDOU Jenovi (CFI-CIRAS, 1er août 2026), qui contient le code, les
commandes et quatre captures Swagger UI horodatées. Elle remplace l'ancienne
fiche qui s'appuyait sur un support de cours de 57 pages et sur des
affirmations du portfolio non traçables dans ce rapport.

## Environnement

| Élément | Détail |
|---|---|
| Cadre | CFI-CIRAS — Rapport détaillé TP3, 13 pages (1er août 2026), DANDOU Jenovi — [PDF source](document/Rapport_detaille_TP3_DANDOU_Jenovi_M1.pdf) |
| Hyperviseur | VMware Workstation (VirtualBox en alternative), image ISO Ubuntu Server 22.04 LTS |
| Machine virtuelle | `node-mongo-api` (exemple de nom), 2 vCPU, 4 Go de RAM minimum, disque 20 Go en un seul fichier, IP statique `192.168.50.20`, OpenSSH server, réseau NAT/Bridged pour atteindre le port 3500 depuis l'hôte |
| Système | Ubuntu Server 22.04 LTS ; `sudo apt update && sudo apt upgrade -y`, paquets `curl`, `gnupg`, `net-tools` ; utilisateur de connexion SSH cité : `test` |
| Node.js | Node.js v20.20.2 et npm (version npm non imprimée ; procédure d'installation de Node.js non documentée dans le rapport) |
| Dépendances | `express ^5.2.1`, `mongoose ^9.9.1`, `body-parser ^2.3.0`, `swagger-autogen ^2.23.7`, `swagger-ui-express ^5.0.1` ; `cors` annoncé dans la commande d'installation mais absent de la capture `package.json` |
| Base de données | MongoDB 7.0 (`mongodb-org`, dépôt `jammy/mongodb-org/7.0`), service `mongod`, `mongodb://localhost:27017/banque`, collection `clients` |
| Ports | `3500/TCP` API Express et Swagger UI ; `27017/TCP` MongoDB (local) ; `22/TCP` SSH |
| Documentation | Swagger UI `API Banque 1.0.0`, OpenAPI 2.0, schéma `http`, base `http://192.168.50.20:3500/`, interface `/doc` |
| Données publiées | 7 fichiers dans `configs/`, 6 scripts dans `scripts/`, 3 extraits de synthèse dans `logs/`, 1 schéma SVG/PNG, 17 captures (13 pages + 4 extraits de figures) |

## Architecture

![Architecture de l'API REST Banque : Swagger UI et clients HTTP, Express sur le port 3500, routeur Mongoose, MongoDB 7.0 et preuves de test](schemas/architecture.png)

Source vectorielle : [`schemas/architecture.svg`](schemas/architecture.svg).
Code extrait : [`configs/`](configs/) · scripts de reprise :
[`scripts/`](scripts/) · journaux de synthèse : [`logs/`](logs/).

```
Swagger UI http://192.168.50.20:3500/doc  ·  navigateur  ·  curl
                 │ HTTP / JSON  (port 3500)
                 ▼
server_mongo.js — Express + body-parser
   app.use('/', routes)      app.use('/doc', swaggerUi.serve, setup)
                 │
                 ▼
routes.js — routeur Express (5 endpoints)
   POST   /client                          → new Client(...).save()
   GET    /get_clients                     → Client.find({})
   PUT    /client/:id                      → findByIdAndUpdate(..., { new: true })
   DELETE /client/:id                      → findByIdAndDelete(id)
   PUT    /client/versement/:numcompte     → findOne + parseInt + findOneAndUpdate
                 │
                 ▼
client.js — schéma Mongoose « clients »
   nom: String · prenom: String · code: Number · numcompte: String · solde: Number
                 │
                 ▼
db.js — mongoose.connect('mongodb://localhost:27017/banque')
                 │
                 ▼
MongoDB 7.0 — service mongod · base banque · collection clients
```

- **Couche de persistance** : MongoDB stocke les documents `clients` de la
  base `banque` (JSON/BSON, schéma non imposé par la base).
- **Couche d'accès aux données** : Mongoose définit le schéma et le modèle
  `Client` (`mongoose.model('clients', clientSchema)`).
- **Couche de présentation / API** : Express expose les routes REST et
  Swagger UI sert la documentation générée depuis `swagger.js`.
- **Organisation** : `db.js` (connexion), `client.js` (modèle), `routes.js`
  (endpoints), `swagger.js` (génération OpenAPI), `server_mongo.js` (point
  d'entrée sur le port 3500).
- **Flux Swagger** : `swagger.js` lit `./server_mongo.js`, écrit
  `./swagger_output.json` avec `host: 192.168.50.20:3500`, puis
  `server_mongo.js` charge ce fichier pour `/doc`.

## Étapes clés

1. **VM Ubuntu Server 22.04** — création dans VMware Workstation (Typical,
   ISO Ubuntu 22.04, 2 vCPU, 4 Go, disque 20 Go en un seul fichier), profil
   minimal, IP statique `192.168.50.20`, OpenSSH server. Mise à jour
   `apt update && apt upgrade -y` et installation de `curl`, `gnupg`,
   `net-tools` ; vérification `ip a`, `ssh test@192.168.50.20`,
   `node -v` (`v20.20.2`) et `npm -v`. Script :
   [`scripts/01-preparer-vm-ubuntu.sh`](scripts/01-preparer-vm-ubuntu.sh) ;
   captures 02 et 03 ; extrait :
   [`logs/01-extrait-vm-mongodb-mongosh.log`](logs/01-extrait-vm-mongodb-mongosh.log).
2. **Installation de MongoDB 7.0** — clé GPG
   `https://www.mongodb.org/static/pgp/server-7.0.asc`, dépôt
   [`configs/mongodb-org-7.0.list`](configs/mongodb-org-7.0.list) pour
   `jammy/mongodb-org/7.0`, `apt-get install -y mongodb-org`, puis
   `systemctl start mongod`, `daemon-reload`, `enable mongod` et
   `systemctl status mongod`. Script :
   [`scripts/02-installer-mongodb-7.sh`](scripts/02-installer-mongodb-7.sh) ;
   captures 03 et 04.
3. **Prise en main avec `mongosh`** — `mongosh`, `use banque`,
   `db.clients.insertOne({ nom: "N", prenom: "Philippe", numcompte: "1001",
   solde: 1000000, code: "12345" })`, `db.clients.find()`,
   `db.clients.findOneAndUpdate({numcompte:'1001'}, {$inc: {solde: 2000000}})`.
   Script : [`scripts/03-initialiser-base-mongosh.sh`](scripts/03-initialiser-base-mongosh.sh) ;
   capture 04 ; extrait : [`logs/01-extrait-vm-mongodb-mongosh.log`](logs/01-extrait-vm-mongodb-mongosh.log).
4. **Initialisation du projet Node.js** — `mkdir mongo_app`, `npm init -y`,
   `npm install mongoose express body-parser swagger-autogen
   swagger-ui-express cors --save`. `package.json` : `main: server_mongo.js`,
   scripts `start`, `swagger-autogen`, `test`, dépendances aux versions
   ci-dessus. Le rapport signale l'ajout de `cors` après un incident
   d'accès Swagger depuis une autre machine, mais la capture de
   `package.json` ne le contient pas. Fichiers :
   [`configs/package.json`](configs/package.json) ; script :
   [`scripts/04-deployer-projet-node.sh`](scripts/04-deployer-projet-node.sh) ;
   capture 05 ; extrait : [`logs/02-extrait-code-api-swagger.log`](logs/02-extrait-code-api-swagger.log).
5. **Connexion et modèle Mongoose** — `db.js` retire l'option obsolète
   `useNewUrlParser` et se connecte à `mongodb://localhost:27017/banque` en
   écoutant `error` et `open` (`Database connected successfully`) ;
   `client.js` définit `nom`, `prenom`, `code: Number`, `numcompte: String`,
   `solde: Number` et le modèle `clients`. Fichiers :
   [`configs/db.js`](configs/db.js), [`configs/client.js`](configs/client.js) ;
   captures 05 et 06.
6. **Routes CRUD et versement** — `routes.js` :
   `POST /client` (création, réponse 200 avec le document),
   `GET /get_clients` (`find({})`, correction « `clients` » au lieu de
   « `client` »), `PUT /client/:id` (`findByIdAndUpdate` avec `{ new: true }`),
   `DELETE /client/:id` (`findByIdAndDelete`),
   `PUT /client/versement/:numcompte` (`findOne` + `parseInt(client.solde) +
   parseInt(solde)` + `findOneAndUpdate`, message de succès ou « Ce client
   n'existe pas »). Toutes les erreurs sont journalisées puis renvoyées en
   HTTP 500. Fichier : [`configs/routes.js`](configs/routes.js) ; captures 06
   et 07 ; extrait : [`logs/02-extrait-code-api-swagger.log`](logs/02-extrait-code-api-swagger.log).
7. **Serveur Express** — `server_mongo.js` charge `express`, `body-parser`,
   `./db`, `./routes`, `swagger-ui-express` et `./swagger_output.json`,
   applique `bodyParser.json()`, monte les routes sur `/` et Swagger sur
   `/doc`, écoute le port 3500 et affiche « Server started on port 3500 ».
   Fichier : [`configs/server_mongo.js`](configs/server_mongo.js) ; capture 08.
8. **Génération Swagger et lancement** — `swagger.js` configure `info.title`
   « API Banque », `description` « API REST clients avec MongoDB/Mongoose »,
   `host: 192.168.50.20:3500`, `schemes: ['http']`, `outputFile:
   ./swagger_output.json` et `endpointsFiles: ['./server_mongo.js']`. Puis
   `node swagger.js` et `sudo node server_mongo.js` (sortie « Server started
   on port 3500 » et « Database connected successfully »). Documentation :
   `http://192.168.50.20:3500/doc`. Fichier :
   [`configs/swagger.js`](configs/swagger.js) ; script :
   [`scripts/05-generer-swagger-et-lancer.sh`](scripts/05-generer-swagger-et-lancer.sh) ;
   capture 08.
9. **Tests Swagger UI et curl** — cinq endpoints testés, scénario en six
   étapes (numérotées 15 à 20 dans le rapport : GET initial, POST, GET de
   confirmation, PUT, versement, DELETE), complété par deux appels `curl`
   (`GET /get_clients` et `POST /client` avec Dandou / Jenovi / compte 1002 /
   solde 105000). Script :
   [`scripts/06-tester-api-curl.sh`](scripts/06-tester-api-curl.sh) ;
   captures 09 à 17 ; extrait :
   [`logs/03-extrait-tests-resultats.log`](logs/03-extrait-tests-resultats.log).

## Résultat prouvé

Le rapport de 13 pages contient **quatre captures Swagger UI intégrées**
(Figures 1, 2, 4 et 5, pages 10 à 13) et des sorties texte. Les 13 pages sont
publiées en rendus fidèles à 120 dpi (993 × 1404 px) dans `screenshots/`, et
les quatre figures sont en plus reproduites en extraits agrandis
(1400 × 1170 px). Le PDF source est joint dans
[`document/Rapport_detaille_TP3_DANDOU_Jenovi_M1.pdf`](document/Rapport_detaille_TP3_DANDOU_Jenovi_M1.pdf).

**Preuves d'exécution visibles dans les captures Swagger UI :**

| Test visible | Source | Résultat constaté |
|---|---|---|
| POST `/client` — formulaire Legos / Aicha / code 12345 / compte 1004 / solde 700350 | Figure 1 (p. 10) et Figure 2 (p. 11) | **HTTP 200**, document créé `_id: 6a6d9e4438934447b6290214`, `numcompte: "1004"`, `solde: 700350`, `__v: 0` ; `Date: Sat, 01 Aug 2026 07:20:36 GMT`, `content-length: 120`, `content-type: application/json; charset=utf-8`, `x-powered-by: Express` |
| PUT `/client/:id` — Dandou / Jenovi / compte 1002, nouveau solde `300460` | Figure 4 (p. 12) | **HTTP 200** sur `/client/6a6d9acda0b96cbe5ff82786`, document renvoyé avec `solde: 300460`, `Date: Sat, 01 Aug 2026 07:22:28 GMT`, `content-length: 122` |
| PUT `/client/versement/1003` — montant `5000` | Figure 5 (p. 13) | **HTTP 200**, `{"message": "Versement sur le compte 1003 effectué avec succès"}`, `Date: Sat, 01 Aug 2026 07:23:37 GMT`, `content-length: 65` |
| Sortie terminal du serveur | Capture p. 8 (`F.2`) | « Server started on port 3500 » puis « Database connected successfully » |
| `curl GET /get_clients` et POST `/client` | Texte p. 9 (`G.3`) | JSON de deux clients : `N Philippe` (compte 1001, solde 1000000) et `Dandou Jenovi` (compte 1002, solde 105000) ; la création et la relecture confirment la persistance |
| `GET /get_clients` dans Swagger UI | Section visible en bas de la Figure 2 | Requête `GET http://192.168.50.20:3500/get_clients` préparée ; la réponse n'est pas montrée dans la capture |
| Interface Swagger | Figure 1 | `API Banque 1.0.0`, badge `OAS 2.0`, base URL `192.168.50.20:3500/`, schéma `HTTP` |

**Ce qui n'est pas prouvé par une capture** : la réponse de
`DELETE /client/:id` (seul le formulaire est visible en bas de la Figure 4,
et l'étape 20 du scénario est simplement affirmée) ; une réponse complète de
`GET /get_clients` dans Swagger ; la génération de `swagger_output.json`
elle-même. La Figure 3 est absente du rapport (numérotation 1, 2, 4, 5).
Les journaux de `logs/` sont des extraits de synthèse rédigés à partir du
rapport, pas des journaux d'exécution séparés.

**Captures publiées (13 pages + 4 extraits de figures) :**

| Capture | Ce qu'elle montre |
|---|---|
| ![Couverture](screenshots/01-couverture.png) | Page 1 — couverture CFI-CIRAS : « Rapport détaillé — TP3 — API REST avec Node.js, MongoDB et l'ORM Mongoose », réalisé par DANDOU Jenovi |
| ![Introduction et objectifs](screenshots/02-introduction-objectifs.png) | Page 2 — introduction, objectifs pédagogiques, versions installées (Node v20.20.2, Express ^5.2.1, Mongoose ^9.9.1…), architecture en trois couches, début de la partie A (prérequis matériels, création VMware) |
| ![Prérequis et création de la VM](screenshots/03-prerequis-creation-vm.png) | Page 3 — suite de la création VMware, installation Ubuntu Server (IP statique 192.168.50.20, OpenSSH), mise à jour, accès SSH, vérification Node.js, clé GPG et dépôt MongoDB 7.0, début de l'installation `mongodb-org` |
| ![Installation Ubuntu et MongoDB](screenshots/04-installation-ubuntu-mongodb.png) | Page 4 — démarrage et activation de `mongod`, prise en main `mongosh` (base `banque`, insertion, lecture, mise à jour), création de `mongo_app`, dépendances npm avec `cors`, début de `package.json` |
| ![package.json et db.js](screenshots/05-package-json-db-js.png) | Page 5 — capture nano `package.json` (sans `cors`), organisation du projet en cinq fichiers, début de `db.js` corrigé (`useNewUrlParser` retiré, connexion `mongodb://localhost:27017/banque`) |
| ![client.js et routes POST/GET](screenshots/06-client-js-routes-post-get.png) | Page 6 — capture `client.js` (schéma Mongoose et modèle `clients`), début de `routes.js` : `POST /client` et `GET /get_clients` avec le commentaire de correction « `clients` au lieu de `client` » |
| ![routes PUT, DELETE et versement](screenshots/07-routes-put-delete-versement.png) | Page 7 — captures `PUT /client/:id`, `DELETE /client/:id` et `PUT /client/versement/:numcompte` (calcul du solde, message de succès tronqué à droite) |
| ![server_mongo.js et Swagger](screenshots/08-server-swagger-lancement.png) | Page 8 — `server_mongo.js`, `swagger.js` (host `192.168.50.20:3500`), commandes `node swagger.js` et `sudo node server_mongo.js`, sortie terminal « Server started on port 3500 » et « Database connected successfully » |
| ![Tableau des endpoints et curl](screenshots/09-endpoints-curl-resultat.png) | Page 9 — URL `/doc`, tableau des cinq endpoints, scénario de test en six étapes (15 à 20), commandes `curl` GET/POST et résultat JSON des deux clients |
| ![Figure 1 — ajout d'un client](screenshots/10-figure1-ajout-client.png) | Page 10 — Figure 1 : interface Swagger UI « API Banque 1.0.0 OAS 2.0 », POST `/client` avec le corps Legos / Aicha / compte 1004 / solde 700350 |
| ![Figure 2 — réponse POST](screenshots/11-figure2-reponse-post.png) | Page 11 — Figure 2 : réponse HTTP 200 du POST `/client` avec le document créé (`_id: 6a6d9e44…`), en-têtes et date du 1er août 2026 07:20:36 GMT ; début de la section GET `/get_clients` |
| ![Figure 4 — test PUT](screenshots/12-figure4-tests-put.png) | Page 12 — Figure 4 : PUT `/client/{id}` sur le compte 1002 de Dandou, réponse HTTP 200 avec `solde: 300460`, date 07:22:28 GMT ; début de la section DELETE |
| ![Figure 5 — versement et conclusion](screenshots/13-figure5-versement-conclusion.png) | Page 13 — Figure 5 : PUT `/client/versement/1003` de 5000, réponse HTTP 200 « Versement sur le compte 1003 effectué avec succès », date 07:23:37 GMT ; conclusion du rapport |
| ![Extrait Figure 1](screenshots/14-extrait-figure1-ajout-client.png) | Extrait agrandi de la Figure 1 (page 10), 1400 × 1170 px : formulaire POST `/client` |
| ![Extrait Figure 2](screenshots/15-extrait-figure2-reponse-post.png) | Extrait agrandi de la Figure 2 (page 11), 1400 × 1170 px : réponse 200 et document Legos Aicha |
| ![Extrait Figure 4](screenshots/16-extrait-figure4-test-put.png) | Extrait agrandi de la Figure 4 (page 12), 1400 × 1170 px : mise à jour du solde de Dandou à 300460 |
| ![Extrait Figure 5](screenshots/17-extrait-figure5-versement.png) | Extrait agrandi de la Figure 5 (page 13), 1400 × 1170 px : message de succès du versement de 5000 sur le compte 1003 |

Journaux de synthèse (extraits du rapport, sans secret ni chemin local) :

- [`logs/01-extrait-vm-mongodb-mongosh.log`](logs/01-extrait-vm-mongodb-mongosh.log) — VM Ubuntu, MongoDB 7.0, commandes `mongosh` et initialisation du projet Node.js.
- [`logs/02-extrait-code-api-swagger.log`](logs/02-extrait-code-api-swagger.log) — code `db.js`, `client.js`, `routes.js`, `server_mongo.js`, `swagger.js`, commandes Swagger et écarts.
- [`logs/03-extrait-tests-resultats.log`](logs/03-extrait-tests-resultats.log) — endpoints, scénario, curl, figures horodatées, niveau de preuve et limites.

## Problèmes rencontrés

| Problème / écart constaté | Détail dans le rapport | Correctif ou précaution |
|---|---|---|
| CORS annoncé mais absent des captures | La partie D.2 ajoute `cors` après un incident, E.4 s'intitule « version finale avec CORS » et annonce le middleware `cors()`, mais `package.json` (p. 5) ne liste pas `cors` et `server_mongo.js` (p. 8) ne contient ni `require('cors')` ni `app.use(cors())` | Publier la version réellement testée : ajouter `const cors = require('cors')` et `app.use(cors())` si l'accès cross-origin est requis, ou retirer la mention CORS du rapport ; le code publié dans `configs/` reproduit la capture et signale l'écart |
| Figure 3 manquante | Les figures sont numérotées 1, 2, 4, 5 ; aucune Figure 3 n'est présente dans les 13 pages | Renuméroter ou joindre la capture manquante avant diffusion |
| DELETE et GET incomplètement illustrés | L'étape 20 du scénario affirme la vérification du DELETE ; la Figure 4 n'en montre que le formulaire et aucune figure n'affiche la réponse du DELETE ni une réponse complète de `GET /get_clients` | Joindre les captures manquantes ou reformuler la conclusion « tous les endpoints répondant correctement » |
| Erreurs 500 trop bavardes | Les cinq routes font `console.error(error)` puis `res.status(500).send(error)`, donc renvoient l'objet erreur complet au client | Répondre par un message générique (`{ error: 'Erreur interne' }`) et journaliser les détails côté serveur uniquement |
| Absence de validation et d'unicité | Le schéma Mongoose ne déclare ni `required`, ni `unique` sur `numcompte`, ni validation de format ; `insertOne`/`POST /client` acceptent des doublons de compte et des types approximatifs | Ajouter `required`, `unique`, validations et contraintes d'index ; vérifier l'existence avant création |
| Identifiant inconnu sans 404 | `findByIdAndUpdate` et `findByIdAndDelete` renvoient `null` avec un HTTP 200 si l'`_id` n'existe pas | Tester le résultat et renvoyer `404 Not Found` |
| API et base sans protection | API servie en HTTP clair sur `0.0.0.0:3500`, aucune authentification ni autorisation ; MongoDB écoute sur `localhost:27017` sans authentification décrite ; le serveur est lancé avec `sudo` dans le rapport | Réserver au labo ou à un réseau isolé ; en production ajouter HTTPS, authentification, rôles MongoDB et lancer le service sans privilèges root |
| `host` Swagger figé | `swagger.js` code `host: '192.168.50.20:3500'` | Paramétrer l'hôte via variable d'environnement pour éviter une documentation cassée si l'IP change |
| Node.js non documenté | Le rapport vérifie `node -v` (`v20.20.2`) mais ne décrit pas l'installation de Node.js/ npm sur Ubuntu 22.04 | Ajouter la procédure d'installation (dépôt NodeSource ou binaire officiel) et la version npm attendue |
| Réseau incomplet | Seule l'IP statique `192.168.50.20` est indiquée, sans fichier Netplan ni détail du réseau VMware ; le port 3500 exige un accès NAT/Bridged depuis l'hôte | Documenter le Netplan et la règle de pare-feu autorisant 3500/TCP depuis l'hôte |
| Numérotation et coquilles | Les étapes du scénario de test commencent à 15 ; l'introduction comporte une phrase incomplète (« ce document les captures d'écran ») ; le message de succès du versement est tronqué à droite p. 7 | Corriger la renumérotation et la phrase ; message complet repris depuis la Figure 5 dans `configs/routes.js` |
| Ancienne fiche | L'ancienne version s'appuyait sur un support de cours de 57 pages d'un autre auteur et sur des affirmations du portfolio (JWT, MySQL2, déploiement) absentes de ce rapport TP3 | Remplacée par la présente fiche fondée sur le rapport de 13 pages ; le périmètre réel est l'API Express/Mongoose/MongoDB avec Swagger |

## Durée et publication

- **Source** : `Rapport_detaille_TP3_DANDOU_Jenovi_M1.pdf`, 13 pages,
  1 147 550 octets, SHA-256
  `680bf77a7c09aa06911b4d8436b6410dcabe2e577d1b82369a5021e06b80be1e`,
  PDF 1.7, A4, créé et modifié le 1er août 2026 à 09:00:07 WAT avec
  ONLYOFFICE 9.3.1.8, auteur « Un-named » ; copie publiée dans
  [`document/Rapport_detaille_TP3_DANDOU_Jenovi_M1.pdf`](document/Rapport_detaille_TP3_DANDOU_Jenovi_M1.pdf).
- **Durée** : le rapport ne donne aucune durée globale. Les en-têtes HTTP des
  captures Swagger UI s'échelonnent du 1er août 2026 07:20:36 GMT
  (08:20:36 WAT) au 1er août 2026 07:23:37 GMT (08:23:37 WAT), soit
  3 min 01 s entre le POST de la Figure 2 et le versement de la Figure 5.
  La refonte de cette fiche (17 captures, 7 configurations, 6 scripts,
  3 journaux, schéma, README et audit) a été réalisée le 24 décembre 2026.
- **Publication** : fiche publiée le 22 décembre 2026 dans `sysadmin-lab`,
  catégorie *Projets personnels & académiques* (`21-projets-personnels`), puis
  refondue le 24 décembre 2026 sur la base du rapport détaillé de 13 pages,
  PDF source joint.
- **Auteur de la fiche** : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- **Suite possible** : ajouter `cors` et des validations, gérer les 404 et
  les erreurs 500 génériques, protéger l'API et MongoDB, paramétrer le `host`
  Swagger, joindre une capture de la réponse DELETE et un journal d'exécution
  horodaté.
