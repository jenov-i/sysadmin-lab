# Rapport d’audit — OWASP Juice Shop 20.5.0

Cible : `bkimminich/juice-shop:latest`, version applicative **20.5.0**,
digest `sha256:bf5cb00387fe…`, exécutée dans un conteneur Docker sur la VM
Debian 13.2 `srv-juice`.

Périmètre : l’application HTTP sur `127.0.0.1:3000`, ses API REST et son
répertoire statique `/ftp/`. Aucune autre cible, aucun service externe.
L’application est volontairement vulnérable : les constats ci-dessous sont
attendus, mais chacun est **reproduit et mesuré** dans ce laboratoire.

Méthode : reconnaissance HTTP, lecture des échanges, requêtes `curl`
reproductibles, vérification des réponses, preuve navigateur pour le XSS.
Chaque fiche renvoie au journal brut et, quand il existe, à la capture.

## Synthèse

| # | Constat | Gravité | Preuve |
|---|---|---|---|
| F1 | Contournement d’authentification par injection SQL | Critique | [journal](../logs/05-injection-sql.txt), [capture](../screenshots/02-injection-sql.png) |
| F2 | Extraction de la table `Users` par `UNION SELECT` | Critique | [journal](../logs/05-injection-sql.txt), [capture](../screenshots/02-injection-sql.png) |
| F3 | Mot de passe administrateur faible (`admin123`) | Critique | [journal](../logs/08-comptes-faibles.txt), [capture](../screenshots/05-comptes-faibles.png) |
| F4 | XSS dans la recherche, exécuté dans Chromium | Élevé | [journal](../logs/10-xss-entetes.txt), [capture](../screenshots/07-xss-entetes.png), [preuve visuelle](../screenshots/08-xss-navigateur.png) |
| F5 | Contrôle d’accès horizontal sur les paniers | Élevé | [journal](../logs/06-controle-acces.txt), [capture](../screenshots/03-panier-idor.png) |
| F6 | Fichiers sensibles exposés sous `/ftp/` | Élevé | [journal](../logs/07-fichiers-exposes.txt), [capture](../screenshots/04-fichiers-exposes.png) |
| F7 | Énumération des comptes par la question secrète | Élevé | [journal](../logs/08-comptes-faibles.txt), [capture](../screenshots/05-comptes-faibles.png) |
| F8 | Aucune limitation des tentatives de connexion | Moyen | [journal](../logs/09-logique-metier.txt), [capture](../screenshots/06-sans-limite-quantite.png) |
| F9 | Quantité négative acceptée dans le panier | Moyen | [journal](../logs/09-logique-metier.txt), [capture](../screenshots/06-sans-limite-quantite.png) |
| F10 | En-têtes de sécurité absents et versions divulguées | Moyen | [journal](../logs/10-xss-entetes.txt), [capture](../screenshots/07-xss-entetes.png) |

Les captures et les journaux viennent de passages successifs : les numéros de
panier et les compteurs de comptes peuvent donc varier d’un fichier à l’autre.
La procédure, les requêtes et les conclusions sont identiques.

---

## F1 — Contournement d’authentification par injection SQL

**Gravité : critique.** **Endpoint :** `POST /rest/user/login`.

Requête envoyée :

```http
POST /rest/user/login HTTP/1.1
Content-Type: application/json

{"email":"' OR 1=1--","password":"x"}
```

Réponse observée : `HTTP 200`, un JWT signé est délivré. Le jeton décodé porte
`id: 1`, `email: admin@juice-sh.op`, `role: admin`.

Le champ `email` est concaténé dans la requête de connexion. La condition
`' OR 1=1--` neutralise la vérification du mot de passe et retourne le premier
utilisateur, l’administrateur.

**Impact :** prise de contrôle complète de l’application avec le rôle admin,
sans connaître aucun mot de passe.

**Recommandation :** requêtes paramétrées (requêtes préparées) pour toutes les
recherches d’utilisateur ; validation stricte du format de l’adresse e-mail ;
ne jamais construire de SQL par concaténation.

---

## F2 — Extraction de la table `Users` par `UNION SELECT`

**Gravité : critique.** **Endpoint :** `GET /rest/products/search?q=`.

Requête :

```http
GET /rest/products/search?q=a'))%20UNION%20SELECT%20id,email,password,4,5,6,7,8,9,10%20FROM%20Users--
```

La recherche renvoie normalement des produits. La charge utile ferme la
parenthèse de la requête, ajoute une seconde requête `UNION` sur dix colonnes
et commente la fin. Les colonnes 2 et 3 sont affichées dans les champs `name`
et `description` de la réponse JSON.

Réponse observée : `HTTP 200`, **35 lignes** renvoyées. Les premières :

