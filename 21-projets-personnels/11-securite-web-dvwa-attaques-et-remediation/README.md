# Sécurité web : attaques et remédiation avec DVWA et OWASP ZAP

## Objectif

Installer DVWA (Damn Vulnerable Web Application) sur une VM Ubuntu server LAMP isolée, puis reproduire cinq attaques web — injecton SQL (Low), injection SQL avancée avec OWASP ZAP (Medium), CSRF Low, contournement du jeton CSRF Medium et contournement de CSP — afin de comprendre les causes racines et documenter les remédiations.

## Environnement

| Élément | Détail |
|---|---|
| Cadre | Guide pratique « Sécurité des protocoles web » (11 pages), niveau M1 Systèmes et Réseaux |
| Système | Ubuntu Server + Apache2 + MySQL + PHP (pile LAMP) |
| Cible | DVWA (dépôt `github.com/digininja/DVWA`) |
| Outils | OWASP ZAP, navigateur web et son onglet Réseau |
| Attaques | SQL Injection (Low), SQL Injection (Medium, ZAP), CSRF (Low), CSRF (Medium), CSP Bypass (Low/Medium) |
| Isolation | VM de laboratoire isolée, aucune exposition sur Internet |

## Architecture

```
Poste d’attaque (navigateur + OWASP ZAP)
   │ HTTP
   ▼
VM Ubuntu isolée — Apache2 + PHP + MySQL
   ├── /var/www/html/DVWA (code PHP, configuration)
   ├── base MySQL dédiée `dvwa`
   └── niveaux de sécurité Low / Medium / High / Impossible
Remédiation : requêtes préparées, jetons CSRF, contrôle ancien mot de passe,
CSP stricte avec nonces aléatoires, validation côté serveur
```

## Étapes clés

1. **Pile LAMP** — mise à jour d’Ubuntu et installation d’Apache2, MySQL et PHP avec les extensions requises.
2. **Base de données** — sécurisation de MySQL, création d’une base `dvwa` et d’un utilisateur dédié.
3. **Installation DVWA** — clonage du dépôt, copie de `config.inc.php.dist` vers `config.inc.php`, adaptation de la configuration.
4. **Paramètres PHP** — correction des directives PHP requises par DVWA, premier accès et initialisation des tables.
5. **Attaque 1 — SQLi Low** — extraction de données et de structure via une requête non préparée.
6. **Attaque 2 — SQLi Medium via ZAP** — interception et modification de la requête HTTP avec OWASP ZAP pour contourner la restriction d’interface.
7. **Attaque 3 — CSRF Low** — changement de mot de passe à distance via un lien piégé sans jeton anti-CSRF.
8. **Attaque 4 — CSRF Medium** — contournement du jeton CSRF lorsqu’il est observable/extractible.
9. **Attaque 5 — CSP Bypass** — chargement d’un script externe en Low, puis analyse du nonce en Medium et de sa prévisibilité.

## Résultat prouvé

Le guide (11 pages) décrit l’installation complète et les cinq scénarios avec étapes, résultats attendus, causes racines et bonnes pratiques de remédiation (requêtes préparées, jeton CSRF unique et aléatoire, vérification de l’ancien mot de passe, CSP stricte avec nonces aléatoires, validation serveur). Le portfolio indique que les scénarios ont été reproduits et les remédiations documentées. **Réserve** : le guide présente les résultats attendus ; aucune capture d’exécution n’est jointe à ce dépôt.

Traçabilité détaillée : [rapport/audit.md](rapport/audit.md) et
[logs/00-source.txt](logs/00-source.txt).

## Problèmes rencontrés

- **Configuration PHP** — extensions et directives PHP à ajuster pour que DVWA fonctionne.
- **Base MySQL** — création et droits de l’utilisateur dédié ; ne pas utiliser le compte par défaut.
- **Jeton CSRF observable** — en Medium, le jeton peut être extrait/observé, d’où la nécessité d’un jeton aléatoire à usage unique.
- **Nonce CSP** — un nonce prévisible ou exposé côté client permet de contourner la politique.
- **Validation côté client** — contournable ; la validation doit toujours être refaite côté serveur.

## Durée et publication

Fiche publiée le **22 décembre 2026** dans `sysadmin-lab`, catégorie
*Projets personnels & académiques* (`21-projets-personnels`). Elle reprend le projet
« Sécurité web — attaques et remédiation » de la section « Hors lab » du portfolio. La durée d’exécution n’est pas documentée dans les sources ; aucune durée n’est donc avancée.
