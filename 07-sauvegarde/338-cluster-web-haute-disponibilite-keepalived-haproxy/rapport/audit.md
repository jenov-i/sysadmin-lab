# Rapport d'audit — Cluster web haute disponibilité avec Keepalived et HAProxy

Projet `07-338` · VM `lab-linux-01` à `lab-linux-04` · Ubuntu 22.04.5 · 1er décembre 2026

## Fiche 1 — Contexte et besoin

Un service web adossé à un seul serveur tombe avec lui : maintenance, panne
matérielle ou simple redémarrage interrompent l'accès. Le besoin est une
adresse unique et stable, servie par au moins deux machines, avec reprise
automatique et sans intervention. Le projet met en place deux répartiteurs
HAProxy derrière une adresse virtuelle Keepalived et deux serveurs Nginx, puis
provoque les pannes pour mesurer la continuité réelle.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Hyperviseur | VMware Workstation 25, réseau `vmnet8` |
| Réseau | 192.168.99.0/24, passerelle NAT .2 |
| Répartiteurs | `lab-linux-01` .11 (MASTER), `lab-linux-02` .12 (BACKUP) |
| Serveurs web | `lab-linux-03` .13 (web-01), `lab-linux-04` .14 (web-02) |
| Adresse virtuelle | 192.168.99.100/24 sur `ens33` |
| Ports | 8088 (service), 8404 (statistiques, localhost), 8080 (Nginx), UDP 112 (VRRP) |
| Systèmes | Ubuntu 22.04.5 LTS, noyau 5.15 |

## Fiche 3 — Rôles et plan d'adressage

| VM | Rôle | Adresse | Logiciels |
|---|---|---|---|
| lab-linux-01 | Répartiteur MASTER | 192.168.99.11 | HAProxy, Keepalived |
| lab-linux-02 | Répartiteur BACKUP | 192.168.99.12 | HAProxy, Keepalived |
| lab-linux-03 | Serveur web 01 | 192.168.99.13 | Nginx |
| lab-linux-04 | Serveur web 02 | 192.168.99.14 | Nginx |
| — | Adresse virtuelle | 192.168.99.100 | portée par le MASTER |

Les quatre VM sont sur le même segment ; aucun port du service n'est exposé
hors du laboratoire.

## Fiche 4 — Installation et services

`scripts/01-installer-composants.sh` installe `haproxy` et `keepalived` sur les
répartiteurs, `nginx` sur les serveurs web. Les unités sont activées au
démarrage : `haproxy`, `keepalived` et `nginx` sont `enabled` et `active` sur
les quatre machines. Les deux répartiteurs écoutent en permanence :

```text
LISTEN 0 2048 0.0.0.0:8088    users:(("haproxy",pid=33235,fd=6))
LISTEN 0 2048 127.0.0.1:8404  users:(("haproxy",pid=33235,fd=7))
```

Écouter sur `0.0.0.0` et non sur la VIP est volontaire : quand l'adresse
virtuelle se déplace, le nœud qui la reçoit sert déjà.

## Fiche 5 — Répartition HAProxy

`configs/haproxy.cfg`, identique sur les deux nœuds :

```text
frontend cluster_http
    bind *:8088
    default_backend serveurs_web

backend serveurs_web
    balance roundrobin
    option httpchk GET /health
    http-check expect string OK
    server web-01 192.168.99.13:8080 check inter 2s rise 2 fall 2
    server web-02 192.168.99.14:8080 check inter 2s rise 2 fall 2
```

La sonde `/health` renvoie `OK web-0X` ; HAProxy ne considère un serveur
disponible qu'avec cette réponse exacte. `option redispatch` et `retries 3`
permettent de rejouer une requête sur l'autre serveur. Les statistiques sont
accessibles en local sur `http://127.0.0.1:8404/stats` et n'écoutent pas sur le
réseau.

## Fiche 6 — Adresse virtuelle et bascule Keepalived

