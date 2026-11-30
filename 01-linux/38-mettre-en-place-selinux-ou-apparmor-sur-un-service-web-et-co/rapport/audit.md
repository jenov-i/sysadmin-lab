# Rapport d'audit — AppArmor sur nginx

Projet `01-38` · VM `srv-38` · Debian 13.2 · 30 novembre 2026

## Fiche 1 — Contexte et besoin

Un serveur web expose du contenu statique. Sans contrôle d'accès obligatoire,
un service compromis peut lire ou modifier tout fichier accessible à son
utilisateur. Le besoin est de confiner nginx à ses seuls fichiers utiles et de
prouver qu'un débordement est bloqué puis journalisé.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Hôte | `srv-38`, QEMU/KVM, 2 vCPU, 2 Gio |
| Système | Debian GNU/Linux 13.2 (trixie), noyau 6.12 |
| Service | nginx 1.26.3, port 80/tcp, utilisateur `www-data` |
| MAC | AppArmor 4.1.0, module noyau actif |
| Profil | `/etc/apparmor.d/usr.sbin.nginx`, mode `enforce` |

## Fiche 3 — Installation

`apparmor`, `apparmor-utils` et `nginx` sont installés. Le module est actif
(`/sys/module/apparmor/parameters/enabled = Y`). `aa-status` confirme le
chargement des profils système ; aucun profil nginx n'existe par défaut sur
Debian.

## Fiche 4 — Profil initial

Le profil est volontairement minimal : abstractions de base, réseau TCP,
lecture de `/var/www/**`, écriture dans `/var/log/nginx/**`, exécution de
quelques binaires. Il ne contient ni `/etc/nginx/**` ni les capacités dont le
master nginx a besoin.

## Fiche 5 — Mise en enforce

```bash
apparmor_parser -r /etc/apparmor.d/usr.sbin.nginx
aa-status | grep -x '   nginx'
```

Le profil apparaît dans les profils en `enforce` (7 au total). Le redémarrage
de nginx échoue immédiatement : c'est la première preuve de confinement.

## Fiche 6 — Refus observés

Deux événements `apparmor="DENIED"` sont enregistrés :

```text
apparmor="DENIED" operation="open" class="file" profile="nginx"
  name="/etc/nginx/nginx.conf" requested_mask="r" denied_mask="r"

apparmor="DENIED" operation="capable" class="cap"
  profile="nginx" capability=1 capname="dac_override"
```

Le premier empêche la lecture de la configuration, le second l'écriture des
journaux par le processus.

## Fiche 7 — Analyse

`aa-logprof -f logs/apparmor-denials.log` identifie le chemin
`/etc/nginx/nginx.conf` et propose la règle `owner ... r`. En SSH non
interactif, l'outil ne peut pas poser ses questions (absence de TTY), la revue
manuelle des deux refus confirme les règles et capacités nécessaires.

## Fiche 8 — Correction

Ajouts au profil :

```text
/etc/nginx/ r,
/etc/nginx/** r,
/usr/share/nginx/** r,
/var/lib/nginx/** rw,
/run/nginx.pid rw,
/var/log/nginx/ rw,
/var/log/nginx/** rw,
capability dac_override, chown, fowner, setgid, setuid,
           net_bind_service, sys_resource, kill
```

Les journaux sont également remis à `www-data`. Le profil est rechargé avec
`apparmor_parser -r`, puis nginx redémarre.

## Fiche 9 — Validation

| Contrôle | Résultat |
|---|---|
| `systemctl is-active nginx` | `active` |
| `curl http://localhost/` | `HTTP 200` |
| `aa-status` | `nginx` en `enforce` |
| Nouveaux refus après correction | aucun (total inchangé : 2, antérieurs) |

## Fiche 10 — Risques résiduels et conclusion

Le profil reste volontairement large sur `/var/www/**` et `/etc/nginx/**` en
lecture. Une production devrait restreindre le profil au strict nécessaire,
activer `auditd` avec persistance et tester les mises à jour de nginx. Le
laboratoire démontre néanmoins la chaîne complète : confinement, refus,
journalisation, analyse et correction, avec un service toujours disponible.
