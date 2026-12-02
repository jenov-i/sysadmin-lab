# Parc de virtualisation — état des lieux

> Relevé du **2026-11-15**, après uniformisation complète du parc VMware Workstation,
> complété le **2026-11-16** par la configuration des deux VM Windows.
> Toutes les valeurs de ce document ont été mesurées sur les machines, pas recopiées
> d'une fiche d'installation.

## 1. Inventaire

Hôte : 12 cœurs, 15,6 Go de RAM, 241 Go libres sur `/`, VMware Workstation 17
(`vmrun` 1.17, API 25219725).

| VM | Rôle réel | OS | vCPU / RAM | Disque (libre) | IP | Origine |
|---|---|---|---|---|---|---|
| `lab-linux-01` | serveur polyvalent : Docker (`loba-db`, `loba-minio`), Apache, Bind9 (zone `m1.lab`) | Ubuntu 22.04.5 LTS | 2 / 3 Go | 28 Go (17 Go) | 192.168.99.11 | ex `srv-linux` |
| `lab-linux-02` | supervision : Nagios Core 4 + Apache | Ubuntu 22.04.5 LTS | 2 / 3 Go | 28 Go (19 Go) | 192.168.99.12 | ex `nagios-srv` |
| `lab-linux-03` | nœud vierge (SSH seul) | Ubuntu 22.04.5 LTS | 2 / 2 Go | 9,8 Go (6,1 Go) | 192.168.99.13 | ex `vm3` |
| `lab-linux-04` | nœud vierge (SSH seul) | Ubuntu 22.04.5 LTS | 2 / 2 Go | 9,8 Go (6,1 Go) | 192.168.99.14 | ex `vm4` |
| `lab-win-01` | Windows Server 2022 Standard (Server Core) : futur contrôleur de domaine | Windows 10.0.20348 | 2 / 4 Go | 20 Go | 192.168.99.21 | ex `WinServer_2022` |
| `lab-win-02` | Windows 10 Professionnel : poste client du domaine | Windows 10.0.19045 | 2 / 4 Go | 20 Go | 192.168.99.22 | ex `pc-w10` |

Les quatre VM Linux tournent sur du stockage VMDK unique (pas de LVM sur plusieurs
disques). Le compte `test` (mot de passe de lab, non publié) dispose de `sudo`, et ma clé publique
`~/.ssh/id_ed25519` est installée : accès `ssh test@192.168.99.1X` sans mot de passe.

Côté Windows, la même logique de compte d'exploitation s'applique : `jenos` sur
`lab-win-01` et `client1` sur `lab-win-02`, tous deux administrateurs locaux avec
auto-connexion, plus l'`Administrateur` intégré réactivé. Le mot de passe commun
du parc Windows est défini localement et n'est pas publié (la stratégie Windows refuse les mots de passe d'un
seul caractère). Les preuves (état, réseau, captures) sont dans `proof/windows/`.

## 2. Schéma de nommage et d'adressage

```
lab-linux-01 .11   lab-linux-02 .12   lab-linux-03 .13   lab-linux-04 .14
lab-win-01   .21   lab-win-02   .22

réseau   192.168.99.0/24 (vmnet8, NAT VMware)
passerelle 192.168.99.2      DHCP vmnet8 : .128 → .254
DNS      192.168.99.2 puis 1.1.1.1
```

Les adresses fixes sont volontairement **hors de la plage DHCP** (`.128–.254`), donc
aucun conflit possible avec une VM créée à la volée.

Côté invité, un seul fichier réseau subsiste : `/etc/netplan/01-lab.yaml`
(renderer `networkd`, `dhcp4: false`). Les anciens `50-cloud-init.yaml`,
`net-conf.yaml` et `net-conf.yaml.save` ont été supprimés et cloud-init est neutralisé
par `/etc/cloud/cloud.cfg.d/99-disable-network-config.cfg`. Les six noms sont
résolvables sur chaque VM via le bloc `# --- parc lab (2026-11-15) ---` de `/etc/hosts`.

Le serveur Bind9 de `lab-linux-01` sert la zone `m1.lab` : enregistrements
`lab-linux-0X` / `lab-win-0X` à jour, et les anciens noms (`srv-linux`, `nagios-srv`,
`pc-w10`) conservés en CNAME pour que les captures et documents antérieurs restent
cohérents.

## 3. Ce qui a été fait ce jour

1. **Renommage uniforme** des six VM (dossier, `.vmx`, `displayname`, `hostname`).
2. **IP statiques** appliquées et testées sur les quatre VM Linux (matrice de `ping`
   complète, 4×4 OK).