`configs/keepalived-lab-linux-01.conf` et `...-02.conf` définissent une instance
VRRP `VI_CLUSTER`, identifiant 51, interface `ens33`, priorité 150 (MASTER) et
100 (BACKUP). VRRP est en monodiffusion :

```text
unicast_src_ip 192.168.99.11
unicast_peer { 192.168.99.12 }
virtual_ipaddress { 192.168.99.100/24 dev ens33 }
```

Le script de suivi vérifie la présence du processus HAProxy toutes les deux
secondes et applique un poids de **-60** :

```text
vrrp_script chk_haproxy {
    script "/usr/bin/pgrep -x haproxy"
    interval 2
    fall 2
    rise 2
    weight -60
}
```

Ainsi, la perte de HAProxy fait passer la priorité du MASTER de 150 à 90,
sous celle du BACKUP (100) : la VIP migre même si Keepalived reste vivant.

## Fiche 7 — Journalisation des changements d'état

`scripts/vip-notify.sh`, appelé par `notify_master`, `notify_backup` et
`notify_fault`, écrit dans `/var/log/vip-events.log` l'horodatage, l'état, le
nom de l'hôte, la présence effective de la VIP et l'état de HAProxy :

```text
2026-12-01T19:31:53+01:00  BACKUP  hote=lab-linux-01 vip_portee=non  haproxy=arrete
2026-12-01T19:31:53+01:00  MASTER  hote=lab-linux-02 vip_portee=oui  haproxy=actif
```

Ce journal est la preuve directe du basculement : il ne dépend pas de ce que
le client observe, mais de l'état réel des nœuds.

## Fiche 8 — État initial vérifié

`logs/01-etat-initial.txt` relève les quatre VM, les versions, les services
`enabled` et `active`, la VIP sur `lab-linux-01`, et six requêtes alternées :

```text
HTTP 200  x-serveur: web-01
HTTP 200  x-serveur: web-02
HTTP 200  x-serveur: web-01
HTTP 200  x-serveur: web-02
HTTP 200  x-serveur: web-01
HTTP 200  x-serveur: web-02
```

Le `roundrobin` est donc effectif dès l'état nominal.

## Fiche 9 — Pannes provoquées et mesures

**Panne du nœud MASTER.** `systemctl stop keepalived` sur `lab-linux-01` à
19:30:25 ; `lab-linux-02` passe MASTER à 19:30:26, soit une reprise en une
seconde. Pendant l'opération, 150 requêtes espacées de 0,2 s sont envoyées
depuis `lab-linux-03` : **150 réussies, 0 échec**, réparties 75/75.

**Panne de HAProxy seul.** HAProxy arrêté sur le MASTER à 19:31:47 ; à
19:31:53, `vip-events` enregistre `BACKUP ... haproxy=arrete` sur
`lab-linux-01` et `MASTER ... haproxy=actif` sur `lab-linux-02`. Les requêtes
restent en HTTP 200. Au redémarrage de HAProxy, la priorité remonte et le
MASTER reprend la VIP à 19:32:03.

**Panne d'un serveur web.** Nginx arrêté sur `web-01` à 19:31:20 : la sonde le
passe `DOWN` en quelques secondes, les six requêtes suivantes répondent toutes
`web-02`, puis le redémarrage remet `web-01` `UP` et la répartition 50/50.

## Fiche 10 — Conclusion et limites

Le cluster tient ses promesses : adresse unique, répartition effective,
bascule automatique sur panne du répartiteur ou de HAProxy, retrait d'un
serveur web défaillant, et retour automatique à l'état nominal. Les preuves
sont des pannes réelles, pas des simulations.

Limites à traiter pour une production : les statistiques HAProxy devraient
être protégées et sorties de `localhost` via un tunnel ; le service est en
HTTP, il faudrait TLS (projet 08-354) ; les sessions ne sont pas partagées, il
faudrait un stockage commun ou du stateless ; un `nopreempt` éviterait le
retour intempestif du MASTER après un redémarrage ; enfin, la supervision des
états VRRP et des sondes (projet 05) reste indispensable pour détecter un
split-brain ou une bascule silencieuse.
