# Rapport d’audit — Architecture réseau sécurisée pour une PME : segmentation, supervision et détection d’intrusion

Projet `21-02` · *Projets personnels & académiques* · 22 décembre 2026

## Fiche 1 — Contexte et besoin

Concevoir, déployer et valider une architecture réseau sécurisée pour une PME fictive d’une cinquantaine de postes, entièrement virtualisée sous VMware avec des outils open source : pare-feu pfSense, segmentation en quatre zones, annuaire Active Directory avec stratégies de groupe, VPN OpenVPN, sonde Suricata, centralisation des journaux Graylog et supervision Zabbix. Le mémoire inclut une analyse de risques et un plan de tests d’attaques mené depuis Kali Linux.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Cadre | Mémoire de fin d’études (69 pages) — PME fictive d’environ 50 postes |
| Hyperviseur | VMware Workstation sur un seul PC, laboratoire isolé sans redirection de port |
| Pare-feu | pfSense CE, quatre zones : externe, utilisateurs (LAN), DMZ, serveurs |
| Adressage | LAN utilisateurs `192.168.10.0/24`, DMZ `192.168.20.0/24`, serveurs `192.168.30.0/24` |
| Annuaire | Active Directory Domain Services + stratégies de groupe (GPO) |
| Accès distant | VPN OpenVPN |
| Détection | Suricata (IDS/IPS) avec règles locales, expédition syslog vers Graylog |
| Journalisation | Graylog : flux dédié, tableaux de bord, notifications |
| Supervision | Zabbix : hôtes, services, alertes |
| Attaquant | Kali Linux (Nmap, Hydra, sqlmap, hping3, arpspoof) dans le lab isolé |
| Sources | `reseau_securisee_entreprise.pdf` (69 p.) et `Memoire_Architecture_reseau_securisee_PME.docx` |

## Fiche 3 — Prérequis

- PC avec virtualisation matérielle et VMware Workstation ; réseau virtuel isolé (pas de redirection de port).
- VM pfSense CE, serveurs Linux/Windows, poste Kali Linux et image ISO d’installation.
- Outils open source : pfSense, Suricata, Graylog, Zabbix, OpenVPN, Active Directory.
- Horloges synchronisées par NTP pour toutes les machines.

## Fiche 4 — Architecture et flux

```
Internet / WAN
   │
   ▼
pfSense CE (filtrage, NAT, VPN OpenVPN, Suricata)
   ├── LAN utilisateurs 192.168.10.0/24  (PC-01…)
   ├── DMZ              192.168.20.0/24  (SRV-WEB)
   └── Zone serveurs    192.168.30.0/24  (AD DS, DNS, fichiers)
          │
          ├── logs syslog ──► Graylog (indexation, dashboards)
          └── supervision ──► Zabbix (agents/SNMP, alertes)
Kali Linux : attaquant dans le LAN ou derrière le WAN (lab isolé)
```

## Fiche 5 — Étapes clés

1. **Analyse des besoins et des risques** — présentation de la PME, situation initiale, cahier des charges, analyse de risques et objectifs de sécurité.
2. **Conception** — architecture logique en quatre zones, plan d’adressage, inventaire et dimensionnement des machines virtuelles, matrice de flux et politique de filtrage.
3. **Socle VMware et pfSense** — préparation de l’environnement, installation et configuration de pfSense, interfaces, règles, NAT et VPN OpenVPN.
4. **Services** — Active Directory et GPO, serveur web en DMZ, résolution DNS et services internes.
5. **Détection et journalisation** — Suricata en mode IDS puis IPS, règles locales, expédition des alertes vers Graylog, tableaux de bord.
6. **Supervision** — Zabbix sur les hôtes et services, alertes e-mail/Telegram et scénarios de panne.
7. **Validation** — plan de 12 tests T01 à T12 (segmentation, scans, force brute SSH/SMB, RDP vs VPN, injection SQL, SYN flood, ARP spoofing, pannes, passage en IPS, restauration pfSense) avec mesure du MTTD, du taux de détection et des faux positifs.

## Fiche 6 — Résultats et preuves

Le mémoire (69 pages) livre l’architecture complète, l’analyse de risques, les procédures de déploiement, la matrice de flux et la chaîne de détection Suricata → Graylog → alerte. Il précise que la chaîne « protéger, voir, détecter, réagir » est couverte et fournit le plan de tests détaillé. **Réserve de traçabilité** : dans la version retrouvée, les colonnes « résultat observé » du tableau de synthèse 5.15 sont encore à compléter (« [À compléter] ») ; la fiche ne les remplit pas. Le portfolio résume le résultat par une chaîne complète opérationnelle (attaque simulée → alerte Suricata, log Graylog, notification Zabbix).

## Fiche 7 — Sécurité et données sensibles

Segmentation par zones, politique de filtrage par défaut en refus, NAT, VPN OpenVPN, GPO et moindre privilège, IDS/IPS Suricata, centralisation Graylog et supervision Zabbix. Toutes les attaques sont menées dans un laboratoire isolé sur des machines créées pour l’occasion, sans cible extérieure.

## Fiche 8 — Problèmes rencontrés

- **Mesures de tests** — le tableau récapitulatif du mémoire reste à compléter avec les mesures réelles du laboratoire.
- **Coût et périmètre** — architecture virtualisée sur un poste unique, sans haute disponibilité ni montée en charge réelle.
- **Réglage des IDS** — équilibre entre faux positifs et faux négatifs lors de l’activation sélective des règles Suricata.
- **Chaîne de logs** — nécessité de synchroniser les horloges NTP pour comparer les heures de lancement et d’alerte.
- **Exploitation** — sauvegarde et restauration de la configuration pfSense à tester, et politique de mots de passe/verrouillage à appliquer.

## Fiche 9 — Limites

- Environnement de laboratoire virtualisé sur un seul hôte : pas de production ni de redondance.
- Résultats chiffrés des tests non remplis dans la version du mémoire retrouvée.
- Périmètre limité aux équipements virtuels (pas de routeurs/commutateurs physiques).

## Fiche 10 — Traçabilité

- `/home/jenos/Documents/reseau_securisee_entreprise.pdf` — taille 2129695 octets, SHA-256 `3dfc5c992fef254095719dd5a3d49998128cbb5b1d8f99ca3fa782635c583c77`, 69 pages, document daté Thu Oct 29 19:38:40 2026 WAT.
- `/home/jenos/Documents/Memoire_Architecture_reseau_securisee_PME.docx` — taille 1445158 octets, SHA-256 `a3bc6e3ba5df846916dedc9fe48b5a3c27e8082f6cdcc6d1045c787ed575b78d`.

Journal de provenance : [`../logs/00-source.txt`](../logs/00-source.txt).
Aucun journal d’exécution original n’est joint ; cette fiche distingue les faits
documentés des résultats attendus et ne publie aucun secret.
