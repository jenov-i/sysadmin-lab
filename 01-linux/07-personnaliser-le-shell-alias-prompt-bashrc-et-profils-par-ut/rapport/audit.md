# Rapport d'audit — Personnalisation du shell

Projet `01-07` · VM `srv-38` · Debian 13.2 · 1er décembre 2026

## Fiche 1 — Contexte et besoin

Un administrateur répète sans cesse les mêmes commandes (lister, mettre à
jour, afficher le réseau). Un shell non personnalisé ralentit le travail et
expose davantage à l'erreur. Le besoin est de configurer un environnement Bash
confortable et partagé : aliases utiles, prompt lisible avec couleurs, et
profils séparés entre système et utilisateur.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Hôte | `srv-38`, QEMU/KVM, 2 vCPU, 2 Gio |
| Système | Debian GNU/Linux 13.2 (trixie) |
| Compte | `sysadmin` (uid 1000), shell `/bin/bash` |
| Fichiers | `/etc/bash.bashrc`, `~/.bashrc`, `~/.bash_profile` |

## Fiche 3 — Ordre de chargement

Un shell de connexion lit `/etc/profile`, puis `~/.bash_profile`, qui source
lui-même `~/.bashrc`. Un shell non connectant lit directement `~/.bashrc`. Les
aliases sont donc centralisés dans `~/.bashrc` pour être disponibles dans les
deux cas.

## Fiche 4 — Aliases configurés

```bash
alias ls='ls --color=auto'
alias ll='ls -lhF'
alias la='ls -AlhF'
alias ..='cd ..'
alias grep='grep --color=auto'
alias update='apt-get update && apt-get upgrade -y'
alias reboot='systemctl reboot'
alias py='python3'
alias ipa='ip addr show'
```

Ces raccourcis couvrent le listing coloré, les mises à jour, le réseau et
l'usage de Python.

## Fiche 5 — Prompt PS1

```bash
PS1='\[\e[01;34m\]\u@\h\[\e[00m\]:\[\e[01;32m\]\w\[\e[00m\]\$ '
```

L'utilisateur et l'hôte apparaissent en bleu, le répertoire courant en vert.
La lisibilité est immédiate et le contexte de travail évident.

## Fiche 6 — Profil utilisateur

`~/.bash_profile` source `~/.bashrc`, ajoute les aliases `h` (history) et
`j` (jobs), et étend le `PATH` avec `~/.local/bin` pour les binaires
utilisateur (pipx, scripts locaux).

## Fiche 7 — Compte sysadmin

Le compte `sysadmin` (uid 1000, gid 1000, home `/home/sysadmin`, shell
`/bin/bash`) est créé et opérationnel ; `getent passwd sysadmin` le confirme.

## Fiche 8 — Vérification

```text
$ alias | grep -E 'll|la|update|ls='
alias la='ls -AlhF'
alias ll='ls -lhF'
alias ls='ls --color=auto'
alias update='apt-get update && apt-get upgrade -y'
```

Le prompt affiche `sysadmin@srv-38:~$` avec les couleurs escomptées. La capture
`screenshots/01-shell-prompt.png` fige ce résultat.

## Fiche 9 — Problème rencontré et correctif

Le compte créé n'avait pas de `.bashrc` personnalisé par défaut. Correctif :
création du fichier, répartition des aliases entre `/etc/bash.bashrc` (système)
et `/home/sysadmin/.bashrc` (utilisateur), puis vérification par `source`.

## Fiche 10 — Conclusion

Le shell est personnalisé de façon reproductible : aliases cohérents, prompt
coloré, profils séparés système/utilisateur. La configuration est documentée
dans les scripts et rejouable sur n'importe quelle VM Debian du parc.
