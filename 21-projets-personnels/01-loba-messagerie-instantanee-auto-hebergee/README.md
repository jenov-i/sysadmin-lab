# LOBA — messagerie instantanée et appels audio/vidéo auto-hébergés

## Objectif

Réaliser une application web de messagerie instantanée et d’appels audio/vidéo inspirée de WhatsApp Web : comptes, messages temps réel, conversations privées et de groupe, partage de fichiers, messages vocaux, appels pair-à-pair et persistance des données, le tout auto-hébergé. Le projet a été mené en équipe de quatre étudiants (Jenovi DANDOU, Jeremie ASSASSA, Justice EYOBELE, Steven BOTA).

## Environnement

| Élément | Détail |
|---|---|
| Équipe | Jenovi DANDOU, Jeremie ASSASSA, Justice EYOBELE, Steven BOTA |
| Backend | Node.js 20, Express 5, API REST et HTTPS, Socket.IO 4 (WebSocket, rooms) |
| Média | WebRTC, PeerJS pour la signalisation, serveur TURN Cloudflare Realtime en option |
| Données | PostgreSQL 16 (comptes, sessions, conversations, messages, appels) ; MinIO compatible S3 pour fichiers et vocaux |
| Front-end | HTML, CSS et JavaScript vanilla, sans framework ni étape de build |
| Déploiement | Docker Compose pour PostgreSQL et MinIO ; VM de test `https://192.168.99.11:3000` |
| Dépôt de code | https://github.com/jenov-i/loba |

## Architecture

```
Navigateur (HTML/CSS/JS)
   │ HTTPS + API REST + WebSocket (Socket.IO)
   ▼
Node.js 20 + Express 5 ──► PostgreSQL 16 (6 tables : users, sessions,
   │                         conversations, membres, messages, calls)
   ├── MinIO (bucket privé « loba » : fichiers, vocaux)
   └── PeerJS (signalisation SDP/ICE)
          │
          ▼
WebRTC pair-à-pair entre navigateurs (audio/vidéo, DTLS-SRTP)
   └── relais TURN Cloudflare Realtime si NAT bloquant
```

## Étapes clés

1. **Cadrage** — cahier des charges « Projet 1 — WhatsApp Web » : messages temps réel avec historique et compteur de non-lus, appels audio/vidéo privés et de groupe, partage de fichiers, vocaux.
2. **Architecture** — serveur Node.js/Express en HTTPS, API REST (`routes.js`), temps réel et appels (`sockets.js`), signalisation PeerJS (`peer-server.js`), stockage MinIO (`storage.js`), accès PostgreSQL (`db.js`, `auth.js` avec bcrypt).
3. **Base de données** — schéma relationnel PostgreSQL de six tables avec contraintes et index ; identifiants de comptes, sessions et messages.
4. **Messagerie et fichiers** — événements Socket.IO pour messages, présence et non-lus ; envoi multipart vers MinIO sous clé aléatoire puis message de type fichier ; enregistrement et lecture des messages vocaux.
5. **Appels audio/vidéo** — `getUserMedia`, invitation `call:invite`, sonnerie `call:incoming`, acceptation `call:accept`, échange de signalisation PeerJS puis flux WebRTC direct ; `call:end`/`call:leave` mettent à jour la table `calls`.
6. **Déploiement de test** — instance sur la VM `192.168.99.11:3000`, PostgreSQL et MinIO lancés par Docker Compose ; certificat HTTPS auto-signé à accepter au premier accès.
7. **Tests** — quatre comptes de l’équipe, plusieurs navigateurs et un téléphone, d’abord sur le Wi-Fi puis hors réseau ; test complémentaire avec le relais TURN Cloudflare.

## Résultat prouvé

Le rapport documente des tests réels avec les quatre comptes de l’équipe, plusieurs navigateurs et un téléphone, sur le Wi-Fi puis hors réseau : création de compte, messages temps réel, groupes, partage de fichiers, messages vocaux, appels audio et vidéo et persistance des données fonctionnent. Un test forcé avec Cloudflare Realtime TURN a obtenu des candidats relais et validé un appel vidéo relayé à travers un NAT. L’application tourne sur la VM de test `https://192.168.99.11:3000`.

Traçabilité détaillée : [rapport/audit.md](rapport/audit.md) et
[logs/00-source.txt](logs/00-source.txt).

## Problèmes rencontrés

- **Appels de groupe** — le maillage pair-à-pair devient lourd au-delà de quatre participants ; il faudrait un SFU (LiveKit, mediasoup).
- **Sécurité** — messages stockés en clair dans PostgreSQL, pas de limitation des tentatives de connexion ni de vérification d’e-mail ; les médias restent chiffrés en transit (DTLS-SRTP).
- **Montée en charge** — présence et sockets conservés en mémoire dans un seul serveur Node ; plusieurs instances exigeraient Redis pour Socket.IO et un reverse proxy.
- **NAT** — certains réseaux bloquent le pair-à-pair direct, d’où le recours au serveur TURN.
- **Certificat** — l’instance de test utilise un certificat auto-signé, à accepter manuellement dans le navigateur.

## Durée et publication

Fiche publiée le **22 décembre 2026** dans `sysadmin-lab`, catégorie
*Projets personnels & académiques* (`21-projets-personnels`). Elle reprend le projet
« LOBA — messagerie auto-hébergée » de la section « Hors lab » du portfolio. La durée d’exécution n’est pas documentée dans les sources ; aucune durée n’est donc avancée.
