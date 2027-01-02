# Mettre en place un cluster de deux nœuds avec Pacemaker et Corosync

## Objectif

Rendre un service web hautement disponible derrière une adresse IP virtuelle,
avec deux nœuds Linux qui se surveillent. Corosync maintient l'appartenance et
le quorum, Pacemaker ordonne les ressources : l'IP virtuelle `192.168.99.100`
d'abord, puis nginx. Le service est réellement basculé d'un nœud à l'autre,
d'abord par une mise en standby contrôlée, puis par l'arrêt brutal du nœud
actif, et enfin après sa reprise.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | VMware Workstation, VMs du parc `lab-linux-03` et `lab-linux-04` |
| Système | Ubuntu 22.04.5 LTS, noyau `5.15.0-203-generic` |
| Nœuds | `lab-linux-03` = `192.168.99.13`, `lab-linux-04` = `192.168.99.14`, réseau `192.168.99.0/24` |
| Cluster | Pacemaker **2.1.2-1ubuntu3.1**, Corosync **3.1.6-1ubuntu1.2**, pcs **0.10.11-2ubuntu3** |
| Agents | resource-agents **1:4.7.0-1ubuntu7.4** (`ocf:heartbeat:IPaddr2`, `ocf:heartbeat:nginx`) |
| Service | nginx **1.18.0-6ubuntu14.25**, site `cluster42` retournant le nom du nœud actif |
| VIP | `192.168.99.100/24` portée par le nœud actif |
| Compte cluster | `hacluster` (mot de passe aléatoire généré hors dépôt, déposé en `600` puis supprimé) |

## Architecture

![Architecture du cluster Pacemaker et Corosync](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg).

Le transport est `knet` sur `ring0` (UDP 5404/5405), chiffré AES-256/SHA-256,
avec `two_node: 1`. Les nœuds se joignent par leurs adresses IPv4 explicites
(`ring0_addr: 192.168.99.13` et `.14`), et non par leur nom d'hôte. Le groupe
ordonné `WebCluster` contient :

1. `VIP` — `ocf:heartbeat:IPaddr2`, `ip=192.168.99.100 cidr_netmask=24`,
   surveillance toutes les 10 s ;
2. `Web` — `ocf:heartbeat:nginx`, `configfile=/etc/nginx/nginx.conf`,
   `httpd=/usr/sbin/nginx`, surveillance toutes les 15 s.

Le laboratoire compte deux nœuds sans fence matériel : `stonith-enabled=false`,
`no-quorum-policy=ignore` et `start-failure-is-fatal=false` sont posés pour
que le nœud survivant continue à servir le service quand l'autre disparaît.
Le fichier de configuration Corosync est conservé dans
[`configs/corosync.conf`](configs/corosync.conf), le site nginx dans
[`configs/cluster42-site.conf`](configs/cluster42-site.conf) et l'export CIB
dans [`configs/cluster-lab42-pcs-config.txt`](configs/cluster-lab42-pcs-config.txt).

## Étapes clés

1. **État initial** ([`logs/01-etat-initial-lab-linux-03.txt`](logs/01-etat-initial-lab-linux-03.txt),
   [`logs/01-etat-initial-lab-linux-04.txt`](logs/01-etat-initial-lab-linux-04.txt)) :
   aucun paquet cluster ni nginx installé, ports 5404/5405/2224/443 fermés,
   nœuds résolus par `/etc/hosts` (`192.168.99.13` et `.14`).
2. **Installation** ([`scripts/02-installer-paquets.sh`](scripts/02-installer-paquets.sh),
   [`logs/02-installation-lab-linux-03.txt`](logs/02-installation-lab-linux-03.txt),
   [`logs/02-installation-lab-linux-04.txt`](logs/02-installation-lab-linux-04.txt)) :
   `apt-get install pacemaker corosync pcs resource-agents nginx` sur les deux
   nœuds ; nginx est arrêté et désactivé (`disabled/inactive`) pour être piloté
   par le cluster ; le compte `hacluster` et le groupe `haclient` sont créés.
3. **Préparation de pcsd** ([`scripts/03-configurer-hacluster.sh`](scripts/03-configurer-hacluster.sh),
   [`logs/03-preparation-lab-linux-03.txt`](logs/03-preparation-lab-linux-03.txt),
   [`logs/03-preparation-lab-linux-04.txt`](logs/03-preparation-lab-linux-04.txt)) :
   mot de passe de `hacluster` changé via stdin (`chpasswd -c SHA512`), `pcsd`
   actif et en écoute sur `2224/tcp`.
