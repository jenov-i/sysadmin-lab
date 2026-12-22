# Rapport d’audit — API REST Node.js / MongoDB documentée avec Swagger

Projet `21-12` · *Projets personnels & académiques* · 22 décembre 2026

## Fiche 1 — Contexte et besoin

Construire et documenter une API REST avec Node.js et Express : CRUD avec MySQL2 (TP1), documentation Swagger (TP2), passage à MongoDB avec Mongoose (TP3), authentification JWT et tests des endpoints, puis déploiement sur une machine Ubuntu. La fiche reprend la description du portfolio et s’appuie sur le support de cours/TP « Architecture SOA et API REST » (57 pages).

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Portfolio | Node.js, Express, MongoDB, Mongoose, Swagger, VM |
| Support | Rapport « Architecture SOA et API REST » (57 pages), présenté par Philippe Nguemtchueng, École Centrale, sous la supervision du Pr. Samuel Ouya |
| Serveur | Ubuntu 22 (machine physique selon le rapport), Node.js 20+ |
| Étapes | TP1 API REST Node.js + MySQL2 ; TP2 Swagger ; TP3 MongoDB + Mongoose ; JWT ; déploiement |
| Répertoire associé | `MASTER 1/1er SEMESTRE/Architecture SOA et web services/tpSOA` |

## Fiche 3 — Prérequis

- Node.js 20+ et npm ; MySQL2 pour le TP1 ; MongoDB et Mongoose pour le TP3 ; Swagger pour la documentation.
- Environnement Ubuntu 22 pour le déploiement ; accès réseau entre client et API.
- Client HTTP (curl/Postman) pour tester les endpoints.

## Fiche 4 — Architecture et flux

```
Client HTTP (curl, Postman, navigateur)
   │ JSON / HTTPS
   ▼
API REST Node.js + Express
 ├── routes / contrôleurs / validation des données
 ├── authentification JWT (TP dédié)
 ├── documentation Swagger (/api-docs)
 └── accès données
      ├── MySQL2 (TP1)
      └── MongoDB + Mongoose (TP3)
Déploiement : Ubuntu 22, service Node, accès réseau contrôlé
```

## Fiche 5 — Étapes clés

1. **Cadre SOA et REST** — monolithique, SOA, microservices, définitions d’API, normes REST, méthodes HTTP et formats de données.
2. **TP1 — API Node.js/MySQL** — initialisation du projet npm, Express, MySQL2, routes CRUD et validation des champs.
3. **TP2 — Swagger** — rédaction de la documentation OpenAPI et exposition de l’interface Swagger.
4. **TP3 — MongoDB/Mongoose** — installation de MongoDB, modèles Mongoose, CRUD et gestion des erreurs.
5. **Authentification** — utilisation de JWT avec Node.js pour protéger les routes.
6. **Tests** — appels des endpoints, gestion des erreurs et vérification de la documentation.
7. **Déploiement** — mise en service sur Ubuntu 22, configuration réseau et débogage des accès depuis un client externe.

## Fiche 6 — Résultats et preuves

Le rapport (57 pages) documente les TP successifs (API REST Node.js/MySQL2, Swagger, API Node.js/MongoDB/Mongoose, JWT) avec extraits de code et résultats. Le portfolio indique une API déployée et documentée, consommable depuis un client externe, avec tests des endpoints et gestion des erreurs. **Réserve de traçabilité** : le rapport est un support de cours/TP présenté par un autre auteur (Philippe Nguemtchueng) ; la fiche ne lui attribue pas le projet portfolio et n’invente aucune mesure.

## Fiche 7 — Sécurité et données sensibles

Validation des données, authentification JWT, gestion des erreurs sans fuite de détails, secrets de configuration (URI MongoDB, clé JWT) à conserver hors dépôt. Aucun secret ni identifiant d’exemple n’est publié dans cette fiche.

## Fiche 8 — Problèmes rencontrés

- **Connexion MongoDB** — chaîne de connexion, service MongoDB et modèles Mongoose à vérifier.
- **Validation** — contrôle des champs obligatoires et des types avant insertion.
- **Accès réseau** — port d’écoute, CORS et pare-feu lors du déploiement sur la VM/le serveur.
- **Erreurs** — réponses HTTP 400/500 structurées et journalisation des erreurs.

## Fiche 9 — Limites

- Le rapport source est un support de cours/TP d’un autre auteur ; provenance à garder en tête.
- Pas de captures ni de journaux d’exécution du portfolio joints.
- Périmètre TP : CRUD, Swagger, Mongoose, JWT ; pas de haute disponibilité.

## Fiche 10 — Traçabilité

- `/home/jenos/Documents/MASTER 1/1er SEMESTRE/Architecture SOA et web services/TP AOS et API_NodeJS.pdf` — taille 1772087 octets, SHA-256 `ca7b7f2e50de52ba60dbf283a9ed2fccb34ef5421e04e5c4025b64178cc1c44c`, 57 pages, document daté Thu Jul 18 17:51:52 2024 WAT.
- Complément : /home/jenos/Documents/MASTER 1/1er SEMESTRE/Architecture SOA et web services/tpSOA

Journal de provenance : [`../logs/00-source.txt`](../logs/00-source.txt).
Aucun journal d’exécution original n’est joint ; cette fiche distingue les faits
documentés des résultats attendus et ne publie aucun secret.
