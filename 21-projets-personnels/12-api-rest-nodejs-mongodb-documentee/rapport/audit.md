# Rapport d’audit — API REST Node.js / MongoDB documentée avec Swagger

Projet `21-12` · *Projets personnels & académiques* · 22 décembre 2026, refondu le 24 décembre 2026

## Fiche 1 — Contexte et besoin

Le TP3 demande de construire de bout en bout une **API REST bancaire** en
partant d’une machine virtuelle Ubuntu : installer MongoDB, manipuler la base
`banque` avec `mongosh`, organiser un projet Node.js en fichiers séparés,
définir un modèle Mongoose, exposer cinq endpoints CRUD/versement avec
Express, documenter l’API avec Swagger UI et la tester réellement depuis
l’interface et en `curl`. Le rapport détaillé de 13 pages, rédigé par DANDOU
Jenovi dans le cadre CFI-CIRAS, inclut le code, les commandes et quatre
captures Swagger UI horodatées.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Cadre | CFI-CIRAS — Rapport détaillé TP3, 13 pages, DANDOU Jenovi, 1er août 2026 |
| Hyperviseur | VMware Workstation (VirtualBox en alternative) |
| VM | Ubuntu Server 22.04 LTS, `node-mongo-api` (exemple), 2 vCPU, 4 Go de RAM minimum, disque 20 Go en un seul fichier, IP statique `192.168.50.20`, OpenSSH server, réseau NAT/Bridged |
| Système | `apt update && apt upgrade -y` ; `curl`, `gnupg`, `net-tools` ; Node.js v20.20.2 ; npm (version non montrée) |
| Dépendances npm | `express ^5.2.1`, `mongoose ^9.9.1`, `body-parser ^2.3.0`, `swagger-autogen ^2.23.7`, `swagger-ui-express ^5.0.1` ; `cors` annoncé en D.2 mais absent de la capture `package.json` |
| Base | MongoDB 7.0 (`mongodb-org`), dépôt `jammy/mongodb-org/7.0`, service `mongod`, base `banque`, collection `clients` |
| API | Express sur le port 3500 ; Swagger UI sur `/doc` ; base documentée `http://192.168.50.20:3500/`, OpenAPI 2.0 |
| Livrables publiés | `README.md`, ce rapport, PDF source dans `document/`, 17 captures (13 pages + 4 extraits de figures), schéma SVG/PNG, 7 fichiers dans `configs/`, 6 scripts, 3 journaux de synthèse |
| Hors périmètre | Authentification, HTTPS, validation avancée, index d’unicité, tests automatisés, installation documentée de Node.js, configuration Netplan |

## Fiche 3 — Prérequis

1. VMware Workstation (ou VirtualBox) et l’ISO Ubuntu Server 22.04 LTS ;
   2 vCPU, 4 Go de RAM minimum, 20 Go de disque.
2. Lors de l’installation Ubuntu : profil minimal, IP statique
   `192.168.50.20`, utilisateur principal, OpenSSH server activé.
3. Accès Internet temporaire pour `apt`, la clé GPG et le dépôt MongoDB 7.0,
   puis pour `npm install` ; accès depuis l’hôte vers le port 3500
   (NAT/Bridged) et SSH vers la VM (`ssh test@192.168.50.20` dans le rapport).
4. Node.js v20.20.2 et npm présents sur la VM ; le rapport ne documente pas
   leur procédure d’installation.
5. MongoDB actif (`systemctl status mongod`) et base `banque` accessible en
   local sur `localhost:27017`, sans authentification décrite.
6. Aucun secret réel n’est publié : le rapport ne contient ni mot de passe, ni
   clé, ni jeton ; les données `N Philippe`, `Dandou Jenovi`, `Legos Aicha`,
   codes de compte et soldes sont des données de test du laboratoire.

## Fiche 4 — Architecture et flux

- **Trois couches** : persistance MongoDB (`banque`, collection `clients`),
  accès aux données Mongoose (`client.js`), présentation/API Express
  (`server_mongo.js`, `routes.js`) avec documentation Swagger (`swagger.js`).
