# NAS OpenMediaVault — configuration déclarée et reprise du mémoire

Fiche `21-06` — aucune valeur de mot de passe n'est publiée.

## Machine virtuelle

| Paramètre | Valeur |
|---|---|
| Nom | `nas-srv` |
| vCPU | 2 |
| RAM | 4 Go |
| Disque 1 (système) | 20 Go |
| Disque 2 (données) | 100 Go (`/dev/sdb`) |
| Réseau | NAT VMware, `192.168.20.20/24`, passerelle `192.168.20.2`, DNS `8.8.8.8` |
| Accès web | `http://192.168.20.20` — identifiant et mot de passe masqués dans le dépôt |

## Stockage

1. `Storage > Disks` : vérifier la détection de `/dev/sdb` (100 Go).
2. `Storage > File Systems > Create` : périphérique `/dev/sdb`, type `ext4`,
   label `bacula-data`, puis `Mount` et application de la configuration.
3. Point de montage interne OMV : `/srv/dev-disk-by-label-bacula-data`.

## Dossier partagé et NFS

| Paramètre | Valeur |
|---|---|
| Dossier partagé | `bacula-backup` |
| Chemin interne OMV (texte p. 33 et 48) | `/srv/dev-disk-by-label-bacula-data/backups` |
| Chemin exporté visible en capture (figures 20-21) | `/export/backups` |
| Service | NFS activé (`Services > NFS > Enable NFS server`) |
| Client autorisé | `192.168.20.10` (bacula-server uniquement) |
| Options | `rw,sync,no_subtree_check,no_root_squash` |

**Écart documenté** : les commandes du texte utilisent
`192.168.20.20:/srv/dev-disk-by-label-bacula-data/backups`, alors que `df -h`
et `/etc/fstab` sur la capture 19 montrent `192.168.20.20:/export/backups`.
Il s'agit du même partage `bacula-backup` exposé par OMV ; la ligne fstab
publiée reprend celle visible dans la capture.

## Côté bacula-server

```bash
sudo apt install -y nfs-common
sudo mkdir -p /mnt/test-nas
sudo mount -t nfs 192.168.20.20:/export/backups /mnt/test-nas
sudo touch /mnt/test-nas/test-access.txt   # test d'écriture
ls -la /mnt/test-nas/
sudo umount /mnt/test-nas
```

Montage permanent : voir `configs/fstab-montage-nfs.fstab`.