```text
admin@juice-sh.op          0192023a7bbd7325…
jim@juice-sh.op            e541ca7ecf72b8d1…
bender@juice-sh.op         0c36e517e3fa95aa…
bjoern.kimminich@gmail.com 6edd9d726cbdc873…
ciso@juice-sh.op           861917d5fa5f1172…
```

Les mots de passe sont stockés en MD5 non salé. Le hash de l’administrateur
correspond à `md5("admin123")`, retrouvé hors ligne sans force brute.

**Impact :** fuite de tous les comptes, e-mails et empreintes de mots de passe ;
cracking hors ligne immédiat pour les mots de passe faibles.

**Recommandation :** requêtes préparées ; hachage adaptatif (Argon2id, bcrypt,
scrypt) avec sel ; ne jamais exposer d’erreur SQL détaillée ; limiter les
colonnes retournées par l’API de recherche.

---

## F3 — Mot de passe administrateur faible

**Gravité : critique.** **Endpoint :** `POST /rest/user/login`.

Identifiants testés : `admin@juice-sh.op` / `admin123`.

Réponse : `HTTP 200`, JWT avec `role: admin`, `id: 1`. Le hash présent dans le
jeton est `0192023a7bbd7325…`, identique à `md5("admin123")`.

Le mot de passe est trivial, présent dans toutes les listes de mots de passe
courants. Il n’y a ni politique de complexité, ni changement forcé, ni
verrouillage.

**Impact :** accès administrateur direct, sans exploitation technique.

**Recommandation :** mot de passe initial aléatoire et changement obligatoire ;
MFA pour les comptes privilégiés ; détection des mots de passe compromis ;
verrouillage progressif.

---

## F4 — XSS dans la recherche, exécuté dans Chromium

**Gravité : élevé.** **Endpoint :** `/#/search?q=`.

Charge utile testée :

```html
<iframe src="javascript:parent.document.title='XSS-PROUVE'">
```

La recherche Angular écrit la valeur dans le DOM sans assainissement. Le
navigateur crée une iframe dont l’URL `javascript:` s’exécute dans le contexte
de la page.

Preuve : après chargement dans Chromium headless piloté par chromedriver,
`document.title` vaut **`XSS-PROUVE`** et le DOM contient **1 iframe** injectée.
La capture [08-xss-navigateur.png](../screenshots/08-xss-navigateur.png) montre
la variante `document.write` avec le texte **XSS-PROUVE** affiché dans la page.

**Impact :** exécution de script arbitraire dans le navigateur de la victime ;
vol de jeton, actions au nom de l’utilisateur, hameçonnage dans l’application.

**Recommandation :** échapper les sorties, utiliser les protections natives
d’Angular sans `bypassSecurityTrust`, interdire les URL `javascript:` dans les
iframes, ajouter une CSP stricte.

---

## F5 — Contrôle d’accès horizontal sur les paniers

**Gravité : élevé.** **Endpoints :** `GET /rest/basket/:id`,
`PUT /api/BasketItems/:id`.

Deux comptes sont créés par le script. L’utilisateur D remplit son panier.
Avec le jeton de C et l’identifiant du panier de D, la lecture réussit :

```http
GET /rest/basket/11
Authorization: Bearer <jeton de C>

HTTP 200 · panier 11 · propriétaire UserId 31
article : Raspberry Juice (1000ml) × 2
```

Puis C modifie l’article de D :

```http
PUT /api/BasketItems/13
Authorization: Bearer <jeton de C>

{"quantity":3}

HTTP 200 · quantité 3 · panier 11
```

Aucune vérification ne relie le panier ou l’article au propriétaire du jeton.
L’identifiant est un simple entier incrémental.

**Impact :** lecture et modification des paniers d’autres clients ; atteinte à
la vie privée, préparation de commandes frauduleuses.

**Recommandation :** vérifier systématiquement `Basket.UserId = token.user.id`
côté serveur ; utiliser des identifiants non devinables ; refuser par défaut.

---

## F6 — Fichiers sensibles exposés sous `/ftp/`

**Gravité : élevé.** **Endpoints :** `GET /ftp/…`.

`robots.txt` indique `/ftp` :

```text
User-agent: *
Disallow: /ftp
```

Le répertoire est malgré tout listable et les fichiers sont téléchargeables :

| Fichier | Réponse | Contenu |
|---|---|---|
| `acquisitions.md` | `200`, 909 octets | document « confidential » sur des acquisitions |
| `incident-support.kdbx` | `200`, 3 246 octets | base KeePass 2.x, signature `03d9a29a67fb4bb5` |
| `package.json.bak` | `403` en direct | bloqué par extension |
| `package.json.bak%2500.md` | `200` | contournement par octet nul, version `6.2.0-SNAPSHOT` |

Le document confidentiel commence par :

```text
# Planned Acquisitions
> This document is confidential! Do not distribute!
```

**Impact :** fuite d’informations stratégiques, d’un coffre de mots de passe et
d’un fichier de sauvegarde de l’application ; base pour d’autres attaques.

