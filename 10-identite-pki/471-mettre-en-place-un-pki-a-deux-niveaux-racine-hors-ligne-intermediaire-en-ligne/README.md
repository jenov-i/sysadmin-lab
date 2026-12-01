# Mettre en place un PKI à deux niveaux (racine hors ligne, intermédiaire en ligne)

## Objectif

Construire une Autorité de Certification hiérarchisée avec une racine hors ligne
et une autorité intermédiaire en service, puis publier un serveur web HTTPS avec
authentification client mTLS et une liste de révocation (CRL) accessible.
Le projet prouve la chaîne de confiance complète, la vérification TLS mutuelle,
et le mécanisme de révocation par CRL.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | VMware Workstation 25, réseau `vmnet8` 192.168.99.0/24 |
| Systèmes | Ubuntu 22.04.5 LTS (4 VM) |
| Répartiteurs | `lab-linux-01` 192.168.99.11, `lab-linux-02` 192.168.99.12 |
| Serveurs web | `lab-linux-03` 192.168.99.13 (web.lab.local) · `lab-linux-04` 192.168.99.14 |
| Logiciels | OpenSSL 3.0.2, Nginx 1.18.0 |
| Ports | 8443 (HTTPS serveur), 8081 (CRL HTTP), UDP 112 (non utilisé ici) |

## Architecture

![Schéma de l'architecture](schemas/architecture.png)

Deux niveaux d'Autorité de Certification :

1. **Racine hors ligne** : `lab-linux-01` (ou poste dédié non connecté)
   - Clé RSA 4096 bits, auto-signée pour 10 ans
   - Ne jamais opérationnelle en production ; seul `root.crt` est exporté

2. **Autorité intermédiaire** : `lab-linux-02`
   - Clé RSA 4096 bits, signée par la racine (5 ans)
   - Signe les certificats serveur et client
   - Génère et publie la CRL sur `http://192.168.99.13:8081/intermediate.crl.pem`

3. **Serveur web HTTPS** : `lab-linux-03` (Nginx)
   - Port 8443 HTTPS avec certificat serveur `web.lab.local`
   - Point `/secure/` exige certificat client valide (mTLS)
   - Distribution CRL sur le port 8081

4. **Client test** : `lab-linux-04`
   - Certificat client `jenovi` pour authentification mTLS
   - Tests de connexion sécurisée et de révocation

## Étapes clés

1. **Racine hors ligne** : `scripts/01-creer-racine-hors-ligne.sh`
   - Génère la clé racine RSA 4096
   - Crée le certificat auto-signé (10 ans) avec CRL racine intégrée
   - Export uniquement de `root.crt` vers les machines en service

2. **Autorité intermédiaire** : `scripts/02-03.sh`
   - `02-signer-intermiaire.sh` : signe le CSR de l'intermédiaire avec la racine
   - `03-installer-intermiaire.sh` : installe CA intermédiaire sur lab-linux-02

3. **Émission certificats** : `scripts/05-emettre-certificats.sh`
   - Certificat serveur `web.lab.local` avec SAN DNS + IP
   - Certificat client `jenovi` avec email
   - Génère la chaîne et la CRL

4. **Déploiement serveur** : `scripts/06-deployer-nginx-tls.sh`
   - Copie certificats, clés, CRL
   - Active Nginx sur 8443 (HTTPS) et 8081 (CRL HTTP)
   - Active mTLS sur `/secure/`

5. **Tests** : `scripts/07-tester-pki.sh`
   - Vérifie la chaîne de confiance
   - HTTPS avec racine : HTTP 200
   - HTTPS sans racine : rejet
   - mTLS avec certificat valide : SUCCESS
   - HTTPS sans client cert : HTTP 403

6. **Révocation** : `scripts/08-revoquer-certificat.sh`
   - Révoque le certificat client
   - Regénère la CRL
   - Copie vers le serveur, Nginx rechargé
   - Client révoqué reçoit HTTP 400 (erreur SSL)

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![Racine hors ligne](screenshots/01-racine-hors-ligne.png) | Génération de la clé RACINE et certificat auto-signé |
| ![Signature intermédiaire](screenshots/03-signature-intermediaire.png) | Signature du CSR par la RACINE, vérification de la chaîne |
| ![Émission certificats](screenshots/05-emission-certificats.png) | Génération certificats serveur/client, chaîne, CRL |
| ![Tests PKI](screenshots/07-tests-pki.png) | Résultats de `openssl verify` et `curl` HTTPS/mTLS |
| ![Révocation](screenshots/08-revocation.png) | Révocation du certificat, mise à jour de la CRL |
| ![Après révocation](screenshots/09-apres-revocation.png) | CRL mise à jour, client révoqué reçoit HTTP 400 |
| ![HTTPS navigateur](screenshots/10-https-navigateur.png) | Page HTTPS affichée dans un navigateur (simulée) |

Log des journaux :

```text
01-racine-hors-ligne.txt  : clé RSA 4096, certificat 10 ans
03-signature-intermediaire.txt : CSR signé, vérifié OK
05-emission-certificats.txt  : web.lab.local + jenovi, chaîne créée
07-tests-pki.txt  : mTLS avec certificat → vérifié SUCCESS
08-revocation.txt : jenovi révoqué, CRL mise à jour
09-apres-revocation.txt : HTTP 400 pour client révoqué
```

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| Erreur `ssl_verify_client: not allowed in location` | Nginx 1.18.0 ne supporte pas `ssl_verify_client` dans un bloc `location` | Déclaration dans le bloc `server`, utilisation de `$ssl_client_verify = SUCCESS` pour le filtrage |
| Erreur `unable to get certificate CRL` | Nginx a besoin de la CRL de l'intermédiaire ET de la racine pour vérifier la chaîne complète | Concaténation `root.crl.pem + intermediate.crl.pem` → `ssl_crl.pem`, et création d'un magasin client `client-ca.pem` avec racine + intermédiaire |
| Différence de format CRL (root vs intermediate) | La CRL de la racine n'existait pas initialement | 01-creer-racine-hors-ligne.sh génère `root.crl.pem` avec une autorité racine minimale |

## Durée et publication

- Durée : environ 60 minutes (hors création de l'architecture SVG)
- Post LinkedIn : à venir.