- **Flux requête** : Swagger UI ou `curl` → HTTP JSON sur le port 3500 →
  `body-parser` → `routes.js` → modèle Mongoose `Client` → `db.js` →
  MongoDB `localhost:27017/banque`.
- **Endpoints** : `POST /client`, `GET /get_clients`, `PUT /client/:id`,
  `DELETE /client/:id`, `PUT /client/versement/:numcompte`.
- **Documentation** : `swagger.js` génère `./swagger_output.json` à partir de
  `./server_mongo.js` ; `server_mongo.js` monte `swagger-ui-express` sur
  `/doc` ; le `host` est figé à `192.168.50.20:3500` en schéma `http`.
- **Cloisonnement des fichiers** : `db.js` (connexion et événements),
  `client.js` (schéma et modèle), `routes.js` (routeur à cinq routes),
  `server_mongo.js` (application et port), `swagger.js` (génération OpenAPI).
- Schéma : [`../schemas/architecture.svg`](../schemas/architecture.svg) et
  [`../schemas/architecture.png`](../schemas/architecture.png).

```
Swagger UI /doc · navigateur · curl
        │ HTTP JSON :3500
        ▼
server_mongo.js — Express + body-parser
  app.use('/', routes) · app.use('/doc', swaggerUi...)
        ▼
routes.js — POST /client · GET /get_clients · PUT /client/:id
             DELETE /client/:id · PUT /client/versement/:numcompte
        ▼
client.js — Mongoose « clients » (nom, prenom, code, numcompte, solde)
        ▼
db.js — mongodb://localhost:27017/banque
        ▼
MongoDB 7.0 — mongod · base banque · collection clients
```

## Fiche 5 — VM Ubuntu, réseau et MongoDB

- **VM (p. 2–3, partie A)** : création VMware « Typical », ISO Ubuntu Server
  22.04, nom `node-mongo-api`, disque 20 Go en un seul fichier, RAM 4 Go,
  2 vCPU ; installation minimale, IP statique `192.168.50.20`, compte
  principal et OpenSSH server. Retrait de l’ISO et redémarrage.
- **Système** : `sudo apt update && sudo apt upgrade -y`, puis
  `sudo apt install -y curl gnupg net-tools`. Vérification réseau par `ip a`
  et accès `ssh test@192.168.50.20` ; la VM doit être en NAT/Bridged pour
  joindre le port 3500 depuis l’hôte. `node -v` retourne `v20.20.2`,
  `npm -v` est appelé sans sortie imprimée.
- **Absence de Netplan** : le rapport ne fournit aucun fichier Netplan ni
  détail de configuration VMware au-delà de ces étapes ; seule l’IP statique
  est documentée.
- **MongoDB 7.0 (p. 3–4, partie B)** :
  - clé GPG `https://www.mongodb.org/static/pgp/server-7.0.asc` déarmée dans
    `/usr/share/keyrings/mongodb-server-7.0.gpg` ;
  - dépôt `deb [ arch=amd64,arm64 signed-by=/usr/share/keyrings/mongodb-server-7.0.gpg ] https://repo.mongodb.org/apt/ubuntu jammy/mongodb-org/7.0 multiverse`
    publié dans [`../configs/mongodb-org-7.0.list`](../configs/mongodb-org-7.0.list) ;
  - `apt-get update`, `apt-get install -y mongodb-org` ;
  - `systemctl start mongod`, `daemon-reload`, `enable mongod`, puis
    `systemctl status mongod` (sortie non recopiée).
- **Prise en main `mongosh` (p. 4, partie C)** : `mongosh`, `use banque`,
  insertion d’un document `nom: "N"`, `prenom: "Philippe"`,
  `numcompte: "1001"`, `solde: 1000000`, `code: "12345"`, puis
  `db.clients.find()` et
  `db.clients.findOneAndUpdate({numcompte:'1001'}, {$inc: {solde: 2000000}})`.
  Les sorties de ces commandes ne sont pas imprimées ; le document réapparaît
  dans la réponse `curl` de la page 9 avec `solde: 1000000`.