**Recommandation :** sortir ces fichiers de la racine web ; supprimer le
listing ; bloquer les extensions de sauvegarde et les octets nuls ; servir les
téléchargements depuis un stockage dédié avec contrôle d’accès.

---

## F7 — Énumération des comptes par la question secrète

**Gravité : élevé.** **Endpoint :** `GET /rest/user/security-question?email=`.

Deux réponses comparées :

```text
admin@juice-sh.op  → HTTP 200  {"question":{"id":2,"question":"Mother's maiden name?"…}}
absent@juice-sh.op → HTTP 200  {}
```

Le statut HTTP est identique, mais le corps diffère : un compte existant renvoie
une question, un compte inconnu renvoie un objet vide. Un script peut donc
énumérer les adresses valides sans être bloqué.

**Impact :** constitution d’une liste de comptes valides pour l’hameçonnage,
le bourrage d’identifiants ou l’exploitation des questions secrètes.

**Recommandation :** réponse générique et identique dans tous les cas ; limiter
le débit ; ne pas exposer la question avant une première authentification ;
supprimer les questions secrètes au profit d’un second facteur.

---

## F8 — Aucune limitation des tentatives de connexion

**Gravité : moyen.** **Endpoint :** `POST /rest/user/login`.

Vingt tentatives avec un mauvais mot de passe sur un compte existant :

```text
20 × HTTP 401 en 1 seconde
limitation : aucune (ni 429, ni verrouillage)
```

Une connexion valide juste après réussit (`HTTP 200`) : le compte n’est ni
verrouillé ni ralenti. Aucun en-tête `Retry-After`, aucun CAPTCHA, aucune
journalisation visible côté client.

**Impact :** force brute et bourrage d’identifiants à grande vitesse ; le mot de
passe `admin123` de F3 tombe en quelques essais.

**Recommandation :** limitation par compte et par IP, retard progressif,
verrouillage temporaire, CAPTCHA adaptatif, surveillance des échecs.

---

## F9 — Quantité négative acceptée dans le panier

**Gravité : moyen.** **Endpoint :** `POST /api/BasketItems`.

Requête :

```http
POST /api/BasketItems
Authorization: Bearer <jeton>
Content-Type: application/json

{"ProductId":1,"BasketId":15,"quantity":-5}
```

Réponse : `HTTP 200`, article enregistré avec `quantity: -5`. Le panier affiche
`Apple Juice (1000ml) × -5 — prix 1.99 €`, soit un total négatif.

**Impact :** création d’un avoir artificiel si la commande accepte ce panier ;
contournement du modèle économique, incohérences de stock et de facturation.

**Recommandation :** valider la quantité côté serveur (`entier > 0`, borne
haute), recalculer le total à partir du prix serveur, refuser tout panier dont
le total est négatif.

---

## F10 — En-têtes de sécurité absents et versions divulguées

**Gravité : moyen.** **Endpoints :** `/`, `/rest/admin/application-version`,
page d’erreur.

En-têtes observés sur la page d’accueil :

```text
content-security-policy     absent
strict-transport-security   absent
referrer-policy             absent
permissions-policy          présent
x-content-type-options      présent
x-frame-options             présent
```

Versions divulguées :

```text
GET /rest/admin/application-version  → {"version":"20.5.0"}
page d’erreur SQL                   → OWASP Juice Shop (Express ^4.22.1)
```

L’absence de CSP facilite l’exploitation du XSS de F4. L’absence de HSTS
n’est pas exploitable en HTTP local, mais le serait en production. Les versions
précises permettent de cibler des CVE connues.

**Impact :** défense en profondeur réduite, fingerprinting de la pile, aide à la
sélection d’exploits.

**Recommandation :** CSP stricte, HSTS en HTTPS, `Referrer-Policy`,
`Permissions-Policy` complète ; masquer les versions et les traces d’erreur en
production ; désactiver l’endpoint de version ou le réserver aux administrateurs.

---

## Priorisation

1. **F1, F2, F3** : accès administrateur et fuite de toute la base. À corriger
   avant toute exposition, même de test.
2. **F4, F5, F6, F7** : exécution de script, atteinte aux paniers, fuite de
   fichiers et énumération. Correction à court terme.
3. **F8, F9, F10** : durcissement et logique métier. Correction à moyen terme,
   avec les mesures de détection associées.

## Limites du rapport

- Application **intentionnellement vulnérable** : les constats sont connus des
  auteurs et ne représentent pas une découverte sur un système réel.
- Pas de test de charge, pas de test mobile, pas de revue de code source.
- Pas de WAF, ni de SIEM, ni de sondes de détection : le volet « détection »
  n’est pas évalué.
- Les identifiants, comptes et paniers créés sont des données de laboratoire,
  détruits avec le conteneur.
