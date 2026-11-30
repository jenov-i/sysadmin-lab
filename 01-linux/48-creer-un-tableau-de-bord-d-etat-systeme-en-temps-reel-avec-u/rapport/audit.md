# Rapport d'audit — Tableau de bord d'état système

Projet `01-48` · VM `srv-38` · Debian 13.2 · 1er décembre 2026

## Fiche 1 — Contexte et besoin

Un serveur sans supervision est un serveur qu'on ne voit tomber qu'au moment
où un utilisateur se plaint. Le besoin est de disposer d'une vue immédiate sur
les indicateurs vitaux d'une VM (charge, mémoire, disque) sans déployer une
pile de monitoring complète. L'objectif est une page web locale, auto-rafraîchie,
construite uniquement avec des outils présents par défaut sur Debian.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Hôte | `srv-38`, QEMU/KVM, 2 vCPU, 2 Gio |
| Système | Debian GNU/Linux 13.2 (trixie), noyau 6.12 |
| Collecte | Bash, lecture de `/proc` et `df` (lecture seule) |
| Serveur | Python 3.13, `http.server`, aucune dépendance |
| Écoute | `0.0.0.0:8090`, service `tableau-bord.service` |
| Compte | `www-data`, service systemd durci |

## Fiche 3 — Installation et prérequis

Aucun paquet supplémentaire n'est requis : `bash`, `python3`, `procps`, `df`
(coreutils) et `systemd` sont déjà présents sur Debian 13.2. Le port 8080 étant
occupé par nginx (issu du projet 01-38), le tableau de bord est exposé sur le
port 8090.

```bash
nproc                     # 2 vCPU
python3 --version         # Python 3.13
ss -ltnp | grep -E ':(80|8080|8090)'   # nginx sur 80 et 8080
```

## Fiche 4 — Script de collecte

`tableau-bord.sh` lit les compteurs du noyau et calcule les indicateurs. Il
propose deux sorties : un fragment HTML (par défaut) et du JSON (`--json`).
Aucune écriture n'est effectuée sur le système : le script est strictement en
lecture seule.

```bash
read -r load1 load5 load15 _ < /proc/loadavg
mem_total_kb=$(awk '/MemTotal/ {print $2}' /proc/meminfo)
disk_line=$(df -P / | awk 'NR==2 {print $2, $3, $5}')
ps -eo pcpu,pmem,comm --sort=-pcpu | awk 'NR>1 && NR<=6'
```

Extrait JSON mesuré sur `srv-38` :

```json
{
  "host": "srv-38",
  "cores": 2,
  "load": {"1m": 0.00, "5m": 0.00, "15m": 0.00},
  "memory": {"total_mo": 1973, "used_mo": 201, "pct": 10},
  "disk": {"total_g": 5, "used_g": 1, "pct": 33}
}
```

## Fiche 5 — Serveur web léger

`serveur-web.py` repose sur `http.server.ThreadingHTTPServer` : il exécute le
script à chaque requête et injecte le fragment dans une page mise en forme
(cartes, barres de progression colorées selon le seuil : vert < 65 %,
orange < 85 %, rouge au-delà). La balise `<meta http-equiv="refresh" content="5">`
assure le rafraîchissement automatique sans JavaScript.

```python
out = subprocess.run(["bash", SCRIPT], capture_output=True, text=True,
                     timeout=10, check=True).stdout
```

Une requête ne dure qu'environ 27 ms (mesuré), le temps d'exécuter le script.

## Fiche 6 — Service systemd

Le service tourne sous `www-data` avec un profil durci : `ProtectSystem=strict`,
`ProtectHome=true`, `PrivateTmp=true`, `NoNewPrivileges=true`, et un jeu de
capacités vide. `Restart=on-failure` relance le serveur en cas d'arrêt brutal.

```bash
install -m0644 configs/tableau-bord.service /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now tableau-bord.service
```

État observé :

```text
Active: active (running) since Tue 2026-12-01 00:02:42 WAT
Main PID: 1435 (python3)
Memory: 9.9M (peak: 13.9M)
GET / HTTP/1.1" 200 -
```

## Fiche 7 — Test de bon fonctionnement

Le test HTTP local confirme le service en écoute et la réponse attendue :

```text
GET / -> HTTP 200 en 0.027151s
LISTEN 0  5  0.0.0.0:8090  0.0.0.0:*  users:(("python3",pid=1435,fd=3))
```

La capture `screenshots/01-tableau-bord.png` montre la page réellement servie
par `srv-38` : en-tête `srv-38`, uptime, charge CPU, mémoire 10 % et disque
33 %, avec le top des processus.

## Fiche 8 — Problème rencontré et correctif

Premier lancement en échec sur `OSError: [Errno 98] Address already in use` :
nginx occupait déjà le port 8080 sur `srv-38`. Correctif : exposition sur le
port 8090, paramétrable via la variable d'environnement `PORT` et figé dans
l'unité systemd (`Environment=PORT=8090`).

Second écueil : un serveur lancé manuellement en SSH s'arrêtait à la fin de la
session, faute de détachement fiable. Correctif : passage par un service
systemd, qui garantit le maintien en vie et le redémarrage automatique.

## Fiche 9 — Sécurité et limites

- Le service est en lecture seule et n'expose que des métriques agrégées ; il
  ne sert aucun fichier du système.
- Il écoute sur toutes les interfaces (`0.0.0.0`) : à réserver à un réseau de
  laboratoire isolé, ou à restreindre par pare-feu en production.
- Aucune authentification : à placer derrière un reverse proxy authentifié si
  l'exposition devait sortir du lab.
- Le rafraîchissement par balise meta est volontairement simple ; une version
  production utiliserait du fetch asynchrone ou un endpoint JSON.

## Fiche 10 — Conclusion

Le tableau de bord remplit son contrat : une page web locale, servie par un
service systemd durci, qui reflète en temps réel l'état de `srv-38` avec un coût
matériel négligeable (≈ 10 Mo de RAM). Il constitue une brique de supervision
immédiate et un socle réutilisable avant l'adoption d'un outil de monitoring
complet (Prometheus/Grafana ou Zabbix).
