# Rapport d’audit — Active Directory multi-sites — Brazzaville / Ouesso

Projet `21-03` · *Projets personnels & académiques* · 22 décembre 2026

## Fiche 1 — Contexte et besoin

Déployer un annuaire Active Directory multi-sites sous Windows Server 2022 pour deux sites (Brazzaville et Ouesso) : deux contrôleurs de domaine, sites et sous-réseaux AD, réplication contrôlée, DFS pour la disponibilité des partages, rôles FSMO et automatisation PowerShell. La fiche s’appuie sur la description du portfolio et sur le CV ; aucun rapport détaillé dédié n’a été retrouvé dans `/Documents`.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Système | Windows Server 2022, AD DS, DNS intégré |
| Sites | Brazzaville et Ouesso (deux sites reliés) |
| Services | DFS (espaces de noms et réplication), rôles FSMO, PowerShell |
| Virtualisation | VMware |
| Sources | Portfolio « Hors lab » (projet `ad-multisite`) et CV ; pas de rapport dédié retrouvé |

## Fiche 3 — Prérequis

- Deux VM Windows Server 2022 avec noms et adresses IP fixes dans les sous-réseaux de chaque site.
- Connectivité entre sites pour la réplication AD et DFS.
- Accès administrateur pour la promotion des contrôleurs, la gestion des rôles FSMO et de DFS.
- PowerShell pour l’automatisation de la création des comptes et groupes.

## Fiche 4 — Architecture et flux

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

## Fiche 5 — Étapes clés

1. **Installation des contrôleurs** — Windows Server 2022, promotion en contrôleur de domaine et DNS intégré sur chaque site.
2. **Sites et sous-réseaux AD** — création des sites Brazzaville et Ouesso, rattachement des sous-réseaux et des contrôleurs.
3. **Réplication** — contrôle de la réplication AD/SYSVOL entre les deux sites et résolution des éventuels retards.
4. **DFS** — mise en place de DFS pour la disponibilité des partages entre sites.
5. **FSMO** — attribution, vérification et documentation des cinq rôles FSMO.
6. **Automatisation** — scripts PowerShell de création de comptes et groupes.
7. **Documentation** — schémas, procédures d’exploitation et plan de reprise.

## Fiche 6 — Résultats et preuves

Le portfolio et le CV indiquent un annuaire centralisé fonctionnel sur les deux sites, des réplications validées et des procédures réutilisables (DFS, FSMO, PowerShell). **Réserve de traçabilité** : cette fiche est établie à partir de la description du portfolio et du CV ; aucun rapport, journal ou capture d’exécution original n’a été retrouvé dans `/Documents` le 22 décembre 2026. Aucune preuve d’exécution supplémentaire n’est affirmée ici.

## Fiche 7 — Sécurité et données sensibles

Annuaire centralisé, séparation des sites et sous-réseaux, moindre privilège pour l’administration, scripts PowerShell pour éviter les créations manuelles. Aucun secret, identifiant ou clé n’est publié dans cette fiche.

## Fiche 8 — Problèmes rencontrés

- **Source manquante** — pas de rapport détaillé dédié dans `/Documents` ; impossibilité de citer des mesures ou des captures originales.
- **Réplication entre sites** — dépendance au lien WAN et à la planification de la réplication intersites (constat générique non mesuré dans les sources).
- **FSMO et reprise** — la disponibilité des rôles FSMO et le plan de reprise doivent être documentés et testés.

## Fiche 9 — Limites

- Fiche documentaire sans rapport source dédié ni journaux/captures originaux joints.
- Les détails d’adressage, de nombre de DC et de calendrier de réplication ne sont pas connus.

## Fiche 10 — Traçabilité

- Rapport source : aucun rapport dédié retrouvé dans `/home/jenos/Documents` au 22 décembre 2026.
- Complément : /home/jenos/Documents/CV et Lettres/CV_Jenovi_Dandou.pdf
- Complément : portfolio-dandou : assets/js/data.js (projet « ad-multisite »)
- Complément : Rapport dédié non retrouvé dans /home/jenos/Documents au 22 décembre 2026

Journal de provenance : [`../logs/00-source.txt`](../logs/00-source.txt).
Aucun journal d’exécution original n’est joint ; cette fiche distingue les faits
documentés des résultats attendus et ne publie aucun secret.