4. **Site web** ([`scripts/04-deployer-site-web.sh`](scripts/04-deployer-site-web.sh),
   [`logs/04-site-web-lab-linux-03.txt`](logs/04-site-web-lab-linux-03.txt),
   [`logs/04-site-web-lab-linux-04.txt`](logs/04-site-web-lab-linux-04.txt)) :
   `/etc/nginx/sites-available/cluster42` sert `cluster-lab42 - noeud actif:
   $hostname - VIP 192.168.99.100` sur `/` et `OK $hostname` sur `/health` ;
   `nginx -t` est valide sur les deux nœuds.
5. **Nettoyage et création du cluster**
   ([`scripts/05a-nettoyer-cluster-par-defaut.sh`](scripts/05a-nettoyer-cluster-par-defaut.sh),
   [`logs/05a-nettoyage-lab-linux-03.txt`](logs/05a-nettoyage-lab-linux-03.txt),
   [`logs/05a-nettoyage-lab-linux-04.txt`](logs/05a-nettoyage-lab-linux-04.txt),
   [`scripts/05-creer-cluster.sh`](scripts/05-creer-cluster.sh),
   [`logs/05-creation-cluster.txt`](logs/05-creation-cluster.txt)) : les paquets
   Ubuntu créent au démarrage un cluster local `debian` à un nœud ; il est
   détruit, puis `pcs cluster setup cluster-lab42 lab-linux-03
   addr=192.168.99.13 lab-linux-04 addr=192.168.99.14 --start --enable` forme
   le cluster à deux nœuds. Les propriétés `stonith-enabled=false`,
   `no-quorum-policy=ignore` et `start-failure-is-fatal=false` sont posées.
   Les deux nœuds sont `Online` avec le DC `lab-linux-03`.
6. **Ressources** ([`scripts/06-configurer-ressources.sh`](scripts/06-configurer-ressources.sh),
   [`logs/06-ressources.txt`](logs/06-ressources.txt)) : création de `VIP`
   (`ocf:heartbeat:IPaddr2`) et `Web` (`ocf:heartbeat:nginx`), regroupées et
   ordonnées dans `WebCluster`. Les deux ressources démarrent sur
   `lab-linux-03` ; `ens33` porte alors `192.168.99.100/24`.
7. **Service** ([`scripts/07-tester-service.sh`](scripts/07-tester-service.sh),
   [`logs/07-service.txt`](logs/07-service.txt)) : trois requêtes HTTP
   consécutives sur la VIP répondent `cluster-lab42 - noeud actif:
   lab-linux-03 - VIP 192.168.99.100`, `/health` répond `OK lab-linux-03`,
   nginx écoute sur `0.0.0.0:80` et `[::]:80`.
8. **Basculement contrôlé** ([`scripts/08-tester-basculement.sh`](scripts/08-tester-basculement.sh),
   [`logs/08-basculement.txt`](logs/08-basculement.txt)) :

   | Étape | Action | Résultat |
   |---|---|---|
   | 1 | `pcs node standby lab-linux-03` | VIP et Web passent sur `lab-linux-04` en ~4 s ; curl répond `noeud actif: lab-linux-04` |
   | 2 | `pcs node unstandby lab-linux-03` | la ressource reste sur `lab-linux-04` (pas de retour automatique) |
   | 3 | `pcs node standby lab-linux-04` | retour sur `lab-linux-03` en ~4 s |
   | 4 | `pcs node unstandby lab-linux-04` | état nominal rétabli, les deux nœuds `Online` |

9. **Crash du nœud actif** ([`bin/vmrun` arrêt `hard` de `lab-linux-03`],
   [`scripts/09-apres-crash.sh`](scripts/09-apres-crash.sh),
   [`logs/09-apres-crash-lab-linux-04.txt`](logs/09-apres-crash-lab-linux-04.txt)) :
   le 03 est arrêté brutalement. Côté 04, le lien KNET tombe à 07:58:24, le
   token TOTEM expire à 07:58:25, le membre 1 est perdu à 07:58:29, puis VIP
   et Web démarrent sur `lab-linux-04` à 07:58:30 (`Result of start operation
   ... ok`). Curl sur la VIP répond `noeud actif: lab-linux-04` en ~6 s.
