# Rapport d'audit — Supervision avec Prometheus et node_exporter

Projet `05-215` · parc VMware `lab-linux-01/02/03` · 12 décembre 2026

## Fiche 1 — Contexte et besoin

Le parc de trois serveurs Linux n'avait aucune supervision. Une panne de
service ou un disque qui se remplit n'était constaté qu'au moment où
l'utilisateur appelait, et il fallait ouvrir trois sessions SSH pour connaître
la charge, la mémoire et l'espace disque. Le besoin est une vue centralisée,
actualisée automatiquement, capable de prévenir quand une cible disparaît.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Superviseur | `lab-linux-02` (192.168.99.12), Ubuntu 22.04.5 |
| Cibles | `lab-linux-01` (192.168.99.11), `lab-linux-02`, `lab-linux-03` (192.168.99.13) |
| Logiciels | Prometheus 2.31.2, Alertmanager 0.23.0, node_exporter 1.3.1 |
| Ports | 9090, 9093, 9100, 5001 |
| Collecte | 15 s, rétention 15 jours |
| Alertes | 4 règles, récepteur webhook sur `lab-linux-01` |

## Fiche 3 — Prérequis vérifiés

1. Les trois VM répondent en SSH par clé, compte `test` avec sudo.
2. Aucun service Prometheus, Alertmanager ou node_exporter n'est présent.
3. Les ports 9090/9093/9100/5001 sont libres sur les trois machines.
4. La RAM disponible (≥ 1,3 Go) suffit à Prometheus et Alertmanager.
5. `/` dispose de 3 Go libres au minimum sur la VM la plus remplie
   (`lab-linux-03`, 68 % utilisés).
6. Le réseau 192.168.99.0/24 est plat, sans pare-feu actif.

## Fiche 4 — Architecture et flux

```
lab-linux-01 :9100 ─┐
lab-linux-02 :9100 ─┼── scrape 15 s ──► Prometheus :9090 (lab-linux-02)
lab-linux-03 :9100 ─┘                        │
                                             ├── règles labo.yml (4)
                                             ▼
                                      Alertmanager :9093
                                             │ POST /alerts
                                             ▼
                              webhook :5001 (lab-linux-01)
                                             │
                                             ▼
                              /var/log/alertes-webhook.log
```

Prometheus ne se contente pas d'afficher : il déclenche ses règles toutes les
15 s (`evaluation_interval`), attend la durée `for` de chaque règle, puis
transmet l'alerte à Alertmanager.

## Fiche 5 — Configuration de la collecte

`prometheus.yml` déclare deux tâches :

- `prometheus` : auto-supervision sur `127.0.0.1:9090` ;
- `node` : trois cibles statiques `192.168.99.1{1,2,3}:9100`, chacune avec un
  label `hostname`.

Le label `hostname` est ce qui rend les alertes lisibles : sans lui,
`InstanceDown` ne dirait pas quelle machine est tombée. La cible Prometheus
elle-même porte `hostname: lab-linux-02`, ce qui explique la présence de deux
séries `up` pour cette machine.

## Fiche 6 — Règles d'alerte

| Règle | Expression | `for` | Sévérité |
|---|---|---|---|
| `InstanceDown` | `up{job="node"} == 0` | 20 s | critical |
| `DiskSpaceLow` | espace libre `/` < 15 % | 1 min | warning |
| `HighLoad` | `node_load1 > 2` | 2 min | warning |
| `MemoryPressure` | mémoire disponible < 10 % | 2 min | warning |

Les expressions utilisent `node_filesystem_*` avec `fstype!~"tmpfs|overlay"`
pour éviter les faux positifs des systèmes de fichiers virtuels.

## Fiche 7 — Routage des alertes

`alertmanager.yml` définit un récepteur unique `webhook-lab` :

- `group_by: [alertname, instance]` : une notification par alerte et par cible ;
- `group_wait: 10s` : regroupe les alertes naissantes ;
- `group_interval: 30s`, `repeat_interval: 1h` : évite le spam ;
- `send_resolved: true` : la résolution est notifiée, ce qui est indispensable
  pour savoir qu'un incident est terminé.

Le récepteur est un petit serveur HTTP Python sans dépendance, installé comme
service systemd `webhook-alertes`. Il journalise l'heure, le statut, le nom de
l'alerte, l'hôte et le résumé.

## Fiche 8 — Tests et preuves

| Test | Résultat | Preuve |
|---|---|---|
| 4 cibles collectées | ✅ `up=1` partout | capture 01, journal 05 |
| node_exporter actif et métriques exposées | ✅ 9100 en écoute | capture 02, journal 02 |
| Configuration et règles valides | ✅ `promtool` + `amtool` | capture 03, journal 03 |
| Détection d'une cible absente | ✅ `InstanceDown` en `firing` | capture 04, journal 06 |
| Notification reçue par le webhook | ✅ `firing` à 04:47:01 | capture 05, journal 06 |
| Résolution automatique | ✅ `resolved` à 04:48:01 | captures 06 et 07, journal 06 |
| Rétention et stockage | ✅ 15 jours, 1,2 Mo | journal 07 |

## Fiche 9 — Problèmes et correctifs

| Problème | Diagnostic | Correctif |
|---|---|---|
| Notification `firing` absente de la première capture | `group_wait: 10s` retarde l'envoi | attendre 55 s dans le scénario de test |
| Compteur à 0 sur le serveur | journal situé sur `lab-linux-01` | lire le journal sur l'hôte du récepteur |
| Lignes de métriques tronquées | libellés `node_filesystem_*` très longs | extraire uniquement la valeur utile |
| Deux séries `up` pour `lab-linux-02` | cible `prometheus` + cible `node` | comportement normal, documenté |

## Fiche 10 — Conclusion et suite

La supervision est opérationnelle et la chaîne d'alerte est prouvée de bout en
bout : collecte, évaluation, notification, résolution. Limites assumées :

- les cibles sont statiques, sans découverte de service ;
- le récepteur webhook est un banc d'essai, pas un canal d'astreinte ;
- Prometheus n'est pas hautement disponible (instance unique) ;
- aucune authentification TLS sur les endpoints, le réseau du lab étant isolé.

Suite recommandée : `blackbox_exporter` pour les sondes HTTP/TCP, découverte
par fichier ou par DNS, notification vers un vrai canal, et sauvegarde de la
configuration Prometheus/Alertmanager.