- **Scripts** : [`../scripts/01-preparer-vm-ubuntu.sh`](../scripts/01-preparer-vm-ubuntu.sh)
  et [`../scripts/02-installer-mongodb-7.sh`](../scripts/02-installer-mongodb-7.sh) ;
  extrait : [`../logs/01-extrait-vm-mongodb-mongosh.log`](../logs/01-extrait-vm-mongodb-mongosh.log).
- **Captures** : pages 2 à 4 (`02-introduction-objectifs.png` à
  `04-installation-ubuntu-mongodb.png`).

## Fiche 6 — Projet Node.js et API Express/Mongoose

- **Initialisation (p. 4–5, partie D)** : `mkdir mongo_app && cd mongo_app`,
  `npm init -y`, puis
  `npm install mongoose express body-parser swagger-autogen swagger-ui-express cors --save`.
  Le rapport explique que `cors` a été ajouté après un incident pour l’accès
  Swagger depuis une autre machine. La capture `package.json` (p. 5) montre
  `name: mongo_app`, `version: 1.0.0`, `main: server_mongo.js`, scripts
  `start` (`node server_mongo.js`), `swagger-autogen` (`node swagger.js`) et
  `test`, et les dépendances `body-parser ^2.3.0`, `express ^5.2.1`,
  `mongoose ^9.9.1`, `swagger-autogen ^2.23.7`, `swagger-ui-express ^5.0.1` —
  **sans `cors`** (écart consigné). Fichier :
  [`../configs/package.json`](../configs/package.json) ; script :
  [`../scripts/04-deployer-projet-node.sh`](../scripts/04-deployer-projet-node.sh).
- **`db.js` (p. 5, E.1)** : connexion
  `mongoose.connect('mongodb://localhost:27017/banque')` ; l’option
  `useNewUrlParser` a été retirée car obsolète avec les drivers récents ;
  écoute `error` (`console.error.bind(console, 'connection error:')`) et
  `open` (message `Database connected successfully`). Fichier :
  [`../configs/db.js`](../configs/db.js).
- **`client.js` (p. 6, E.2)** : `clientSchema` avec `nom: String`,
  `prenom: String`, `code: Number`, `numcompte: String`, `solde: Number` ;
  `mongoose.model('clients', clientSchema)` exporté en `Client`. Aucun champ
  `required` ni contrainte `unique`. Fichier :
  [`../configs/client.js`](../configs/client.js).
- **`routes.js` (p. 6–7, E.3.1–E.3.5)** :
  - `POST /client` : déstructure `nom, prenom, code, numcompte, solde` de
    `req.body`, crée `new Client(...)`, `await client.save()`, renvoie le
    document ;
  - `GET /get_clients` : `await Client.find({})`, renvoie le tableau
    `clients` (commentaire « Corrigé : `clients` au lieu de `client` ») ;
  - `PUT /client/:id` : `Client.findByIdAndUpdate(id, { solde }, { new: true })`,
    renvoie le document mis à jour ;
  - `DELETE /client/:id` : `Client.findByIdAndDelete(id)`, renvoie le document ;
  - `PUT /client/versement/:numcompte` : `Client.findOne({ numcompte })` ; si
    trouvé, `amount_to_update = parseInt(client.solde) + parseInt(solde)`,
    `findOneAndUpdate`, réponse `{ message: 'Versement sur le compte ' +
    numcompte + ' effectué avec succès' }` ; sinon `{ message: "Ce client
    n'existe pas" }` ;
  - toutes les routes journalisent l’erreur et renvoient
    `res.status(500).send(error)`. Fichier :
    [`../configs/routes.js`](../configs/routes.js).
- **`server_mongo.js` (p. 8, E.4)** : requires `express`, `body-parser`,
  `./db`, `./routes`, `swagger-ui-express`, `./swagger_output.json` ;
  `app.use(bodyParser.json())` ; `app.use('/', routes)` ;
  `app.use('/doc', swaggerUi.serve, swaggerUi.setup(swaggerFile))` ;
  `app.listen(3500, ...)` avec le message `Server started on port 3500`.
  Bien que le titre E.4 annonce une « version finale avec CORS » et que le
  texte mentionne le middleware `cors()`, la capture ne montre ni
  `require('cors')` ni `app.use(cors())`. Fichier :
  [`../configs/server_mongo.js`](../configs/server_mongo.js).
