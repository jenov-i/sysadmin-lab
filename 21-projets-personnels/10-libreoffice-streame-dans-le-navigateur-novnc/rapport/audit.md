# Rapport d’audit — LibreOffice streamé dans le navigateur avec Docker, X11 et noVNC

Projet `21-10` · *Projets personnels & académiques* · 22 décembre 2026

## Fiche 1 — Contexte et besoin

Répondre au besoin d’un poste de travail bureautique centralisé : encapsuler LibreOffice dans un conteneur Docker avec un environnement X11 virtuel (Xvfb, x11vnc) et le publier dans le navigateur via noVNC, sans installer LibreOffice sur les postes agents. Le projet cible un ministère à Brazzaville et des postes Windows utilisant Chrome ou Edge.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Cadre | Projet CFI-CIRAS M1 STI 2026 (23 pages) |
| Hyperviseur | VMware Workstation, réseau host-only VMnet1 `192.168.50.0/24` |
| Serveur | Ubuntu Server 22.04 LTS — `192.168.50.10` : Docker Engine, noVNC, x11vnc, Xvfb, LibreOffice, UFW |
| Clients | Deux VM Windows 10/11 — `192.168.50.20` et `192.168.50.30` |
| Port | 6080/TCP (HTTP/WebSocket noVNC) ; accès clients uniquement via UFW |
| Livrables | Dockerfile, script `start.sh`, `docker-compose.yml`, tests de streaming |

## Fiche 3 — Prérequis

- VMware Workstation avec réseau host-only `192.168.50.0/24`, Ubuntu Server 22.04 et deux VM Windows.
- Docker Engine et Docker Compose installés sur le serveur ; images de base accessibles.
- Navigateur Chrome ou Edge sur les postes clients ; port 6080/TCP ouvert côté UFW.

## Fiche 4 — Architecture et flux

```
Poste agent Windows (Chrome/Edge)
   │ HTTP/WebSocket 6080
   ▼
Ubuntu Server 22.04 .10 — UFW (port 6080 autorisé aux clients)
   │
   ▼
Conteneur Docker
 ├── websockify / noVNC (accès navigateur)
 ├── x11vnc ──► Xvfb (affichage virtuel X11)
 └── LibreOffice (Writer, Calc, Impress, Draw)
Volumes et sessions gérés par Docker · réseau host-only isolé
```

## Fiche 5 — Étapes clés

1. **Étude du besoin** — centralisation de LibreOffice pour des centaines de postes, réduction des coûts de maintenance et des incompatibilités de versions.
2. **Réseau et VM** — VMnet1 host-only `192.168.50.0/24`, VM Ubuntu Server 22.04 et deux VM Windows.
3. **Préparation du serveur** — Ubuntu Server 22.04, Netplan avec IP statique `.10`, mises à jour, installation de Docker Engine et Docker Compose.
4. **Image applicative** — répertoire de projet, Dockerfile avec environnement X11 (Xvfb, x11vnc, noVNC, LibreOffice) et script `start.sh`.
5. **Construction et lancement** — `docker build` et exécution avec publication du port `6080`, test local du streaming.
6. **Docker Compose** — fichier `docker-compose.yml` pour reconstruire et lancer le service, healthcheck HTTP.
7. **Sécurité réseau** — activation d’UFW et autorisation du port 6080 pour les clients autorisés.
8. **Tests clients** — accès depuis les VM Windows via navigateur, vérification du port avec PowerShell et de websockify dans le conteneur.

## Fiche 6 — Résultats et preuves

Le rapport (23 pages) documente l’architecture, le Dockerfile, le script de démarrage, Compose, les règles UFW et un tableau de tests (accès local, accès clients Windows, contrôle UFW, processus websockify, test de charge). Le portfolio résume une suite bureautique accessible depuis un simple navigateur, sans installation locale, avec tests multi-clients. **Réserve** : le rapport fournit les résultats attendus ; aucune capture ni journal n’est joint ici.

## Fiche 7 — Sécurité et données sensibles

Réseau host-only isolé, UFW limitant l’accès au port 6080, conteneur cloisonné. Le service ne doit pas être exposé sur Internet sans authentification ni reverse proxy TLS.

## Fiche 8 — Problèmes rencontrés

- **X11 dans le conteneur** — droits et sockets X11 entre Xvfb, x11vnc et LibreOffice.
- **Port et pare-feu** — UFW doit laisser passer 6080 uniquement depuis les clients du lab.
- **Sessions** — persistance et concurrence des sessions LibreOffice dans un conteneur unique.
- **Performance** — streaming graphique et latence dépendants du réseau et de la VM.

## Fiche 9 — Limites

- Guide de déploiement : pas de captures ou journaux d’exécution originaux joints.
- Un seul conteneur/une seule VM : pas de haute disponibilité ni de dimensionnement validé pour des centaines de postes.
- Pas d’authentification intégrée à noVNC dans la description.

## Fiche 10 — Traçabilité

- `/home/jenos/Documents/Projet4_Docker_LibreOffice.pdf` — taille 1518735 octets, SHA-256 `eba798faa9f844f959e8b27a40147cb706ac50233168cf22dadc82830951fc11`, 23 pages, document daté Sat Jul 18 00:44:12 2026 WAT.
- Complément : /home/jenos/Documents/Projet4_Guide_LibreOffice_Streaming.pdf

Journal de provenance : [`../logs/00-source.txt`](../logs/00-source.txt).
Aucun journal d’exécution original n’est joint ; cette fiche distingue les faits
documentés des résultats attendus et ne publie aucun secret.
