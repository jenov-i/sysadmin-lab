# Mettre en place Prometheus et node_exporter sur plusieurs serveurs

## Objectif

Sortir de la supervision « à la main » de trois serveurs Linux en installant un
collecteur de métriques unique : Prometheus sur `lab-linux-02`, un
`node_exporter` sur chacune des trois VM, et Alertmanager pour transformer une
panne en notification. Le projet ne s'arrête pas à un tableau de cibles vertes :
il provoque une vraie panne (`node_exporter` arrêté sur `lab-linux-03`), montre
la règle `InstanceDown` passer en `firing`, prouve que le webhook de
`lab-linux-01` reçoit la notification, puis montre la résolution automatique
après redémarrage.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | VMware Workstation 17, réseau `vmnet8` 192.168.99.0/24 |
| Superviseur | `lab-linux-02` — Ubuntu 22.04.5 LTS, 192.168.99.12 |
| Cibles | `lab-linux-01` (192.168.99.11), `lab-linux-03` (192.168.99.13), Ubuntu 22.04.5 |
| Logiciels | Prometheus 2.31.2, Alertmanager 0.23.0, node_exporter 1.3.1 |
| Ports | 9090 (Prometheus), 9093 (Alertmanager), 9100 (exporters), 5001 (webhook) |
| Collecte | `scrape_interval: 15s`, rétention TSDB 15 jours |
| Alertes | 4 règles maison, routage `webhook-lab` vers `http://192.168.99.11:5001/alerts` |
| Accès | SSH par clé (`test`, sudo), scripts lancés depuis le poste d'administration |

## Architecture

![Architecture de la supervision Prometheus](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg).

Prometheus interroge `/metrics` sur chaque exporter toutes les 15 secondes.
Alertmanager reçoit les alertes de Prometheus et les pousse vers un petit
récepteur Python qui écrit chaque notification dans
`/var/log/alertes-webhook.log` sur `lab-linux-01`. Ce récepteur remplace un vrai
canal (Slack, e-mail, PagerDuty) sans dépendance externe : il prouve la chaîne
de bout en bout.

## Étapes clés

1. **État initial** sur les trois VM : Prometheus, Alertmanager et node_exporter
   absents, aucun écouteur sur 9090/9093/9100/5001
   ([`scripts/01-etat-initial.sh`](scripts/01-etat-initial.sh),
   [journal](logs/01-etat-initial-lab-linux-02.log)).
2. **Installation de node_exporter** sur les trois machines, service activé au
   démarrage et métriques vérifiées en local
   ([`scripts/02-installer-node-exporter.sh`](scripts/02-installer-node-exporter.sh),
   [journal 01](logs/02-installation-node-exporter-lab-linux-01.log),
   [02](logs/02-installation-node-exporter-lab-linux-02.log),
   [03](logs/02-installation-node-exporter-lab-linux-03.log)).
3. **Prometheus et Alertmanager** sur `lab-linux-02` : cibles déclarées une par
   une avec le label `hostname`, règles dans `/etc/prometheus/rules/labo.yml`,
   configuration validée par `promtool` et `amtool`
   ([`scripts/03-installer-prometheus.sh`](scripts/03-installer-prometheus.sh),
   [prometheus.yml](configs/prometheus.yml),
   [règles](configs/labo.yml),
   [alertmanager.yml](configs/alertmanager.yml),
   [journal](logs/03-installation-prometheus.log)).
4. **Récepteur d'alertes** sur `lab-linux-01` : service systemd
   `webhook-alertes`, écoute sur 5001, test local par `curl`
   ([`scripts/04-installer-webhook.sh`](scripts/04-installer-webhook.sh),
   [récepteur](configs/recepteur.py),
   [journal](logs/04-installation-webhook.log)).
5. **Vérification de la collecte** : quatre cibles `up=1`, règles chargées,
   aucune alerte en cours
   ([`scripts/05-verifier-cibles.sh`](scripts/05-verifier-cibles.sh),
   [journal](logs/05-verification-cibles.log)).
6. **Test d'alerte réel** : arrêt de node_exporter sur `lab-linux-03`, attente,
   `InstanceDown` en `firing`, notification reçue, redémarrage, résolution
   ([`scripts/06-tester-alerte.sh`](scripts/06-tester-alerte.sh),
   [journal](logs/06-test-alerte.log)).