- **Scripts** : [`../scripts/04-deployer-projet-node.sh`](../scripts/04-deployer-projet-node.sh)
  et [`../scripts/05-generer-swagger-et-lancer.sh`](../scripts/05-generer-swagger-et-lancer.sh) ;
  extrait : [`../logs/02-extrait-code-api-swagger.log`](../logs/02-extrait-code-api-swagger.log).
- **Captures** : pages 5 à 8 (`05-package-json-db-js.png` à
  `08-server-swagger-lancement.png`).

## Fiche 7 — Swagger UI et documentation

- **`swagger.js` (p. 8, F.1)** :
  `const swaggerAutogen = require('swagger-autogen')()` ; objet `doc` avec
  `info.title: 'API Banque'`, `info.description: 'API REST clients avec
  MongoDB/Mongoose'`, `host: '192.168.50.20:3500'`, `schemes: ['http']` ;
  `outputFile = './swagger_output.json'` ;
  `endpointsFiles = ['./server_mongo.js']` ; puis
  `swaggerAutogen(outputFile, endpointsFiles, doc)`. Fichier :
  [`../configs/swagger.js`](../configs/swagger.js).
- **Génération et lancement (p. 8, F.2)** : `node swagger.js` puis
  `sudo node server_mongo.js` ; la capture terminal affiche successivement
  `Server started on port 3500` et `Database connected successfully`.
- **Interface publiée** : `http://192.168.50.20:3500/doc` ; la Figure 1
  montre l’en-tête `API Banque 1.0.0`, le badge `OAS 2.0`, la base URL
  `192.168.50.20:3500/`, la description « API REST clients avec
  MongoDB/Mongoose » et le sélecteur de schéma `HTTP`.
- **Portée** : le fichier `swagger_output.json` est généré à l’exécution et
  n’est pas joint au dépôt ; le `host` est codé en dur sur l’IP de la VM.
- **Captures** : page 8 et figures 1, 2, 4 et 5 (pages 10 à 13).

## Fiche 8 — Tests, résultats et preuves

Le rapport est publié intégralement en 13 rendus de pages (120 dpi,
993 × 1404 px) ; les figures Swagger UI sont en outre extraites en quatre
images agrandies (1400 × 1170 px, captures 14 à 17). Les preuves
d’exécution sont les quatre captures Swagger UI intégrées au PDF et la sortie
terminal de la page 8 ; aucun journal d’exécution séparé n’est joint.

| Élément vérifié | Source dans le rapport | Résultat constaté |
|---|---|---|
| Démarrage du serveur et connexion Mongo | Capture terminal p. 8 | `Server started on port 3500`, `Database connected successfully` |
| POST `/client` (Legos Aicha, compte 1004, solde 700350) | Figures 1 et 2 (p. 10–11) | HTTP 200, document créé `_id: 6a6d9e4438934447b6290214`, `code: 12345`, `numcompte: "1004"`, `solde: 700350`, `__v: 0` ; `Date: Sat, 01 Aug 2026 07:20:36 GMT`, `content-length: 120`, `content-type: application/json; charset=utf-8`, `x-powered-by: Express` |
| PUT `/client/:id` (Dandou, compte 1002, solde 300460) | Figure 4 (p. 12) | HTTP 200 sur `/client/6a6d9acda0b96cbe5ff82786`, document mis à jour avec `solde: 300460` ; `Date: Sat, 01 Aug 2026 07:22:28 GMT`, `content-length: 122` |
| PUT `/client/versement/1003` (montant 5000) | Figure 5 (p. 13) | HTTP 200, `{"message": "Versement sur le compte 1003 effectué avec succès"}` ; `Date: Sat, 01 Aug 2026 07:23:37 GMT`, `content-length: 65` |
| `curl GET /get_clients` et POST `/client` | Texte p. 9, G.3 | JSON imprimé : `N Philippe` (compte 1001, solde 1000000) et `Dandou Jenovi` (compte 1002, solde 105000, `_id: 6a6d9acda0b96cbe5ff82786`) |
| Scénario G.2 | Tableau p. 9 | Six étapes numérotées 15 à 20 : GET initial, POST, GET de confirmation, PUT, versement, DELETE |
| DELETE `/client/:id` | Bas de la Figure 4 | Seul le formulaire est visible ; aucune réponse HTTP n’est montrée |
| GET `/get_clients` dans Swagger | Bas de la Figure 2 | Requête préparée (`http://192.168.50.20:3500/get_clients`), réponse non visible |
| Figure 3 | — | **Absente** : la numérotation passe de la Figure 2 à la Figure 4 |