10. **Reprise et retour nominal** ([`scripts/10-retour-nominal.sh`](scripts/10-retour-nominal.sh),
    [`logs/10-retour-nominal.txt`](logs/10-retour-nominal.txt)) : `lab-linux-03`
    redémarre, retrouve les deux nœuds `Online`, mais la ressource reste sur
    `lab-linux-04` ; un standby temporaire de `.14` la ramène sur `.13` en ~4 s.
    La configuration CIB finale est intacte (`WebCluster : VIP puis Web` sur
    `lab-linux-03`).
11. **Nettoyage et persistance** ([`scripts/16-nettoyage-et-persistance.sh`](scripts/16-nettoyage-et-persistance.sh),
    [`logs/11-nettoyage-lab-linux-03.txt`](logs/11-nettoyage-lab-linux-03.txt),
    [`logs/11-nettoyage-lab-linux-04.txt`](logs/11-nettoyage-lab-linux-04.txt)) :
    mot de passe temporaire supprimé, `corosync`, `pacemaker` et `pcsd`
    `enabled/active`, `corosync-cfgtool -s` montre les nœuds 1 et 2 connectés,
    `authkey` en `400 root:root`, `crm_verify -L` sans erreur, curl sur la VIP
    répond toujours `noeud actif: lab-linux-03`.

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![cluster](screenshots/01-cluster-et-noeuds.png) | Paquets installés (`pacemaker 2.1.2-1ubuntu3.1`, `corosync 3.1.6-1ubuntu1.2`, `pcs 0.10.11-2ubuntu3`, `resource-agents 1:4.7.0-1ubuntu7.4`), services `enabled/active`, anneaux Corosync sur `192.168.99.13`/`.14` avec `two_node: 1`, les deux nœuds `Online` et les propriétés du cluster |
| ![ressources](screenshots/02-ressources-vip-nginx.png) | Groupe ordonné `WebCluster` : `VIP (ocf:heartbeat:IPaddr2)` puis `Web (ocf:heartbeat:nginx)` sur `lab-linux-03`, attributs et intervalles de surveillance, `ens33` portant `.13` et `.100`, nginx maître + 2 workers, réponses HTTP 200 et `OK lab-linux-03` |
| ![basculement](screenshots/03-basculement-standby.png) | Journal Pacemaker réel du 07:57:54 au 07:58:12 : arrêt de Web/VIP sur `.13`, démarrage sur `.14`, puis retour sur `.13` lors du standby de `.14` ; situation finale sur `lab-linux-03` |
| ![crash](screenshots/04-crash-et-reprise.png) | Journal Corosync et Pacemaker de `lab-linux-04` après le crash de `.13` : lien KNET coupé, token TOTEM expiré, membre 1 perdu, quorum maintenu sur 1 nœud, `Actions: Start VIP/Web (lab-linux-04)` et démarrages `ok` |
| ![nominal](screenshots/05-retour-nominal.png) | État final : deux nœuds `Online`, `WebCluster` sur `lab-linux-03`, curl `noeud actif: lab-linux-03`, VIP sur `ens33`, services `enabled/active`, `authkey 400 root:root` |

Journaux et preuves :

- [`logs/01-etat-initial-lab-linux-03.txt`](logs/01-etat-initial-lab-linux-03.txt)
  et [`logs/01-etat-initial-lab-linux-04.txt`](logs/01-etat-initial-lab-linux-04.txt)
  — état initial des deux nœuds.
- [`logs/02-installation-lab-linux-03.txt`](logs/02-installation-lab-linux-03.txt)
  et [`logs/02-installation-lab-linux-04.txt`](logs/02-installation-lab-linux-04.txt)
  — paquets, versions, agents, comptes créés.
- [`logs/03-preparation-lab-linux-03.txt`](logs/03-preparation-lab-linux-03.txt)
  et [`logs/03-preparation-lab-linux-04.txt`](logs/03-preparation-lab-linux-04.txt)
  — `pcsd` actif et port 2224.
- [`logs/04-site-web-lab-linux-03.txt`](logs/04-site-web-lab-linux-03.txt)
  et [`logs/04-site-web-lab-linux-04.txt`](logs/04-site-web-lab-linux-04.txt)
  — site nginx déployé et testé.