7. **Vérification finale** : services, écouteurs, cibles, règles, versions,
   rétention et volume de la TSDB
   ([`scripts/07-verification-finale.sh`](scripts/07-verification-finale.sh),
   [journal](logs/07-verification-finale.log)).

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![cibles](screenshots/01-prometheus-cibles.png) | Les 4 cibles sont `up` : les 3 hôtes et Prometheus lui-même, avec le noyau de chaque machine |
| ![exporter](screenshots/02-node-exporter.png) | `node_exporter` actif sur `lab-linux-01`, écoute sur 9100 et expose charge, mémoire, disque et identité de l'hôte |
| ![règles](screenshots/03-regles-alertes.png) | `promtool` et `amtool` valident la configuration, les 4 règles sont chargées, Alertmanager cible `127.0.0.1:9093` |
| ![alerte](screenshots/04-alerte-declenchee.png) | `lab-linux-03` passe à `up=0`, la règle `InstanceDown` est en `firing` côté Prometheus et `active` côté Alertmanager |
| ![webhook](screenshots/05-notification-webhook.png) | La notification `firing` arrive réellement sur `lab-linux-01:5001`, avec hôte, sévérité et résumé |
| ![résolue](screenshots/06-alerte-resolue.png) | Après redémarrage : `up=1`, 0 alerte active, 1 déclenchement et 1 résolution reçus |
| ![résolution](screenshots/07-resolution-webhook.png) | Le journal du webhook contient la séquence complète : `firing` à 04:47:01, `resolved` à 04:48:01 |

**Mesures relevées**

- Cibles : `node/lab-linux-01`, `node/lab-linux-02`, `node/lab-linux-03` et
  `prometheus/lab-linux-02`, toutes `up=1`, collecte toutes les 15 s.
- Détection : `node_exporter` arrêté à `04:46:56`, alerte `firing` enregistrée à
  `04:46:57` côté règle ; `for: 20s` respecté avant passage en `firing`.
- Notification : reçue à `04:47:01`, résolution reçue à `04:48:01`.
- Configuration : `SUCCESS: 4 rules found`, `amtool check-config` valide.
- Stockage : `/var/lib/prometheus` à 1,2 Mo après quelques minutes, rétention
  15 jours par défaut.

Journaux détaillés :

- [État initial — lab-linux-01](logs/01-etat-initial-lab-linux-01.log), [02](logs/01-etat-initial-lab-linux-02.log), [03](logs/01-etat-initial-lab-linux-03.log)
- [Installation node_exporter — 01](logs/02-installation-node-exporter-lab-linux-01.log), [02](logs/02-installation-node-exporter-lab-linux-02.log), [03](logs/02-installation-node-exporter-lab-linux-03.log)
- [Installation Prometheus et Alertmanager](logs/03-installation-prometheus.log)
- [Installation du récepteur d'alertes](logs/04-installation-webhook.log)
- [Vérification des cibles](logs/05-verification-cibles.log)
- [Test d'alerte complet](logs/06-test-alerte.log)
- [Vérification finale](logs/07-verification-finale.log)

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| `prometheus-alertmanager --version` répond `alertmanager, version ...` | Le binaire Debian est renommé | Utiliser le nom affiché par le paquet pour les relevés de version |
| La première capture du webhook n'affichait pas la notification `firing` | `group_wait: 10s` d'Alertmanager retarde l'envoi après le passage en `firing` | Attendre 55 s dans le test avant de lire le journal |
| Le compteur de notifications affichait 0 sur le serveur | Le journal du webhook est sur `lab-linux-01`, pas sur `lab-linux-02` | Lire le journal depuis la machine qui héberge le récepteur |
| Les métriques brutes dépassaient la largeur de la console | Lignes `node_filesystem_*` très longues | Extraire uniquement les valeurs utiles dans le script de capture |

Aucune de ces difficultés n'a empêché la collecte : elles concernent la mise en
forme des preuves, pas le fonctionnement du service.

## Durée et publication

- Durée : environ 45 minutes (installation, configuration, test d'alerte,
  captures et schéma).
- Date de publication : 12 décembre 2026.
- Auteur : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- Suite possible : ajouter `blackbox_exporter` pour les sondes HTTP/TCP,
  brancher Alertmanager sur un vrai canal (e-mail ou Slack), et superviser les
  services eux-mêmes avec les exporters appropriés.
