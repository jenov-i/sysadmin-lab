# Rapport d’audit — Supervision Zabbix multi-sites

Projet `21-04` · *Projets personnels & académiques* · 22 décembre 2026

## Fiche 1 — Contexte et besoin

Étudier, concevoir et déployer une plateforme de supervision Zabbix sur une infrastructure virtualisée simulant deux sites (siège et agence) : supervision d’un pare-feu pfSense par SNMP, d’agents Linux et Windows, d’un proxy Zabbix pour le site distant, alertes Telegram et e-mail, tableaux de bord et rapports SLA.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Cadre | Étude et conception (35 pages) — laboratoire VMware Workstation sur un PC |
| Sites | Siège `192.168.10.0/24` et agence `192.168.20.0/24`, reliés par pfSense CE |
| Serveur Zabbix | `ZBX-SRV` Ubuntu — `192.168.10.10`, 2 vCPU, 4 Go RAM, 30 Go ; Zabbix, MySQL, Nginx, PHP-FPM |
| Hôtes supervisés | `SRV-WIN` Windows Server (AD DS, DNS) `192.168.10.20` ; `SRV-LNX` Nginx `192.168.10.30` |
| Site distant | `ZBX-PROXY` Ubuntu `192.168.20.10`, 1 vCPU, 1 Go, 15 Go, base SQLite ; hôte `SRV-AGENCE` |
| Collecte | Agents Zabbix, SNMP (pfSense), ICMP, vérifications HTTP |
| Alertes | Telegram (API Bot) et e-mail ; actions et escalade |
| Sécurité | HTTPS auto-signé, mot de passe administrateur modifié, bonnes pratiques SNMPv3 |

## Fiche 3 — Prérequis

- PC avec VMware Workstation et réseaux virtuels VMnet2, VMnet3, VMnet8 configurés.
- Images pfSense CE, Ubuntu Server et Windows Server ; paquets Zabbix, MySQL/MariaDB, Nginx, PHP-FPM.
- Accès Internet pour les dépôts et l’API Telegram ; bot Telegram et boîte mail pour les tests d’alerte.
- Horloges synchronisées et noms/résolutions cohérents entre les deux sites.

## Fiche 4 — Architecture et flux

```
Site siège 192.168.10.0/24                Site agence 192.168.20.0/24
┌──────────────────────────┐             ┌──────────────────────────┐
│ ZBX-SRV .10               │             │ ZBX-PROXY .10            │
│ Zabbix Server/Web         │◄── lien ───►│ proxy (SQLite, buffer)   │
│ MySQL · Nginx · PHP-FPM   │             └────────────┬─────────────┘
└───┬──────────┬───────────┘                          │
    │ agents   │ SNMP                                │ agent
    ▼          ▼                                      ▼
 SRV-LNX .30  SRV-WIN .20                     SRV-AGENCE
              pfSense CE (routeur/pare-feu)
Notifications : Telegram (bot) + e-mail — dashboards, cartes, SLA
```

## Fiche 5 — Étapes clés

1. **Étude** — contexte, problématique, objectifs, comparaison des solutions et justification du choix de Zabbix.
2. **Conception** — architecture à deux sites, plan d’adressage, inventaire et dimensionnement des VM, flux et ports.
3. **Environnement** — préparation de VMware Workstation (VMnet2, VMnet3, VMnet8) et des machines virtuelles.
4. **pfSense** — installation, interfaces WAN/LAN/OPT1, règles de filtrage et activation de l’agent SNMP.
5. **Serveur Zabbix** — installation de Zabbix, MySQL, Nginx et PHP-FPM sur `ZBX-SRV`, accès web et HTTPS.
6. **Agents et hôtes** — déploiement des agents sur `ZBX-SRV`, `SRV-LNX` et `SRV-WIN`, ajout des hôtes, modèles, items, déclencheurs et vues.
7. **Proxy distant** — déclaration de `ZBX-PROXY` et supervision de `SRV-AGENCE` via le proxy avec conservation des données en cas de coupure.
8. **Alertes et tableaux de bord** — actions Telegram/e-mail, cartes, tableaux de bord et rapports SLA.
9. **Validation** — plan de 12 tests T1 à T12 (accès web, collecte agents/SNMP, arrêt de Nginx, surcharge CPU, disque plein, perte d’hôte, coupure du lien siège-agence, alerte e-mail).

## Fiche 6 — Résultats et preuves

Le rapport (35 pages) documente l’étude, l’architecture, les configurations, le plan de tests et les critères de réussite (détection d’une panne volontaire en moins de trois minutes avec notification Telegram et e-mail, reprise après coupure du lien). La conclusion affirme que les tests de validation démontrent la capacité de la plateforme à détecter les pannes, notifier et préserver les données lors d’une coupure entre sites. **Réserve de traçabilité** : la colonne « résultat obtenu » du tableau 9 est laissée à consigner dans la version PDF ; le portfolio résume la solution comme une vue unifiée du parc avec alertes testées de bout en bout.

## Fiche 7 — Sécurité et données sensibles

Accès web Zabbix en HTTPS avec certificat auto-signé, changement du mot de passe administrateur, séparation des sites par pfSense, proxy dédié pour l’agence, sauvegardes et snapshot final. SNMPv3 et chiffrement sont recommandés en production mais non généralisés dans le laboratoire.

## Fiche 8 — Problèmes rencontrés

- **Résultats de tests non renseignés** — le tableau 9 du rapport prévoit une colonne « résultat obtenu » à remplir.
- **Haute disponibilité** — serveur Zabbix unique, point de défaillance unique ; pas de cluster ni de réplication de base.
- **SNMPv3** — présenté comme bonne pratique mais non généralisé dans le scénario de base (SNMP v2c/agents).
- **Environnement** — volumétrie et charge de laboratoire très inférieures à une production.
- **Coupure du lien** — nécessite un proxy avec stockage local pour ne pas perdre les données de l’agence.

## Fiche 9 — Limites

- Un seul serveur Zabbix : pas de haute disponibilité.
- Laboratoire virtuel uniquement ; pas de volumétrie réelle.
- Résultats des tests à consigner dans le rapport.

## Fiche 10 — Traçabilité

- `/home/jenos/Documents/Supervision_Zabbix_Etude_et_Conception(1).pdf` — taille 786058 octets, SHA-256 `efd132dce169d37f9b2c81c457f54fcf69af5bd9e83104fb57e7963c5e7d5260`, 35 pages, document daté Mon Nov 23 21:37:51 2026 WAT.

Journal de provenance : [`../logs/00-source.txt`](../logs/00-source.txt).
Aucun journal d’exécution original n’est joint ; cette fiche distingue les faits
documentés des résultats attendus et ne publie aucun secret.
