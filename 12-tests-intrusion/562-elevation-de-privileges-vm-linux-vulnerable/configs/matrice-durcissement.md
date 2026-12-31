# Matrice de durcissement — projet 12-562

Vulnérabilités volontairement introduites sur `lab-linux-04` (VM jetable) et
correctifs appliqués/validés par `scripts/07-corriger-et-verifier.sh`.

| # | Configuration vulnérable | Portée | Correctif vérifié |
|---|---|---|---|
| 1 | `chmod u+s /usr/bin/find` | `-rwsr-xr-x root:root` | `chmod u-s /usr/bin/find` — `find` redevient `-rwxr-xr-x` |
| 2 | `/etc/sudoers.d/90-soc-awk` : `stagiaire ALL=(ALL) NOPASSWD: /usr/bin/awk` | sudo sans mot de passe | suppression du fichier, `visudo -cf /etc/sudoers` OK |
| 3 | `setcap cap_dac_read_search+ep /usr/bin/tar` | lecture de tout fichier | `setcap -r /usr/bin/tar`, `getcap` vide |
| 4 | `/opt/soc-tools/backup.sh` en `stagiaire:stagiaire` 775 + `/etc/cron.d/soc-backup` | exécution root toutes les 60 s | suppression du cron, `chown -R root:root`, `chmod 755` |

## Règle d'or

Aucun binaire interpréteur ou outil à fonctionnalité d'exécution (`find`, `awk`,
`less`, `vim`, `python`, `perl`, `tar`, `cp`, etc.) ne doit porter SUID root,
une capacité dangereuse (`cap_dac_read_search`, `cap_setuid`, `cap_setgid`,
`cap_sys_admin`) ou être autorisé sans contrôle dans sudo. Les tâches root ne
doivent jamais exécuter de script ou d'unité modifiable par un compte non
privilégié.

## Vérifications de contrôle

```bash
find / -xdev -perm -4000 -type f 2>/dev/null
getcap -r / 2>/dev/null
sudo -l
ls -l /etc/cron.d /etc/cron.* /opt
```