- [`logs/05a-nettoyage-lab-linux-03.txt`](logs/05a-nettoyage-lab-linux-03.txt)
  et [`logs/05a-nettoyage-lab-linux-04.txt`](logs/05a-nettoyage-lab-linux-04.txt)
  — destruction du cluster local par défaut.
- [`logs/05-creation-cluster.txt`](logs/05-creation-cluster.txt) — création,
  démarrage, propriétés et configuration CIB.
- [`logs/06-ressources.txt`](logs/06-ressources.txt) — VIP, Web, groupe ordonné.
- [`logs/07-service.txt`](logs/07-service.txt) — service web derrière la VIP.
- [`logs/08-basculement.txt`](logs/08-basculement.txt) — cycle standby complet.
- [`logs/09-apres-crash-lab-linux-04.txt`](logs/09-apres-crash-lab-linux-04.txt)
  — constat après arrêt brutal de `lab-linux-03`.
- [`logs/10-retour-nominal.txt`](logs/10-retour-nominal.txt) — reprise du nœud
  et bascule contrôlée de retour.
- [`logs/11-nettoyage-lab-linux-03.txt`](logs/11-nettoyage-lab-linux-03.txt)
  et [`logs/11-nettoyage-lab-linux-04.txt`](logs/11-nettoyage-lab-linux-04.txt)
  — nettoyage, validations et état final.

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| `pcs cluster setup` refusait les deux nœuds : « The host seems to be in a cluster already » | Les paquets Ubuntu `corosync`/`pacemaker` démarrent un cluster local par défaut (`Cluster name: debian`) à un seul nœud au premier démarrage | [`scripts/05a-nettoyer-cluster-par-defaut.sh`](scripts/05a-nettoyer-cluster-par-defaut.sh) : `pcs cluster destroy` puis arrêt/désactivation et suppression de `corosync.conf` sur les deux nœuds |
| Corosync ne formait pas le cluster : `host: 2 has no active links`, `Stack: unknown`, nœuds `OFFLINE` | Les nœuds étaient déclarés par leur nom ; `/etc/hosts` résolvait d'abord `127.0.1.1`, si bien que Corosync écoutait sur la boucle (`local addr: 127.0.1.1`) | Adresses explicites dans `pcs host auth ... addr=192.168.99.13` et `pcs cluster setup ... addr=...` ; `ring0_addr` pointe sur les IP du réseau `192.168.99.0/24` |
| Le premier script de création s'arrêtait sur `No addresses specified` puis `--name`/`--force` non supportés | Syntaxe de `pcs 0.10.11` différente des versions récentes : `pcs cluster setup <nom> <nœuds> --start --enable`, et `pcs cluster destroy` sans `--force` | Scripts adaptés à la syntaxe installée |
| `pcs resource create Web systemd:nginx` impossible | L'agent `systemd` n'est pas fourni par `resource-agents` sur Ubuntu 22.04 (seul `ocf:heartbeat:nginx` est présent) | Agent `ocf:heartbeat:nginx` avec `configfile=/etc/nginx/nginx.conf` et `httpd=/usr/sbin/nginx` |
| `chpasswd: line 1: missing new password` | `chpasswd` attend `utilisateur:motdepasse` sur stdin, un mot de passe seul ne suffit pas | `printf 'hacluster:%s\n' "$(tr -d '\r\n' < $PASSFILE)" \| chpasswd -c SHA512` |
| Le premier `pcs status` juste après `cluster setup` affichait encore les nœuds `OFFLINE` | L'élection du DC et l'établissement du quorum prennent une vingtaine de secondes après le démarrage de Corosync | Boucle d'attente dans [`scripts/05-creer-cluster.sh`](scripts/05-creer-cluster.sh) (jusqu'à 90 s) avant de lire l'état |
| La première capture écran coupait la ligne de titre | Le script d'affichage dépassait la hauteur utile de la console 800×600 | Scripts d'affichage condensés, captures refaites et relues |

## Durée et publication

- Exécution réelle : 2027-01-02 de 07:49 à 08:04 UTC (environ 15 minutes),
  rédaction et captures comprises environ 25 minutes.
- VMs `lab-linux-03` et `lab-linux-04` restaurées sur l'instantané
  `base-propre-2026-11-15` et éteintes en fin de séance.
- Post LinkedIn : à venir.