3. **Netplan unifié** + cloud-init réseau désactivé.
4. **Nagios** : hôtes renommés (`lab-linux-01`, `lab-linux-02`), adresses corrigées,
   `check_dns`, `check_http`, `check_ssh` vérifiés à la main (OK). Les postes Windows
   sont sortis de la supervision (VM éteintes à ce moment-là, projets Windows en pause).
5. **Bind9** : zone `m1.lab` réécrite (série `2026111501`), `named-checkzone` OK,
   résolution vérifiée.
6. **Espace disque récupéré** : les VM `lab-linux-01` et `-02` avaient 14 Go de VG
   non alloués ; `lvextend -l +100%FREE` + `resize2fs` → racine passée de 14 Go à
   28 Go (17 et 19 Go libres) sans rien supprimer.
7. **Verrous orphelins** (`.lck`) des anciens noms supprimés.
8. **Snapshot de base** `base-propre-2026-11-15` pris sur les **six** VM, à l'arrêt,
   après toutes les modifications.
9. **Réglage de capacité** : `lab-linux-01` 1 → 2 vCPU, `lab-linux-03`/`-04` 4 → 2 Go
   de RAM. Le snapshot reste valable (il ne fige que les disques, pas le matériel).

### 2026-11-16 — configuration des deux VM Windows

10. **`lab-win-01`** (Server Core) : nom `LAB-WIN-01`, IP `.21/24`, passerelle et DNS
    `.2` + `1.1.1.1`, fuseau `W. Central Africa Standard Time`, ICMP entrant autorisé,
    RDP actif (3389 en écoute), auto-connexion `jenos`.
11. **`lab-win-02`** (Windows 10 Pro) : nom `LAB-WIN-02`, IP `.22/24`, mêmes
    passerelle, DNS, fuseau, pare-feu et RDP, auto-connexion `client1`.
