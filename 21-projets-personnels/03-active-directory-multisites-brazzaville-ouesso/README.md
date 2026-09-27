# Active Directory multi-sites — Brazzaville / Ouesso

## Objectif

Déployer un annuaire Active Directory multi-sites sous Windows Server 2022 pour deux sites (Brazzaville et Ouesso) : deux contrôleurs de domaine, sites et sous-réseaux AD, réplication contrôlée, DFS pour la disponibilité des partages, rôles FSMO et automatisation PowerShell. La fiche s’appuie sur la description du portfolio et sur le CV ; aucun rapport détaillé dédié n’a été retrouvé dans `/Documents`.

## Environnement

| Élément | Détail |
|---|---|
| Système | Windows Server 2022, AD DS, DNS intégré |
| Sites | Brazzaville et Ouesso (deux sites reliés) |
| Services | DFS (espaces de noms et réplication), rôles FSMO, PowerShell |
| Virtualisation | VMware |
| Sources | Portfolio « Hors lab » (projet `ad-multisite`) et CV ; pas de rapport dédié retrouvé |

## Architecture

```
Site Brazzaville                         Site Ouesso
┌─────────────────────────┐             ┌─────────────────────────┐
│ DC1 (Windows Server 2022)│◄── réplication ──►│ DC2 (Windows Server 2022)│
│ AD DS · DNS · FSMO       │  AD + SYSVOL  │ AD DS · DNS · DFS        │
└───────────┬─────────────┘             └───────────┬─────────────┘
            │ DFS / partages                       │ DFS / partages
            ▼                                      ▼
     Postes Brazzaville                     Postes Ouesso
   (sites et sous-réseaux AD déclarés, vérification des réplications)
```

## Étapes clés

1. **Installation des contrôleurs** — Windows Server 2022, promotion en contrôleur de domaine et DNS intégré sur chaque site.
2. **Sites et sous-réseaux AD** — création des sites Brazzaville et Ouesso, rattachement des sous-réseaux et des contrôleurs.
3. **Réplication** — contrôle de la réplication AD/SYSVOL entre les deux sites et résolution des éventuels retards.
4. **DFS** — mise en place de DFS pour la disponibilité des partages entre sites.
5. **FSMO** — attribution, vérification et documentation des cinq rôles FSMO.
6. **Automatisation** — scripts PowerShell de création de comptes et groupes.
7. **Documentation** — schémas, procédures d’exploitation et plan de reprise.

## Résultat prouvé

Le portfolio et le CV indiquent un annuaire centralisé fonctionnel sur les deux sites, des réplications validées et des procédures réutilisables (DFS, FSMO, PowerShell). **Réserve de traçabilité** : cette fiche est établie à partir de la description du portfolio et du CV ; aucun rapport, journal ou capture d’exécution original n’a été retrouvé dans `/Documents` le 22 décembre 2026. Aucune preuve d’exécution supplémentaire n’est affirmée ici.

Traçabilité détaillée : [rapport/audit.md](rapport/audit.md) et
[logs/00-source.txt](logs/00-source.txt).

## Problèmes rencontrés

- **Source manquante** — pas de rapport détaillé dédié dans `/Documents` ; impossibilité de citer des mesures ou des captures originales.
- **Réplication entre sites** — dépendance au lien WAN et à la planification de la réplication intersites (constat générique non mesuré dans les sources).
- **FSMO et reprise** — la disponibilité des rôles FSMO et le plan de reprise doivent être documentés et testés.

## Durée et publication

Fiche publiée le **22 décembre 2026** dans `sysadmin-lab`, catégorie
*Projets personnels & académiques* (`21-projets-personnels`). Elle reprend le projet
« Active Directory multi-sites — Brazzaville / Ouesso » de la section « Hors lab » du portfolio. La durée d’exécution n’est pas documentée dans les sources ; aucune durée n’est donc avancée.
