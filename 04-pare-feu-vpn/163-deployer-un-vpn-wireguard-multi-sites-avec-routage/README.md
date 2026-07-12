# Déployer un VPN WireGuard multi-sites avec routage

## Objectif

Relier quatre sites distants par un tunnel WireGuard en maillage, chacun
exposant son propre réseau local (LAN simulé par un namespace réseau), et faire
transiter le trafic d'un site à l'autre par le VPN. Le projet prouve le routage
inter-sites de bout en bout : ping d'un hôte LAN à l'autre et accès HTTP au
serveur de chaque site à travers le tunnel, sans exposer les LAN sur le réseau
physique.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | VMware Workstation 25 (réseau `vmnet8`, 192.168.99.0/24) |
| Systèmes | Ubuntu 22.04.5 LTS (4 VM) |
| Transport | UDP 51820 sur 192.168.99.0/24 |
| Tunnel | `wg0` 10.10.0.0/24 (clés ed25519) |
| Sites | LAN 10.10.1.0/24 à 10.10.4.0/24 (veth + namespace `hote`) |

## Architecture

![Schéma de l'architecture](schemas/architecture.png)

| Site | VM | IP transport | wg0 | LAN | Hôte LAN |
|---|---|---|---|---|---|
| A | `lab-linux-01` | 192.168.99.11 | 10.10.0.1 | 10.10.1.0/24 | 10.10.1.10 |
| B | `lab-linux-02` | 192.168.99.12 | 10.10.0.2 | 10.10.2.0/24 | 10.10.2.10 |
| C | `lab-linux-03` | 192.168.99.13 | 10.10.0.3 | 10.10.3.0/24 | 10.10.3.10 |
| D | `lab-linux-04` | 192.168.99.14 | 10.10.0.4 | 10.10.4.0/24 | 10.10.4.10 |

Chaque nœud a trois pairs. Pour un pair, `AllowedIPs` couvre son adresse de
tunnel `/32` **et** le LAN de son site `/24` : le trafic vers un LAN distant
part donc dans le tunnel, et le retour est accepté.

## Étapes clés

1. **Clés et interface** : `scripts/01-installer-wireguard.sh` installe
   WireGuard, active `ip_forward` et génère la clé du nœud.
2. **Maillage** : `scripts/02-activer-noeud.sh` injecte la clé privée locale
   dans la configuration du nœud (`configs/wg0-lab-linux-0N.conf.example`) sans
   jamais la faire sortir de la machine, puis active `wg-quick@wg0`.
3. **LAN du site** : `scripts/site-lan-up.sh` (appelé en `PostUp`) crée un
   namespace `hote`, un lien veth et l'hôte `10.10.X.10` derrière le routeur
   `10.10.X.1`.
4. **Transit** : Docker positionne `FORWARD` en `DROP` sur `lab-linux-01` ;
   des règles iptables explicites autorisent `veth-site ↔ wg0` et `wg0 ↔ wg0`.
5. **Service** : `scripts/03-deployer-site-web.sh` publie un site sur
   `10.10.X.10:8080`, joignable uniquement via le tunnel.

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![Tests inter-sites](screenshots/01-tests-inter-sites.png) | Depuis l'hôte du site A (10.10.1.10) : ping des hôtes .2.10/.3.10/.4.10 et récupération du contenu HTTP de chaque site |
| ![Nœuds](screenshots/02-noeuds-wireguard.png) | Les 4 nœuds : `wg-quick@wg0` actif, routes des LAN distants via `wg0`, pairs et handshakes |

Extraits réels :

```text
10.10.1.10 -> 10.10.2.10 : rtt min/avg/max/mdev = 1.361/1.720/2.080/0.359 ms
10.10.1.10 -> 10.10.3.10 : rtt min/avg/max/mdev = 1.177/1.600/2.023/0.423 ms
10.10.1.10 -> 10.10.4.10 : rtt min/avg/max/mdev = 0.822/1.333/1.844/0.511 ms

--- http://10.10.3.10:8080/ ---
<h1>Site lab-linux-03</h1><p>Hote 10.10.3.10 du reseau local, joignable via WireGuard.</p>
```

Route typique sur le site A :

```text
10.10.2.0/24 dev wg0 scope link
10.10.3.0/24 dev wg0 scope link
10.10.4.0/24 dev wg0 scope link
```

Journaux bruts : [`logs/01-tests-inter-sites.txt`](logs/01-tests-inter-sites.txt),
[`logs/02-verification-noeuds.txt`](logs/02-verification-noeuds.txt). Détail
complet dans [`rapport/audit.md`](rapport/audit.md).

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| Ping inter-sites à 100 % de perte alors que les handshakes passaient | Docker met la chaîne `FORWARD` en `DROP` sur `lab-linux-01` | Règles iptables explicites `veth-site ↔ wg0` (et `wg0 ↔ wg0`) insérées en tête |
| Hôte de site injoignable malgré le tunnel | Un hôte LAN ne peut être simulé par une simple adresse sur `lo` | Namespace réseau + veth : l'hôte a son propre routage et passe par le routeur du site |
| `sudo` refusé sur `lab-linux-04` | Clé et `NOPASSWD` non encore déployés sur cette VM | Mise en place de la clé publique et de la règle sudoers comme sur les autres |
| Config exposant la clé privée dans le dépôt | Clé privée propre à chaque machine | Modèles `.example` avec marqueur, substitution locale par `02-activer-noeud.sh` |

## Durée et publication

- Durée : environ 50 minutes
- Post LinkedIn : à venir.