12. **Comptes** : `jenos` et `Administrateur` sur `.21`, `client1` et `Administrateur`
    sur `.22`, tous avec le mot de passe de lab et « mot de passe n'expire jamais ».
    L'`Administrateur` intégré, désactivé d'origine, a été réactivé hors ligne
    (`chntpw` sur le SAM monté via qemu-img/ntfs-3g), puis son mot de passe a été
    fixé en session (l'outil hors ligne ne sait que vider un mot de passe).
13. **Contrôle croisé** : `lab-linux-01` joint les deux Windows (`ping` 3/3, TCP 3389
    ouvert, résolution `lab-win-01`/`lab-win-02`), et les deux Windows se joignent
    mutuellement ainsi que `.11`.
14. **Réparation hors ligne** : pour `lab-win-02`, le disque a été converti
    (vmdk → raw), la partition montée en écriture avec `ntfs-3g` après arrêt propre,
    éditée avec `chntpw`, réinjectée puis reconvertie en vmdk. Le disque d'origine
    est conservé (`~/vmware/lab-win-02/pc-w10-disk1-original.vmdk`).

## 4. Budget RAM et règle d'allumage

| Configuration | RAM invités | + hôte (~3,2 Go) | Verdict |
|---|---|---|---|
| 1 VM | 2–3 Go | 5–6 Go | confortable |
| 2 VM | 5–6 Go | 8–9 Go | **configuration de travail par défaut** |
| 3 VM | 7–8 Go | 10–11 Go | confortable |
| 4 VM (parc complet) | 10 Go | 13,2 Go | possible depuis le réglage du 2026-11-15 |

**Règle retenue : aucune VM ne reste allumée en permanence.** Chaque projet démarre
le strict nécessaire, puis tout est arrêté. Les deux VM Windows sont désormais
configurées : un projet AD démarre `lab-win-01` + `lab-win-02` (8 Go invités, ~11 Go
avec l'hôte), ce qui reste dans le budget. Un projet Linux se contente des VM Linux.

Réglage appliqué le 2026-11-15 : `lab-linux-03` et `-04` ramenés de 4 à 2 Go, et
`lab-linux-01` passé de 1 à 2 vCPU (il n'en avait qu'un, ce qui bridait les tests de
base de données). Le parc complet tient maintenant dans 10 Go : un laboratoire à
4 nœuds (routage, Kubernetes, réplication) devient possible. Vérifié au redémarrage :
`nproc` = 2 sur `-01`, 2 Go visibles sur `-03`, services Bind9/Apache/Docker toujours
actifs.

## 5. VM nécessaires, famille de projets par famille

| Catégorie | VM essentielles | RAM | Remarque |
|---|---|---|---|
| 01 Administration Linux | 1 VM (`-01` ou VM QEMU jetable) | 3 Go | `01-25` NFS, `01-42` Pacemaker, `01-43` DRBD → `-01` + `-03` |
| 02 Windows / AD | `lab-win-01` (futur DC) + `lab-win-02` (client) | 8 Go | configurées le 2026-11-16 ; AD/DHCP/cluster restent à faire |
| 03 Réseaux | 2 à 3 VM (`-03`, `-04` en routeurs FRRouting + `-01` client) | 5–8 Go | OSPF 4 routeurs et GNS3/EVE-NG demandent des VM en plus |
| 04 Pare-feu / VPN | 2 VM (pare-feu + client) | 7 Go | site-à-site (`04-164`, `04-194`) → 4 VM ; **aucune VM pare-feu n'existe encore** |
| 05 Supervision | `-02` (superviseur) + 1 cible | 5 Go | Zabbix HA (`05-238`) et K8s (`05-241`) → 3 VM |
| 06 Virtualisation | 1 VM (Proxmox simple) | 2–3 Go | cluster 3 nœuds (`06-261`) = 7 Go, désormais jouable |
| 07 Sauvegarde / PRA | `-01` (source) + `-03` (cible) | 7 Go | rsync, réplication, Keepalived/HAProxy |
| 08 Services réseau | 2 VM (serveur + client) | 6–7 Go | DNS maître/esclave `08-366`, MariaDB `08-375`, HA `08-389` → 3 VM |
| 09 VoIP | 2 VM (Asterisk + client SIP) | 6 Go | softphone sur `-04`, Wireshark sur le client |
| 10 Identité / PKI | 1 à 2 VM | 3–7 Go | OpenLDAP, CA deux niveaux (`10-471`), TACACS+ |
| 11 SOC défensif | 2 à 3 VM (SIEM + cible + attaquant) | 7–8 Go | Wazuh/Suricata sont gourmands : SIEM sur `-02` (3 Go) |
| 12 Pentest éthique | 2 VM (attaquant + cible) | 7 Go | **Kali non installée** → à créer, ou outils sur Debian |
| 13 Cloud public | 0 VM locale | 0 Go | compte cloud requis ; substitutions locales (LocalStack, MinIO) sur `-01` |
| 14 Conteneurs / K8s | 1 VM (Docker seul) → 3 VM (cluster k3s) | 3 → 7 Go | `-02` maître + `-03`/`-04` workers |
| 15 Scripting / dev | 1 VM | 3 Go | rien de spécifique |
| 16 Bases de données | 1 VM, 2 pour la réplication | 3–7 Go | `-01` primaire + `-02` réplica |
| 17 Gouvernance | 0 VM | 0 Go | livrables documentaires |
| 18 Veille | 0 VM | 0 Go | livrables documentaires |
| 19 Certifications | 0 à 1 VM | 3 Go | selon l'examen visé |
| 20 Visibilité pro | 0 VM | 0 Go | livrables documentaires |

Résumé pour l'extinction : **rien à laisser tourner**. Ce qui doit rester disponible
en priorité, ce sont `lab-linux-01` et `lab-linux-02` (les deux seules VM avec des
services configurés) ; `-03` et `-04` sont des nœuds jetables qu'on allume au besoin.

## 6. Matériel manquant (à créer avant les projets concernés)

- **VM pare-feu** (pfSense/OPNsense, ~1 Go de RAM) pour les catégories 03 et 04 :
  sans elle, les projets « pare-feu entre VLAN », « VPN site-à-site » et « CARP »
  ne peuvent pas être prouvés.
- **VM attaquante** (Kali, ~2 Go) pour les catégories 11 et 12.
- **Images IOS / EVE-NG** pour les projets Cisco (`03-128`, `03-129`) : sinon ils
  restent `blocked`.
- Pour la catégorie 06, la virtualisation imbriquée doit être autorisée
  (`vhv.enable = "TRUE"` dans le `.vmx`) avant d'installer Proxmox dans une VM.

## 7. Mode d'emploi

```bash
cd ~/vmware
vmrun -T ws list                                   # VM allumées
vmrun -T ws start lab-linux-03/lab-linux-03.vmx nogui
vmrun -T ws stop  lab-linux-03/lab-linux-03.vmx soft
vmrun -T ws listSnapshots lab-linux-01/lab-linux-01.vmx
vmrun -T ws revertToSnapshot lab-linux-01/lab-linux-01.vmx base-propre-2026-11-15
```

Le `.vmx` doit commencer par `#!/usr/bin/vmware` : insérer une ligne avant ce shebang
rend la VM non ouvrable (« Cannot read the virtual machine configuration file »).

## 8. Prochaine étape

Projets restants : les projets Linux mono-VM en QEMU jetable (`srv-debian13`) ne
mobilisent aucune VM du parc. La catégorie 02 (Windows / AD) est désormais jouable :
les deux VM répondent, il reste à installer les rôles (AD DS sur `lab-win-01`,
jointure de `lab-win-02`). Premier projet Windows à écrire : promotion du contrôleur
de domaine, puis jonction du client.
