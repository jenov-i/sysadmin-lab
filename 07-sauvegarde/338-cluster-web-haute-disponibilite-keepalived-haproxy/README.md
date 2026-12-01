# Construire un cluster web haute disponibilité avec Keepalived et HAProxy

## Objectif

Rendre un service web disponible malgré la panne d'un répartiteur ou d'un
serveur applicatif : deux nœuds HAProxy se partagent une adresse virtuelle
portée par Keepalived, et répartissent les requêtes entre deux serveurs Nginx.
Le projet prouve la continuité de service par des pannes réellement provoquées,
avec les états, les journaux et les mesures de bascule.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | VMware Workstation 25, réseau `vmnet8` 192.168.99.0/24 |
| Systèmes | Ubuntu 22.04.5 LTS (4 VM) |
| Répartiteurs | `lab-linux-01` 192.168.99.11 (MASTER) · `lab-linux-02` 192.168.99.12 (BACKUP) |
| Serveurs web | `lab-linux-03` 192.168.99.13 (web-01) · `lab-linux-04` 192.168.99.14 (web-02) |
| Logiciels | HAProxy 2.4.30, Keepalived 2.2.4, Nginx 1.18.0 |
| Adresse virtuelle | `192.168.99.100` — service sur le port 8088 |

## Architecture

![Schéma de l'architecture](schemas/architecture.png)

Le client n'appelle qu'une adresse : `http://192.168.99.100:8088/`. La VIP est
portée par le nœud MASTER ; le BACKUP la reprend si le MASTER disparaît ou si
son HAProxy tombe. Les deux HAProxy écoutent en permanence sur 8088 et
répartissent en `roundrobin` vers `web-01` et `web-02`, avec une sonde HTTP
`GET /health` toutes les 2 secondes.

VRRP est configuré en **monodiffusion** (unicast) : sur `vmnet8`, le multicast
VRRP n'est pas fiable entre les VM. Un script de suivi abaisse la priorité du
MASTER de 60 points quand HAProxy s'arrête (150 → 90), ce qui déclenche la
bascule même si Keepalived tourne encore.

## Étapes clés

1. **Composants** : `scripts/01-installer-composants.sh lb` sur les deux
   répartiteurs, `... web` sur les deux serveurs web.
2. **Serveurs applicatifs** : `scripts/02-deployer-web.sh web-01` (et `web-02`)
   installe le site sur le port 8080 et la sonde `/health`.
3. **Répartition** : `scripts/03-deployer-repartition.sh` déploie
   `configs/haproxy.cfg` à l'identique sur les deux nœuds.
4. **Adresse virtuelle** : `scripts/04-deployer-bascule.sh master` sur
   `lab-linux-01`, `... backup` sur `lab-linux-02`, avec le script de
   notification `vip-notify.sh` qui journalise chaque changement d'état.
5. **Mesure** : `scripts/05-tester-continuite.sh 150 0.2` envoie 150 requêtes à
   la VIP pendant qu'on coupe le nœud actif.

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![État initial](screenshots/01-etat-initial.png) | Les quatre VM, services actifs, VIP sur `lab-linux-01`, répartition alternée web-01 / web-02 |
| ![Bascule Keepalived](screenshots/02-bascule-keepalived.png) | Arrêt du MASTER à 19:30:25, VIP reprise par `lab-linux-02` à 19:30:26, **150/150 requêtes réussies** |
| ![Bascule HAProxy](screenshots/03-bascule-haproxy.png) | HAProxy arrêté sur le MASTER : priorité 150 → 90, VIP déplacée, service toujours en HTTP 200 |
| ![Panne serveur web](screenshots/04-panne-serveur-web.png) | `web-01` arrêté : la sonde le passe `DOWN`, 100 % du trafic part sur `web-02`, puis retour à deux serveurs |
| ![Statistiques HAProxy](screenshots/05-stats-haproxy.png) | Page de statistiques réelle : frontend `OPEN`, `web-01` et `web-02` `UP` |
| ![Page via la VIP](screenshots/06-page-vip.png) | Page applicative servie à travers l'adresse virtuelle (capture navigateur) |

Mesures relevées :

```text
Arrêt de keepalived sur lab-linux-01 : 19:30:25
MASTER sur lab-linux-02               : 19:30:26   (reprise en 1 s)

150 requêtes vers http://192.168.99.100:8088/
  réussies : 150/150     échouées : 0
  web-01 : 75            web-02 : 75

HAProxy arrêté sur le MASTER :
  vip-events 19:31:53  BACKUP  vip_portee=non  haproxy=arrete
  vip-events 19:31:53  MASTER  vip_portee=oui  haproxy=actif   (lab-linux-02)

web-01 arrêté :
  serveurs_web,web-01,DOWN
  serveurs_web,web-02,UP     → six requêtes, six réponses web-02
```

Journaux bruts : [`logs/01-etat-initial.txt`](logs/01-etat-initial.txt),
[`logs/02-bascule-keepalived.txt`](logs/02-bascule-keepalived.txt),
[`logs/03-bascule-haproxy.txt`](logs/03-bascule-haproxy.txt),
[`logs/04-panne-serveur-web.txt`](logs/04-panne-serveur-web.txt). Détail
complet dans [`rapport/audit.md`](rapport/audit.md).

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| VIP absente juste après le démarrage | Keepalived démarre en `BACKUP` puis passe `MASTER` après trois annonces | Attendre 3 à 4 s (`advert_int 1`) avant de conclure |
| `301 Moved Permanently` en boucle sur le port 8080 | `$uri` expandé par le shell lors du premier déploiement : `try_files / =404` | Déploiement par script avec `sed` sur un modèle, vérifié par `nginx -t` |
| Bascule non déclenchée quand seul HAProxy tombe | Priorité MASTER 150 > BACKUP 100 même après une petite pénalité | Poids du suivi porté à **-60** (150 → 90) |
| VRRP muet en multicast sur `vmnet8` | Le multicast n'est pas transmis de façon fiable entre VM VMware | `unicast_src_ip` / `unicast_peer` sur chaque nœud |
| `apt` bloqué sur `lab-linux-04` | `unattended-upgrades` tenait le verrou `dpkg` | Arrêt du service puis reprise de l'installation |

## Durée et publication

- Durée : environ 50 minutes
- Post LinkedIn : à venir.
