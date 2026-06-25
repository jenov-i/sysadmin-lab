# Personnaliser le shell : alias, prompt, .bashrc et profils par utilisateur

## Objectif

L'objectif est de personnaliser l'environnement shell (Bash) d'un utilisateur sysadmin en ajoutant des alias pratiques, une couleur dans le prompt, et des fonctions d'aide. Cela prouve la maîtrise de la configuration d'un environnement de travail répétitif et professionnel sur un serveur Linux.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | QEMU/KVM |
| Systèmes | Debian GNU/Linux 13.2 (trixie) |
| Adressage | VM srv-38, IP 10.0.2.15/24, SSH 2222 |

## Architecture

![Schéma de l'architecture](schemas/architecture.png)

Ordre de chargement : `/etc/profile` → `/etc/bash.bashrc` → `~/.bash_profile`
(qui source `~/.bashrc`). Le compte `sysadmin` porte le prompt coloré et les
aliases dans son `~/.bashrc`.

## Étapes clés

1. **Appliquer les alias et fonctions** : ajouter `ls`, `ll`, `la`, `grep` colorés, `update`, `reboot` et les fonctions réseau.
2. **Personnaliser le prompt PS1** : utiliser des couleurs (bleu pour user@hôte, vert pour le répertoire courant, rouge pour le séparateur).
3. **Configurer l'utilisateur sysadmin** : création du compte, mot de passe sans verrouillage, .bash_profile et .bashrc dans /home/sysadmin.

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![Capture shell](screenshots/01-shell-prompt.png) | Prompt coloré `sysadmin@srv-38:$` avec aliases `ls`, `ll`, `update` actifs |

Détail complet dans [rapport/audit.md](rapport/audit.md) ; sortie réelle dans
[`logs/01-verification-shell.txt`](logs/01-verification-shell.txt).

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| Pas de fichier `.bashrc` personnalisé par défaut | Configuration standard Debian | Création et répartition du fichier vers `/etc/bash.bashrc` et `/home/sysadmin/.bashrc` |
| Compte utilisateur créé sans mot de passe | Facilite les tests en lab | Mot de passe défini via `passwd -d` pour validation |

## Durée et publication

- Durée : environ 15 minutes
- Post LinkedIn : à venir.
