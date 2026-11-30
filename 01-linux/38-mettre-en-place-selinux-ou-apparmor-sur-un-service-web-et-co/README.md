# Mettre en place SELinux ou AppArmor sur un service web et corriger les refus

## Objectif

L'objectif est de configurer un mécanisme de contrôle d'accès obligatoire (Mandatory Access Control) sur un service web tournant sous Debian. Cela prouve la maîtrise de la sécurisation des services par le confinement d'applications, la détection d'infractions de sécurité et la génération de politiques correctives à partir des journaux d'audit.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | QEMU/KVM |
| Systèmes | Debian GNU/Linux 13.2 (trixie) |
| Adressage | VM srv-38, IP 10.0.2.15/24, SSH 2222 |

## Architecture

![Architecture du projet](schemas/architecture.png)

## Étapes clés

1. **Installer les paquets de sécurité** : `apparmor`, `apparmor-utils` (aa-logprof, aa-status) et `auditd` pour la gestion des profils et le traitement des refus.
2. **Installer et configurer le service web** : nginx en tant que service système.
3. **Créer un profil AppArmor personnalisé** : définir des permissions restreintes pour le service web dans `/etc/apparmor.d/usr.sbin.nginx`.
4. **Appliquer le profil en mode enforce** : activer le confinement strict via `apparmor_parser -r`.
5. **Générer des refus (audit logs)** : provoquer des accès bloqués pour capturer des événements d'audit.
6. **Corriger les refus** : analyser les logs avec `aa-logprof` puis compléter le profil (chemins, logs, capacités).
7. **Valider le fonctionnement** : vérifier que le service répond en HTTP 200 sous confinement, sans nouveau refus.

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![Statut AppArmor](screenshots/01-apparmor-status.png) | AppArmor actif, 7 profils en enforce dont `nginx`, service actif et HTTP 200 |
| ![Refus AppArmor](screenshots/01-apparmor-refus.png) | Journaux `apparmor="DENIED"` avant correction : lecture de `/etc/nginx/nginx.conf` et capacité `dac_override` |
| ![Profil corrigé](screenshots/01-profil-corrige.png) | Règles ajoutées au profil (chemins, logs, capacités) et rechargement réussi |
| ![Vérification finale](screenshots/01-verification-finale.png) | Service actif sous confinement, HTTP 200, aucun nouveau refus après correction |

Les fichiers sources sont disponibles : profil dans `configs/usr.sbin.nginx`, refus dans `logs/apparmor-denials.log` et vérification dans `logs/verification-finale.txt`. Le détail en dix fiches est dans [`rapport/audit.md`](rapport/audit.md).

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| Accès au filesystem bloqué par AppArmor | Profil trop restrictif ne permettait pas la lecture de `/etc/nginx/nginx.conf` | Ajout de `/etc/nginx/ r` et `/etc/nginx/** r` |
| Erreur `dac_override` et écriture des logs refusée | Capacités et droits sur `/var/log/nginx/` absents du profil | Ajout de `capability dac_override` (et capacités usuelles) + `/var/log/nginx/** rw` et `chown www-data:www-data` |
| `aa-logprof` impossible en mode non interactif | L'outil a besoin d'un TTY pour poser ses questions | Utilisation de `script`/TTY ou revue manuelle des refus, puis complétion du profil |

## Durée et publication

- Durée : environ 45 minutes
- Post LinkedIn : à venir.