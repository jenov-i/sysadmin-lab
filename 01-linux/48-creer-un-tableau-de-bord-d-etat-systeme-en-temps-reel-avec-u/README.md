# Créer un tableau de bord d'état système en temps réel avec un script et un serveur web léger

## Objectif

Exposer l'état d'une VM Linux (charge CPU, mémoire, disque, principaux
processus) sur une page web locale qui se rafraîchit toute seule. Le besoin est
de disposer d'une vue de supervision légère, sans base de données ni agent
externe, utile avant de déployer un vrai outil de monitoring. Réalisé en Bash
pour la collecte et en Python standard pour le serveur HTTP, il prouve qu'on
peut superviser un serveur avec les seuls outils présents par défaut sur
Debian.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | QEMU/KVM (lab) |
| Système | Debian GNU/Linux 13.2 (trixie), noyau 6.12 |
| Adressage | VM `srv-38`, IP 10.0.2.15/24, SSH port 2222 |
| Service | `tableau-bord.service` (systemd), écoute sur `0.0.0.0:8090` |
| Utilisateur | `www-data`, service durci (`ProtectSystem=strict`, `NoNewPrivileges`) |

## Architecture

![Schéma de l'architecture](schemas/architecture.png)

Le script `tableau-bord.sh` lit `/proc/loadavg`, `/proc/meminfo`, `/proc/uptime`,
`df` et `ps`, puis produit soit un fragment HTML, soit du JSON. Le serveur
`serveur-web.py` (module `http.server`, zéro dépendance) exécute ce script à
chaque requête et l'injecte dans une page auto-rafraîchie toutes les 5 secondes.

## Étapes clés

1. **Collecte** : `scripts/tableau-bord.sh` lit les compteurs du noyau en
   lecture seule et calcule charge, mémoire utilisée, occupation disque et
   top 5 des processus. Sortie HTML ou `--json`.
2. **Service web** : `scripts/serveur-web.py` sert la page sur le port 8090
   (8080 étant déjà pris par nginx sur `srv-38`), avec un rendu sombre en
   cartes et auto-refresh.
3. **Industrialisation** : `configs/tableau-bord.service` lance le serveur via
   systemd sous `www-data` avec un profil durci. `scripts/01-installer-tableau-bord.sh`
   déploie fichiers et service en une commande.

```bash
# installation sur la VM
sudo bash scripts/01-installer-tableau-bord.sh
# vérification
systemctl is-active tableau-bord
curl -fsS -o /dev/null -w '%{http_code}\n' http://srv-38:8090/
```

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![Tableau de bord](screenshots/01-tableau-bord.png) | Page réelle servie par `srv-38` sur le port 8090 : nom d'hôte, uptime, charge CPU, mémoire (203 Mo / 1973 Mo, 10 %), disque (1 Go / 5 Go, 33 %) et top processus |

Les sorties brutes sont conservées dans `logs/` :

| Fichier | Contenu |
|---|---|
| `logs/01-collecte-metriques.txt` | Sorties JSON et HTML du script sur `srv-38` |
| `logs/02-service-et-test-http.txt` | `systemctl status`, test HTTP 200 et socket en écoute |

Détail complet dans [rapport/audit.md](rapport/audit.md).

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| `Address already in use` sur le port 8080 | nginx (projet 01-38) écoute déjà sur 8080 sur `srv-38` | Déplacement du tableau de bord sur le port 8090 |
| Le service ne démarrait pas (`not-found`) | Fichier unit non copié dans `/etc/systemd/system` lors d'un premier essai | `install` du fichier puis `systemctl daemon-reload` avant `enable --now` |
| Le serveur lancé à la main mourait à la fin de la session SSH | Processus rattaché à la session | Passage par un service systemd (`Restart=on-failure`) |

## Durée et publication

- Durée : environ 20 minutes
- Post LinkedIn : à venir.
