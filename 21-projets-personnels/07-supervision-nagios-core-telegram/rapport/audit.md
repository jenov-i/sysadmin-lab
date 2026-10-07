# Rapport d’audit — Supervision Nagios Core et notifications Telegram

Projet `21-07` · *Projets personnels & académiques* · 22 décembre 2026

## Fiche 1 — Contexte et besoin

Installer Nagios Core et ses plugins sur Ubuntu, déclarer hôtes et services (ICMP, SSH, HTTP/HTTPS, DNS) puis développer un script de notification Telegram via l’API Bot. Prouver la chaîne de supervision par des scénarios de panne simulée et livrer un rapport-tutoriel reproductible. Projet de groupe M1 (NGABOMI Riddan, DANDOU Jenovi, BALLEY Bovice, MBERI Christian), encadré par M. Martial PANGUI.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Cadre | Projet de groupe n° 2 — Master 1, CFI-CIRAS Brazzaville (rapport 37 pages) |
| Hyperviseur | VMware Workstation 25 — réseau VMnet9 NAT `192.168.99.0/24`, passerelle `.2`, DHCP `.128`–`.254` |
| Serveur de supervision | `nagios-srv` Ubuntu Server 22.04 LTS — `192.168.99.10/24`, 2 vCPU, 2 Go RAM, 20 Go |
| Hôtes supervisés | `srv-linux` Ubuntu Server `192.168.99.20/24` (HTTP, HTTPS, DNS, SSH) ; `pc-win11` Windows 11 `192.168.99.30/24` (RDP, ICMP) |
| Logiciels | Nagios Core 4.5.14, Nagios Plugins 2.5, Apache 2.4.52, Bind9 9.18.39 |
| Alertes | Bot Telegram (API Bot) et script de notification ; e-mail selon actions |

## Fiche 3 — Prérequis

- VMware Workstation avec réseau NAT `192.168.99.0/24` et trois VM (Ubuntu Server 22.04, Windows 11).
- Accès Internet pour joindre `api.telegram.org`, bot Telegram créé et jeton conservé hors dépôt.
- Paquets de compilation, Apache2, Bind9 sur `srv-linux`, plugins Nagios et accès administrateur.

## Fiche 4 — Architecture et flux

```
VMware VMnet9 NAT 192.168.99.0/24
┌──────────────────────────┐       Internet (NAT)      ┌─────────────┐
│ nagios-srv .10            │──── API Bot Telegram ─────►│ Telegram     │
│ Nagios Core 4.5.14        │                            └─────────────┘
│ Plugins 2.5 · Apache      │
└───┬──────────────────┬───┘
    │ checks           │ checks
    ▼                  ▼
 srv-linux .20      pc-win11 .30
 ICMP/SSH/HTTP/     ICMP/RDP
 HTTPS/DNS
Configuration : hôtes, commandes, services, contacts et notifications
```

## Fiche 5 — Étapes clés

1. **Réseau et VM** — création de VMnet9 NAT en `192.168.99.0/24` et des trois machines virtuelles.
2. **Installation** — Ubuntu Server 22.04 LTS, mise à jour, NTP, dépendances (Apache, compilateurs, plugins).
3. **Nagios Core** — compilation/installation de Nagios Core 4.5.14 et des plugins 2.5, service `nagios` actif et interface web.
4. **Hôtes et services** — déclaration de `srv-linux`, `pc-win11`, des commandes et contrôles personnalisés avec seuils (PING, SSH, HTTP, HTTPS, DNS, RDP).
5. **Notifications Telegram** — création du bot, script de notification et configuration des contacts/actions pour recevoir les alertes.
6. **Scénarios de panne** — arrêt d’Apache, arrêt de Bind9, coupure de service, hôte éteint ; observation des états OK/WARNING/CRITICAL/DOWN et des messages Telegram.
7. **Validation** — `nagios -v` sans erreur ni avertissement, état de référence puis pannes simulées et retours à la normale.

## Fiche 6 — Résultats et preuves

Le rapport (37 pages) est un tutoriel complet avec commandes, résultats attendus et captures commentées. Le chapitre 11 décrit les scénarios de test (pannes Apache, DNS, PING, arrêt du poste Windows) et le chapitre 12 confirme que la chaîne détection → notification Telegram par script fonctionne. Le portfolio résume : alertes fonctionnelles sur incidents simulés et tutoriel complet pour reproduire l’installation. **Écart à noter** : le portfolio mentionne Ubuntu 24.04, tandis que le rapport documente Ubuntu Server 22.04 LTS.

## Fiche 7 — Sécurité et données sensibles

Jeton du bot Telegram et identifiants non publiés dans cette fiche ; réseau de laboratoire NAT ; supervision en lecture seule des services. Les mots de passe d’exemple et le jeton du bot doivent rester hors dépôt.

## Fiche 8 — Problèmes rencontrés

- **Accès Internet pour Telegram** — le réseau du lab doit fournir une sortie NAT vers l’API Bot.
- **Caractères et formatage** — échappement des caractères dans les messages Telegram pour éviter les erreurs d’interprétation.
- **Dépendances d’hôtes** — sans dépendances, la panne d’un hôte génère une alerte par service et sature les notifications.
- **Contrôle DNS** — un simple test de port ne suffit pas à détecter un serveur DNS qui répond mal ; il faut un `check_dns` adapté.
- **Version** — écart entre la version d’Ubuntu du portfolio (24.04) et celle du rapport (22.04).

## Fiche 9 — Limites

- Rapport-tutoriel de groupe : les captures ne sont pas reproduites dans ce dépôt.
- Un seul serveur Nagios, pas de redondance.
- Écart de version Ubuntu entre portfolio et rapport.

## Fiche 10 — Traçabilité

- `/home/jenos/Documents/MASTER 1/2e SEMESTRE/Administration et Supervision des réseaux/Rapport_Projet2_Nagios_Telegram_Groupe2.pdf` — taille 9338575 octets, SHA-256 `42b6f377931d324e9f37f7a7644e21c780c279268a0e68f3b66d71d3578869b5`, 37 pages, document daté Tue Oct 20 17:50:53 2026 WAT.

Journal de provenance : [`../logs/00-source.txt`](../logs/00-source.txt).
Aucun journal d’exécution original n’est joint ; cette fiche distingue les faits
documentés des résultats attendus et ne publie aucun secret.