**Niveau de preuve** : les trois réponses HTTP 200 visibles (création,
mise à jour par `_id`, versement) sont des captures réelles horodatées du
1er août 2026, avec les en-têtes Express et les documents renvoyés. En
revanche, la suppression et la lecture complète dans Swagger ne sont pas
illustrées par une réponse, et la Figure 3 manque. Les journaux de `logs/`
sont des extraits de synthèse du rapport, pas des journaux horodatés séparés.
Le rapport ne fournit aucune durée globale ; l’écart entre la première et la
dernière capture est de 3 min 01 s (07:20:36 → 07:23:37 GMT).

## Fiche 9 — Sécurité, limites et problèmes

- **Sécurité et robustesse du code** : API servie en HTTP clair sur le port
  3500, sans authentification ni autorisation ; aucune validation des champs,
  aucun `required`/`unique` dans le schéma Mongoose ; `numcompte` n’est pas
  unique et le versement s’appuie sur `findOne` ; les erreurs renvoient
  l’objet `error` complet au client ; `findByIdAndUpdate` et
  `findByIdAndDelete` peuvent renvoyer `null` avec un code 200 ; MongoDB
  écoute en local sans authentification décrite ; le rapport lance le serveur
  avec `sudo`.
- **Limites de documentation** : procédure d’installation de Node.js absente,
  version npm non montrée, aucun fichier Netplan ni règle de pare-feu, `host`
  Swagger figé sur `192.168.50.20:3500`, fichier `swagger_output.json` non
  joint, aucune durée globale, aucun test automatisé.

| Problème / écart | Détail dans le rapport | Précautions |
|---|---|---|
| CORS annoncé, absent des captures | D.2 ajoute `cors` ; E.4 s’intitule « version finale avec CORS » et mentionne `cors()` ; or `package.json` (p. 5) ne contient pas `cors` et `server_mongo.js` (p. 8) ne l’importe ni ne l’utilise | Ajouter réellement `require('cors')` et `app.use(cors())` si nécessaire, ou corriger le texte ; le code publié reproduit la capture et signale l’écart |
| Figure 3 manquante | Figures numérotées 1, 2, 4, 5 | Renuméroter ou fournir la capture manquante |
| DELETE non prouvé | Étape 20 affirmée ; Figure 4 ne montre que le formulaire DELETE ; conclusion « tous les endpoints répondant correctement » | Joindre la réponse HTTP du DELETE ou nuancer la conclusion |
| GET Swagger incomplet | Figure 2 s’arrête au début de la requête GET ; seule la sortie curl montre les documents | Ajouter la capture de réponse GET |
| Erreurs 500 détaillées | `res.status(500).send(error)` sur les cinq routes | Renvoyer un message générique et journaliser côté serveur |
| Pas de validation / unicité | Schéma sans `required`, `unique`, ni contrôle de format ; `POST /client` accepte des doublons de compte | Ajouter validations, index unique et contrôles d’existence |
| Pas de 404 | `findByIdAndUpdate`/`findByIdAndDelete` renvoient `null` en HTTP 200 si l’identifiant est inconnu | Tester le résultat et renvoyer 404 |
| Absence d’authentification | API HTTP ouverte, MongoDB local sans auth décrite, serveur lancé avec `sudo` | Isoler en laboratoire ; en production HTTPS, auth, rôles MongoDB, service non privilégié |
| `host` Swagger codé en dur | `host: '192.168.50.20:3500'` dans `swagger.js` | Utiliser une variable d’environnement |
| Node.js non documenté | Seules les commandes `node -v` et `npm -v` figurent | Documenter l’installation de Node 20 et la version npm |
| Réseau non documenté | IP statique `.20` et NAT/Bridged évoqués, aucun Netplan ni pare-feu | Fournir Netplan et règle 3500/TCP |
| Numérotation et coquilles | Scénario numéroté 15–20 ; phrase incomplète « ce document les captures d’écran » ; message de succès tronqué à droite p. 7 | Corriger le texte ; message complet repris depuis la Figure 5 |
| Ancienne fiche | S’appuyait sur un support de 57 pages d’un autre auteur et sur des affirmations du portfolio (MySQL2, JWT, déploiement) hors de ce rapport TP3 | Remplacée par la fiche fondée sur le rapport de 13 pages |

