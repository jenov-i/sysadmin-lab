# Rapport d'audit — VPN WireGuard multi-sites avec routage

Projet `04-163` · VM `lab-linux-01` à `lab-linux-04` · Ubuntu 22.04.5 · 1er décembre 2026

## Fiche 1 — Contexte et besoin

Quatre sites doivent échanger des données sans exposer leurs réseaux locaux sur
le réseau d'interconnexion. Le besoin est un tunnel chiffré point à point, une
topologie maillée tolérante à la panne d'un lien, et un routage des LAN de
chaque site à travers le VPN. WireGuard, léger et audité, répond au besoin sans
PKI lourde : chaque nœud possède une paire de clés ed25519.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Hyperviseur | VMware Workstation 25, réseau `vmnet8` |
| Transport | 192.168.99.0/24, UDP 51820 |
| Tunnel | 10.10.0.0/24 |
| Sites | 10.10.1.0/24 à 10.10.4.0/24 |
| Systèmes | Ubuntu 22.04.5 LTS, noyau 5.15 |
| Outils | WireGuard 1.0.20210914, iproute2, iptables, netns |

## Fiche 3 — Plan d'adressage

| Site | VM | Transport | wg0 | LAN | Hôte |
|---|---|---|---|---|---|
| A | lab-linux-01 | .11 | 10.10.0.1 | 10.10.1.0/24 | 10.10.1.10 |
| B | lab-linux-02 | .12 | 10.10.0.2 | 10.10.2.0/24 | 10.10.2.10 |
| C | lab-linux-03 | .13 | 10.10.0.3 | 10.10.3.0/24 | 10.10.3.10 |
| D | lab-linux-04 | .14 | 10.10.0.4 | 10.10.4.0/24 | 10.10.4.10 |

Chaque nœud connaît les trois autres par leur clé publique, leur endpoint
(192.168.99.X:51820) et leurs réseaux.

## Fiche 4 — Génération et protection des clés

`wg genkey` produit la clé privée dans `/etc/wireguard/private.key` (600 root),
`wg pubkey` en dérive la clé publique. Les clés privées ne quittent jamais leur
machine : les fichiers du dépôt sont des modèles `.example` contenant le
marqueur `<CLE_PRIVEE_DU_NOEUD>`, remplacé localement au déploiement.

```text
lab-linux-01  gX2tR/vEL9sIgzeOqXj5Cwn6RMb0mmFfCmw8Ixf+rwQ=
lab-linux-02  Y9cXq3pNUyZamNxcBpIb6zea4XkU85ndkI6Y0DsZnS8=
lab-linux-03  zZQFVs/B/m65eGLxXyWuDIKsnxhZfoz3YTxhOru7BSE=
lab-linux-04  OoP/gaEGSH6WHfW3M9TiuZiTvyKUZSC2bgkmBoLtbFQ=
```

## Fiche 5 — Configuration du maillage

Chaque interface `wg0` porte l'adresse 10.10.0.X/24 et écoute sur 51820. Pour
chaque pair, `AllowedIPs` contient son `/32` de tunnel et le `/24` de son site,
ce qui installe automatiquement les routes distantes dans la table.

```ini
[Interface]
Address = 10.10.0.1/24
ListenPort = 51820
PrivateKey = <clé locale>
PostUp = /usr/local/sbin/site-lan-up.sh 10.10.1.1 10.10.1.10

[Peer]   # lab-linux-03 — site 10.10.3.0/24
PublicKey = zZQFVs/B/m65eGLxXyWuDIKsnxhZfoz3YTxhOru7BSE=
Endpoint = 192.168.99.13:51820
AllowedIPs = 10.10.0.3/32, 10.10.3.0/24
PersistentKeepalive = 25
```

## Fiche 6 — Réseau local simulé

Un hôte de site ne peut pas être une simple adresse sur l'interface physique :
il doit ignorer le réseau de transport. `site-lan-up.sh` crée un namespace
`hote` relié au routeur du site par un lien veth. L'hôte (10.10.X.10) a pour
passerelle 10.10.X.1 ; le routeur (la VM) transmet vers le tunnel.

```text
hote : 10.10.1.10/24 dev veth-hote, default via 10.10.1.1
VM   : 10.10.1.1/24 dev veth-site
```

## Fiche 7 — Routage et chaîne FORWARD

`net.ipv4.ip_forward=1` est activé et rendu persistant. Mais Docker, présent sur
`lab-linux-01`, place la politique `FORWARD` à `DROP`. Des règles explicites
rétablissent le transit : `veth-site → wg0`, `wg0 → veth-site` et `wg0 → wg0`
(pour le transit entre deux sites distants). Sans elles, les handshakes
réussissent mais aucun paquet de données ne passe.

## Fiche 8 — Vérifications de connectivité

Depuis l'hôte du site A, les trois sites répondent et servent leur page :

```text
10.10.1.10 -> 10.10.2.10 : 1.361/1.720/2.080 ms
10.10.1.10 -> 10.10.3.10 : 1.177/1.600/2.023 ms
10.10.1.10 -> 10.10.4.10 : 0.822/1.333/1.844 ms

http://10.10.2.10:8080/ -> Site lab-linux-02
http://10.10.3.10:8080/ -> Site lab-linux-03
http://10.10.4.10:8080/ -> Site lab-linux-04
```

## Fiche 9 — État des quatre nœuds

`wg-quick@wg0` est `enabled` et `active` sur les quatre VM ; `site-web` est
actif ; chaque table de routage contient les trois LAN distants via `wg0`. Les
handshakes sont récents sur les douze liens (quatre nœuds × trois pairs).

```text
10.10.2.0/24 dev wg0 scope link
10.10.3.0/24 dev wg0 scope link
10.10.4.0/24 dev wg0 scope link
```

## Fiche 10 — Conclusion et limites

Le maillage WireGuard interconnecte réellement quatre réseaux locaux : routage,
transit et service applicatif sont prouvés. Limites à traiter en production :
les endpoints sont statiques (ajouter DDNS ou un coordinateur), les clés
devraient être gérées par un coffre et tournées, et le trafic mériterait des
règles de pare-feu par site (projet 04-183) ainsi qu'une supervision des
handshakes (projet 05). Le modèle reste reproductible sur quatre VM Ubuntu.
