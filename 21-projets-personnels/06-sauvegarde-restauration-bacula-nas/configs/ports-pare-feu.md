# Pare-feu et ports — bacula-server et client-server

Repris du mémoire (p. 50-51). Réseau de laboratoire NAT `192.168.20.0/24` ;
aucun service n'est exposé au-delà du réseau virtuel.

| Service | Hôte | Port TCP | Usage |
|---|---|---|---|
| Bacula Director | `192.168.20.10` | 9101 | `bconsole` et échanges Director |
| Bacula File Daemon | `192.168.20.30` | 9102 | sauvegarde et restauration du client |
| Bacula Storage Daemon | `192.168.20.10` | 9103 | écriture des volumes sur le NAS |
| NFS | `192.168.20.20` | 2049 (et RPC) | partage `bacula-backup` réservé à `192.168.20.10` |

Commande UFW appliquée sur `client-server` (p. 50) :

```bash
sudo ufw allow from 192.168.20.10 to any port 9102 proto tcp
sudo ufw status
```

Vérification des ports en écoute sur `bacula-server` (p. 51) :

```bash
sudo ss -tlnp | grep -E '9101|9102|9103'
```
