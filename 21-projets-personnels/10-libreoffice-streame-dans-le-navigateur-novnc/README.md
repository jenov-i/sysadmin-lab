# LibreOffice streamé dans le navigateur avec Docker, X11 et noVNC

## Objectif

Répondre au besoin d’un poste de travail bureautique centralisé : encapsuler LibreOffice dans un conteneur Docker avec un environnement X11 virtuel (Xvfb, x11vnc) et le publier dans le navigateur via noVNC, sans installer LibreOffice sur les postes agents. Le projet cible un ministère à Brazzaville et des postes Windows utilisant Chrome ou Edge.

## Environnement

| Élément | Détail |
|---|---|
| Cadre | Projet CFI-CIRAS M1 STI 2026 (23 pages) |
| Hyperviseur | VMware Workstation, réseau host-only VMnet1 `192.168.50.0/24` |
| Serveur | Ubuntu Server 22.04 LTS — `192.168.50.10` : Docker Engine, noVNC, x11vnc, Xvfb, LibreOffice, UFW |
| Clients | Deux VM Windows 10/11 — `192.168.50.20` et `192.168.50.30` |
| Port | 6080/TCP (HTTP/WebSocket noVNC) ; accès clients uniquement via UFW |
| Livrables | Dockerfile, script `start.sh`, `docker-compose.yml`, tests de streaming |

## Architecture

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

## Étapes clés

1. **Étude du besoin** — centralisation de LibreOffice pour des centaines de postes, réduction des coûts de maintenance et des incompatibilités de versions.
2. **Réseau et VM** — VMnet1 host-only `192.168.50.0/24`, VM Ubuntu Server 22.04 et deux VM Windows.
3. **Préparation du serveur** — Ubuntu Server 22.04, Netplan avec IP statique `.10`, mises à jour, installation de Docker Engine et Docker Compose.
4. **Image applicative** — répertoire de projet, Dockerfile avec environnement X11 (Xvfb, x11vnc, noVNC, LibreOffice) et script `start.sh`.
5. **Construction et lancement** — `docker build` et exécution avec publication du port `6080`, test local du streaming.
6. **Docker Compose** — fichier `docker-compose.yml` pour reconstruire et lancer le service, healthcheck HTTP.
7. **Sécurité réseau** — activation d’UFW et autorisation du port 6080 pour les clients autorisés.
8. **Tests clients** — accès depuis les VM Windows via navigateur, vérification du port avec PowerShell et de websockify dans le conteneur.

## Résultat prouvé

Le rapport (23 pages) documente l’architecture, le Dockerfile, le script de démarrage, Compose, les règles UFW et un tableau de tests (accès local, accès clients Windows, contrôle UFW, processus websockify, test de charge). Le portfolio résume une suite bureautique accessible depuis un simple navigateur, sans installation locale, avec tests multi-clients. **Réserve** : le rapport fournit les résultats attendus ; aucune capture ni journal n’est joint ici.

Traçabilité détaillée : [rapport/audit.md](rapport/audit.md) et
[logs/00-source.txt](logs/00-source.txt).

## Problèmes rencontrés

- **X11 dans le conteneur** — droits et sockets X11 entre Xvfb, x11vnc et LibreOffice.
- **Port et pare-feu** — UFW doit laisser passer 6080 uniquement depuis les clients du lab.
- **Sessions** — persistance et concurrence des sessions LibreOffice dans un conteneur unique.
- **Performance** — streaming graphique et latence dépendants du réseau et de la VM.

## Durée et publication

Fiche publiée le **22 décembre 2026** dans `sysadmin-lab`, catégorie
*Projets personnels & académiques* (`21-projets-personnels`). Elle reprend le projet
« LibreOffice streamé dans le navigateur » de la section « Hors lab » du portfolio. La durée d’exécution n’est pas documentée dans les sources ; aucune durée n’est donc avancée.