## Fiche 10 — Traçabilité

- **Document de référence** : `Rapport_detaille_TP3_DANDOU_Jenovi_M1.pdf`,
  13 pages, 1 147 550 octets, SHA-256
  `680bf77a7c09aa06911b4d8436b6410dcabe2e577d1b82369a5021e06b80be1e`,
  PDF 1.7, A4, créé et modifié le 1er août 2026 à 09:00:07 WAT avec
  ONLYOFFICE 9.3.1.8, auteur « Un-named » ; copie publiée dans
  [`../document/Rapport_detaille_TP3_DANDOU_Jenovi_M1.pdf`](../document/Rapport_detaille_TP3_DANDOU_Jenovi_M1.pdf).
- **Structure du rapport** : page de garde (p. 1) ; introduction, objectifs,
  versions, architecture (p. 2) ; VM et installation de MongoDB (p. 2–4) ;
  prise en main `mongosh` (p. 4) ; projet Node.js et `package.json` (p. 4–5) ;
  `db.js`, `client.js`, `routes.js`, `server_mongo.js`, `swagger.js`
  (p. 5–8) ; génération et lancement (p. 8) ; endpoints, scénario et `curl`
  (p. 9) ; Figures 1, 2, 4 et 5 (p. 10–13) ; conclusion (p. 13).
- **Captures** : 13 rendus de pages entières du PDF à 120 dpi
  (993 × 1404 px), nommés `01-couverture.png` à
  `13-figure5-versement-conclusion.png` ; 4 extraits agrandis des figures
  Swagger UI (1400 × 1170 px), nommés
  `14-extrait-figure1-ajout-client.png` à
  `17-extrait-figure5-versement.png`, découpés depuis un rendu 240 dpi des
  pages 10 à 13. L’absence de Figure 3 est signalée.
- **Configurations** (7 fichiers dans `configs/`) : `package.json`, `db.js`,
  `client.js`, `routes.js`, `server_mongo.js`, `swagger.js`,
  `mongodb-org-7.0.list`. Le code reproduit les captures nano ; les écarts
  CORS et le message tronqué sont signalés en commentaire dans les fichiers.
  Les cinq fichiers JavaScript passent `node --check` et `package.json` est un
  JSON valide.
- **Scripts** (6 fichiers dans `scripts/`, syntaxe vérifiée par `bash -n`) :
  `01-preparer-vm-ubuntu.sh`, `02-installer-mongodb-7.sh`,
  `03-initialiser-base-mongosh.sh`, `04-deployer-projet-node.sh`,
  `05-generer-swagger-et-lancer.sh`, `06-tester-api-curl.sh` ; aucun secret
  ni chemin local.
- **Journaux** (3 fichiers dans `logs/`, 4,6 à 5,1 Ko) :
  `01-extrait-vm-mongodb-mongosh.log`,
  `02-extrait-code-api-swagger.log`, `03-extrait-tests-resultats.log` ;
  extraits de synthèse clairement libellés, pas des journaux d’exécution
  horodatés. L’ancien `logs/00-source.txt` a été supprimé.
- **Schéma** : `schemas/architecture.svg` (écrit pour la fiche) rendu en PNG
  1440 × 1000 via Chromium headless.
- **Ancienne version** : la fiche publiée le 22 décembre 2026 citait un
  support « Architecture SOA et API REST » de 57 pages (Philippe Nguemtchueng)
  et des éléments du portfolio (MySQL2, JWT, déploiement) sans rapport avec le
  présent TP3, ainsi que des chemins locaux. Elle est remplacée par cette
  fiche fondée sur le rapport de 13 pages de DANDOU Jenovi.
