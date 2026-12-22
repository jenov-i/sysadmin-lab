# Rapport d’audit — LOBA — messagerie instantanée et appels audio/vidéo auto-hébergés

Projet `21-01` · *Projets personnels & académiques* · 22 décembre 2026

## Fiche 1 — Contexte et besoin

Réaliser une application web de messagerie instantanée et d’appels audio/vidéo inspirée de WhatsApp Web : comptes, messages temps réel, conversations privées et de groupe, partage de fichiers, messages vocaux, appels pair-à-pair et persistance des données, le tout auto-hébergé. Le projet a été mené en équipe de quatre étudiants (Jenovi DANDOU, Jeremie ASSASSA, Justice EYOBELE, Steven BOTA).

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Équipe | Jenovi DANDOU, Jeremie ASSASSA, Justice EYOBELE, Steven BOTA |
| Backend | Node.js 20, Express 5, API REST et HTTPS, Socket.IO 4 (WebSocket, rooms) |
| Média | WebRTC, PeerJS pour la signalisation, serveur TURN Cloudflare Realtime en option |
| Données | PostgreSQL 16 (comptes, sessions, conversations, messages, appels) ; MinIO compatible S3 pour fichiers et vocaux |
| Front-end | HTML, CSS et JavaScript vanilla, sans framework ni étape de build |
| Déploiement | Docker Compose pour PostgreSQL et MinIO ; VM de test `https://192.168.99.11:3000` |
| Dépôt de code | https://github.com/jenov-i/loba |

## Fiche 3 — Prérequis

- Node.js 20 et npm ; Docker et Docker Compose pour PostgreSQL 16 et MinIO.
- Accès réseau aux dépôts npm et à l’image PostgreSQL/MinIO ; ports 3000, 5432 et 9000 selon le déploiement.
- Navigateur compatible WebRTC (Chrome/Edge/Firefox) et autorisation micro/caméra pour les appels.
- Optionnel : compte Cloudflare Realtime pour un serveur TURN joignable depuis Internet.

## Fiche 4 — Architecture et flux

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

## Fiche 5 — Étapes clés

1. **Cadrage** — cahier des charges « Projet 1 — WhatsApp Web » : messages temps réel avec historique et compteur de non-lus, appels audio/vidéo privés et de groupe, partage de fichiers, vocaux.
2. **Architecture** — serveur Node.js/Express en HTTPS, API REST (`routes.js`), temps réel et appels (`sockets.js`), signalisation PeerJS (`peer-server.js`), stockage MinIO (`storage.js`), accès PostgreSQL (`db.js`, `auth.js` avec bcrypt).
3. **Base de données** — schéma relationnel PostgreSQL de six tables avec contraintes et index ; identifiants de comptes, sessions et messages.
4. **Messagerie et fichiers** — événements Socket.IO pour messages, présence et non-lus ; envoi multipart vers MinIO sous clé aléatoire puis message de type fichier ; enregistrement et lecture des messages vocaux.
5. **Appels audio/vidéo** — `getUserMedia`, invitation `call:invite`, sonnerie `call:incoming`, acceptation `call:accept`, échange de signalisation PeerJS puis flux WebRTC direct ; `call:end`/`call:leave` mettent à jour la table `calls`.
6. **Déploiement de test** — instance sur la VM `192.168.99.11:3000`, PostgreSQL et MinIO lancés par Docker Compose ; certificat HTTPS auto-signé à accepter au premier accès.
7. **Tests** — quatre comptes de l’équipe, plusieurs navigateurs et un téléphone, d’abord sur le Wi-Fi puis hors réseau ; test complémentaire avec le relais TURN Cloudflare.

## Fiche 6 — Résultats et preuves

Le rapport documente des tests réels avec les quatre comptes de l’équipe, plusieurs navigateurs et un téléphone, sur le Wi-Fi puis hors réseau : création de compte, messages temps réel, groupes, partage de fichiers, messages vocaux, appels audio et vidéo et persistance des données fonctionnent. Un test forcé avec Cloudflare Realtime TURN a obtenu des candidats relais et validé un appel vidéo relayé à travers un NAT. L’application tourne sur la VM de test `https://192.168.99.11:3000`.

## Fiche 7 — Sécurité et données sensibles

Mots de passe hachés avec bcrypt, sessions et contrôle d’accès côté API, bucket MinIO privé, HTTPS sur l’instance de test. Les secrets de configuration (base, TURN) ne sont pas publiés dans la fiche. Limites : messages non chiffrés au repos, absence de limitation de tentatives et de vérification d’e-mail.

## Fiche 8 — Problèmes rencontrés

- **Appels de groupe** — le maillage pair-à-pair devient lourd au-delà de quatre participants ; il faudrait un SFU (LiveKit, mediasoup).
- **Sécurité** — messages stockés en clair dans PostgreSQL, pas de limitation des tentatives de connexion ni de vérification d’e-mail ; les médias restent chiffrés en transit (DTLS-SRTP).
- **Montée en charge** — présence et sockets conservés en mémoire dans un seul serveur Node ; plusieurs instances exigeraient Redis pour Socket.IO et un reverse proxy.
- **NAT** — certains réseaux bloquent le pair-à-pair direct, d’où le recours au serveur TURN.
- **Certificat** — l’instance de test utilise un certificat auto-signé, à accepter manuellement dans le navigateur.

## Fiche 9 — Limites

- Pas de SFU pour les appels de groupe au-delà de quatre participants.
- Pas de haute disponibilité : un seul serveur Node garde l’état des sockets en mémoire.
- Les médias ne transitent pas par le serveur sauf en mode relais TURN.

## Fiche 10 — Traçabilité

- `/home/jenos/Documents/PROJETS/LOBA/LOBA-Documentation-Projet.pdf` — taille 5436286 octets, SHA-256 `747537034a70275eef375aa27d52a6d001384112b8947ad00c71dd1e2d288a3a`, 14 pages, document daté Tue Dec  1 10:09:15 2026 WAT.
- `/home/jenos/Documents/PROJETS/LOBA/LOBA-Documentation-Projet.docx` — taille 4838823 octets, SHA-256 `450a5be57a54dca46afd1df923ade2f765641d5b1c207dbb3a6238bc6275ef96`.
- Complément : https://github.com/jenov-i/loba

Journal de provenance : [`../logs/00-source.txt`](../logs/00-source.txt).
Aucun journal d’exécution original n’est joint ; cette fiche distingue les faits
documentés des résultats attendus et ne publie aucun secret.
