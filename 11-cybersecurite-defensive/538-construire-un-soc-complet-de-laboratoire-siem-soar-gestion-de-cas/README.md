# Construire un SOC complet de laboratoire (SIEM, SOAR, gestion de cas)

## Objectif

Monter un centre opérationnel de sécurité (SOC) de laboratoire en chaînant
trois briques open source : **Wazuh 4.14.12** comme SIEM (collecte, FIM,
règles, réponse active), **n8n 2.50.23** comme SOAR (webhook, normalisation,
routage) et **DFIR-IRIS v3.0.0** comme gestion de cas (alertes, escalade,
investigation). Le projet ne s'arrête pas à l'installation : un incident réel
est déclenché sur l'agent `lab-linux-03` (dépôt d'un fichier piège puis force
brute SSH) et suivi de bout en bout jusqu'à l'alerte IRIS, la création
automatique d'un cas et le blocage de l'IP source par `firewall-drop`.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | VMware Workstation 17, réseau `vmnet8` 192.168.99.0/24 |
| SIEM | `lab-linux-02` (192.168.99.12) — Ubuntu 22.04.5 LTS, 2 vCPU, 6 Go RAM, 28 Go disque |
| Agent | `lab-linux-03` (192.168.99.13) — Ubuntu 22.04.5 LTS, 2 vCPU, 2 Go RAM, agent Wazuh ID `001` |
| Chaîne logicielle | Wazuh 4.14.12 (indexer + manager + dashboard 8443 + Filebeat 7.10.2), DFIR-IRIS v3.0.0 (6 conteneurs Docker), n8n 2.50.23 (conteneur Docker) |
| Ports sur `.12` | 1514/1515 (agent/inscription), 55000 (API Wazuh), 8443 (dashboard), 9443 (IRIS), 5678 (n8n), 9200 (indexer, boucle locale) |
| Collecte agent | `/var/log/auth.log` (syslog) + FIM temps réel sur `/opt/soc-demo` |
| Règle locale | `100210` niveau 12 : fichier déposé ou modifié dans `/opt/soc-demo` |
| Intégration | `custom-soc.py` → webhook `http://192.168.99.12:5678/webhook/soc-alert` (alertes niveau ≥ 10) |
| Réponse active | `firewall-drop` sur l'agent `001` pour la règle `5712`, 300 s |
| Accès | SSH par clé (`test`, sudo) pour l'administration, secrets stockés uniquement sur `.12` |

## Architecture

![Schéma de l'architecture du SOC](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg).

Chaîne de traitement :

1. L'agent Wazuh `001` (`lab-linux-03`) collecte `auth.log` et surveille
   `/opt/soc-demo` en temps réel, puis envoie les événements au manager `.12`.
2. Le manager applique le jeu de règles : la règle locale `100210` (niveau 12)
   classe les dépôts de fichiers dans `/opt/soc-demo`, la règle `5712`
   (niveau 10, seuil 8 échecs/120 s) détecte la force brute SSH.
3. Toute alerte de niveau ≥ 10 part vers n8n (`custom-soc.py`). Le workflow
   normalise l'alerte Wazuh, crée l'alerte dans DFIR-IRIS (`POST /api/v2/alerts`)
   puis, si le niveau est ≥ 12, l'escalade automatiquement en cas
   (`POST /api/v2/alerts/escalate/<id>`).
4. Pour la règle `5712`, le manager déclenche en parallèle la réponse active
   `firewall-drop` sur l'agent `001` : l'IP source est bloquée 300 s sur
   `lab-linux-03` uniquement, sans couper l'accès d'administration depuis `.12`.

## Étapes clés

1. **État initial** des VM (`lab-linux-02` et `lab-linux-03`) : Wazuh, Docker,
   IRIS et n8n absents, SSH actif, état des ports et des ressources relevé
   ([`scripts/01-etat-initial.sh`](scripts/01-etat-initial.sh),
   [journal 02](logs/01-etat-initial-lab-linux-02.log),
   [journal 03](logs/01-etat-initial-lab-linux-03.log)).
2. **Installation de Wazuh all-in-one** sur `lab-linux-02` : assistant officiel
   4.14.12, dashboard sur 8443, avec désactivation de `vulnerability-detection`
   et du connecteur indexer du manager pour tenir sur 28 Go de disque
   ([`scripts/02-installer-wazuh-serveur.sh`](scripts/02-installer-wazuh-serveur.sh),
   [journal d'installation](logs/02-installation-wazuh.log),
   [journal de vérification](logs/02-verification-wazuh.log)).
3. **Déploiement de l'agent** sur `lab-linux-03` : paquet `wazuh-agent`
   4.14.12, enrôlement auprès du manager, service actif et agent `001` vu
   `Active` par l'API ([`scripts/03-installer-agent-wazuh.sh`](scripts/03-installer-agent-wazuh.sh)).
4. **Configuration de l'agent** : ajout de la collecte `/var/log/auth.log` et
   du suivi FIM temps réel de `/opt/soc-demo`
   ([`configs/agent-soc-blocks.xml`](configs/agent-soc-blocks.xml),
   [`scripts/04-configurer-agent.sh`](scripts/04-configurer-agent.sh),
   [journal 04](logs/04-configuration-agent.log)).
5. **Configuration du SIEM** : règle locale `100210`, lanceur et script
   `custom-soc`, intégration n8n niveau ≥ 10, commande et réponse active
   `firewall-drop` (agent `001`, règle `5712`, 300 s)
   ([`configs/local_rules.xml`](configs/local_rules.xml),
   [`configs/custom-soc.py`](configs/custom-soc.py),
   [`configs/manager-soc-blocks.xml`](configs/manager-soc-blocks.xml),
   [`scripts/05-configurer-siem.sh`](scripts/05-configurer-siem.sh),
   [journal 05](logs/05-configuration-siem.log)).
6. **Installation de DFIR-IRIS v3.0.0** : Docker Engine + compose, dépôt
   `iris-web` tag `v3.0.0`, `.env` et certificat TLS auto-signé générés
   localement, pile de 6 conteneurs (app, worker, frontend, nginx, PostgreSQL,
   RabbitMQ) saine sur `https://192.168.99.12:9443`
   ([`configs/iris-env.example`](configs/iris-env.example),
   [`scripts/06-installer-iris.sh`](scripts/06-installer-iris.sh),
   [journal 06](logs/06-installation-iris.log)).
7. **Installation de n8n 2.50.23** : conteneur Docker sur :5678, workflow
   `socWazuhIris001` importé et publié (actif), webhook
   `POST /webhook/soc-alert`, jeton API IRIS injecté via `/root/n8n.env` (600)
   ([`configs/n8n-workflow.json`](configs/n8n-workflow.json),
   [`configs/n8n-env.txt`](configs/n8n-env.txt),
   [`scripts/07-installer-n8n.sh`](scripts/07-installer-n8n.sh),
   [journal 07](logs/07-installation-n8n.log)).
8. **Scénario incident réel** sur `lab-linux-03` : dépôt d'un fichier marqueur
   dans `/opt/soc-demo` (FIM → règle `100210`) puis 9 tentatives SSH avec des
   utilisateurs inexistants depuis l'adresse source secondaire
   `192.168.99.50` portée temporairement par `ens33` de `.12` (règle `5712` →
   réponse active `firewall-drop`), avec relevé des alertes Wazuh, des appels
   d'intégration, des alertes/cas IRIS et des exécutions n8n
   ([`scripts/08-scenario-incident.sh`](scripts/08-scenario-incident.sh),
   [preuves du scénario](logs/08-preuves-incident.log),
   [alertes Wazuh brutes](logs/08-alertes-wazuh.json),
   [réponse active](logs/08-reponse-active-lab-linux-03.log),
   [exécutions n8n](logs/08-executions-n8n.log)).

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![SIEM actif](screenshots/01-wazuh-siem-actif.png) | Wazuh 4.14.12 actif sur `lab-linux-02` : services `wazuh-indexer`, `wazuh-manager`, `wazuh-dashboard`, `filebeat` actifs et activés, ports 8443/9200/1514/1515/55000 en écoute, agent `001` (`lab-linux-03`) `Active`, intégration `custom-soc` présente |
| ![Alertes Wazuh](screenshots/02-alertes-wazuh.png) | Les alertes déclenchées par le scénario dans `alerts.json` : règle `100210` niveau 12 sur `/opt/soc-demo/incident-fim-*.txt` et règle `5712` niveau 10 (force brute SSH), avec les lignes d'intégration `custom-soc: ... http=200` |
| ![Réponse active](screenshots/03-reponse-active.png) | Sur `lab-linux-03` : trace `firewall-drop` (règle `5712`) dans `active-responses.log`, blocage de `192.168.99.50` vers `.13:22` (timeout) et accès SSH administrateur `.12 → .13` toujours fonctionnel |
| ![Dashboard Wazuh](screenshots/04-wazuh-dashboard.png) | Interface web Wazuh (8443) connectée en administrateur : synthèse agents et alertes sur 24 h |
| ![Alertes dans Wazuh](screenshots/05-wazuh-alertes-incident.png) | Vue « Threat Hunting → Events » filtrée sur `rule.id:100210 or rule.id:5712` : les deux alertes du scénario sont indexées et visibles (agent `lab-linux-03`, niveau 12 et niveau 10) |
| ![Alertes IRIS](screenshots/06-iris-alertes.png) | Liste des alertes DFIR-IRIS : alerte `#3` Critical « [Wazuh 100210] … » déjà **Escalated** (cas `[3]`) et alerte `#4` High « [Wazuh 5712] … » en statut **New** (niveau 10 < seuil d'escalade 12) |
| ![Cas IRIS](screenshots/07-iris-cas.png) | Cas IRIS `#3` « Cas auto 100210 - lab-linux-03 » créé automatiquement, avec la note d'escalade contenant le détail de la règle Wazuh 100210 et le lien vers l'alerte `#3` |
| ![Workflow n8n](screenshots/08-n8n-workflow.png) | Workflow n8n `SOC 11-538 — Wazuh vers DFIR-IRIS` publié : Webhook Wazuh → Normaliser alerte → Créer alerte IRIS → Escalade niveau ≥ 12 ? → Escalader en cas IRIS |
| ![Exécutions n8n](screenshots/09-n8n-executions.png) | Historique des exécutions du workflow : trois exécutions webhook en succès (test à vide de validation, puis alertes `100210` et `5712`) |

**Chronologie mesurée (31/12/2026, heure de Paris)**

| Étape | Attendu | Observé |
|---|---|---|
| Dépôt de `/opt/soc-demo/incident-fim-1798729836.txt` sur `.13` | Alerte Wazuh règle `100210` niveau 12 | Alerte à 16:10:36, niveau 12, agent `lab-linux-03` ([alerts.json](logs/08-alertes-wazuh.json)) |
| Intégration Wazuh → n8n | Appel webhook HTTP 200 | `custom-soc: rule=100210 level=12 agent=lab-linux-03 http=200` |
| Traitement n8n | Alerte IRIS + escalade en cas (niveau ≥ 12) | Exécution `#2` en succès à 16:10:37 ; alerte IRIS `#3` **Critical** ; cas `#3` créé automatiquement |
| 9 échecs SSH depuis `192.168.99.50` vers `.13:22` | Alerte Wazuh règle `5712` niveau 10 | Alerte à 16:11:08, niveau 10, source `192.168.99.50` |
| Traitement n8n | Alerte IRIS, pas d'escalade (niveau < 12) | Exécution `#3` en succès à 16:11:09 ; alerte IRIS `#4` **High**, statut **New**, sans cas |
| Réponse active `firewall-drop` | Blocage de la source 300 s sur l'agent `001` | `Starting`/`add` à 16:11:08, tentatives 6 à 9 en `Connection timed out`, `delete`/`Ended` à 16:16:09 (300 s), `iptables -S INPUT` revenu à `-P INPUT ACCEPT` |
| Accès d'administration `.12 → .13` pendant le blocage | Non impacté | SSH de `.12` vers `.13` toujours possible |

Détails et limites : la source `192.168.99.50` était une adresse secondaire
ajoutée temporairement sur `ens33` de `lab-linux-02` (la VM `lab-linux-01`
restait éteinte) ; elle a été retirée après le test et n'a pas survécu au
redémarrage de la VM. Deux alertes et un cas de test créés pendant la mise au
point de l'API IRIS et le test de webhook à vide (exécution `#1` de n8n) ont
été supprimés par `DELETE /api/v2/alerts/<id>` et `/api/v2/cases/<id>` avant la
campagne finale ; le cas `#1 Initial Demo` fourni par IRIS est resté en place.
Le seuil d'escalade à 12 est volontaire : une force brute SSH isolée (niveau
10) crée une alerte à trier mais pas un cas, tandis qu'un dépôt de fichier
dans la zone sensible (niveau 12) ouvre immédiatement un cas.

Journaux détaillés :

- [État initial — lab-linux-02](logs/01-etat-initial-lab-linux-02.log), [lab-linux-03](logs/01-etat-initial-lab-linux-03.log)
- [Installation de Wazuh](logs/02-installation-wazuh.log), [vérification Wazuh](logs/02-verification-wazuh.log)
- [Configuration de l'agent](logs/04-configuration-agent.log)
- [Configuration du SIEM](logs/05-configuration-siem.log)
- [Installation de DFIR-IRIS](logs/06-installation-iris.log)
- [Installation de n8n](logs/07-installation-n8n.log)
- [Preuves du scénario incident](logs/08-preuves-incident.log)
- [Alertes Wazuh 100210 et 5712 (JSON)](logs/08-alertes-wazuh.json)
- [Réponse active sur lab-linux-03](logs/08-reponse-active-lab-linux-03.log)
- [Exécutions n8n](logs/08-executions-n8n.log)

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| Assistant Wazuh en échec à la première tentative, puis purge de `wazuh-manager` bloquée | Des daemons Wazuh résiduels tenaient les ports et le script `postrm` du paquet échouait | Processus `/var/ossec` et `filebeat` tués, `postrm` remplacé par `exit 0` pour permettre `dpkg --purge`, ports vérifiés libres avant de relancer l'assistant |
| Disque de 28 Go insuffisant pour le module vulnérabilités de Wazuh | Le miroir local des détections de vulnérabilités occupe environ 19 Go | Patch `SOC-DEMO-11-538-DISABLE-VD` de `wazuh-install.sh` : `<vulnerability-detection><enabled>no</enabled>` et `<indexer><enabled>no</enabled>` côté manager, sans toucher au flux alertes → Filebeat → indexer |
| Échecs de résolution DNS pendant les pulls Docker (`lookup … on 127.0.0.53:53: server misbehaving`) | `dnsmasq` local sur `192.168.99.12:53` renvoyait des réponses vides/SERVFAIL | Netplan de `.12` pointé sur `8.8.8.8` seul (sauvegarde `/etc/netplan/01-lab.yaml.avant-dns3`) ; les pulls ont repris |
| Intégration `custom-soc` refusée au démarrage du manager (`Unable to enable integration for: 'custom-soc'. File not found inside 'integrations'`) | Wazuh-integratord attend un lanceur exécutable **sans extension** à côté du `.py` (convention `slack`, `pagerduty`, `shuffle`) | Ajout du lanceur `custom-soc` (wrapper `sh` vers `python3 custom-soc.py`), `chown root:wazuh`, `chmod 750`, puis redémarrage du manager ; journal `Enabling integration for: 'custom-soc'` |
| API Wazuh refuse l'utilisateur `admin` (`Invalid credentials`) | L'API de sécurité utilise ses propres comptes, pas celui du dashboard | Utilisation des comptes API `wazuh` et `wazuh-wui` (mots de passe dans `/root/wazuh-api-*.txt`, non publiés) |
| Conteneur n8n en boucle de redémarrage : `EACCES: permission denied, open '/home/node/.n8n/config'` | Volume `/opt/n8n/data` créé en `root` alors que n8n tourne en utilisateur `node` (uid/gid 1000) | `chown -R 1000:1000 /opt/n8n/data` et `chmod 700` dans le script d'installation |
| Activation du workflow n8n impossible avec `--activeState=fromJson`, puis `update:workflow` déprécié | n8n v2 refuse l'activation à l'import en mode standard et a remplacé `update:workflow` | `import:workflow` puis `publish:workflow --id=socWazuhIris001`, redémarrage du conteneur pour exposer le webhook ; identifiant lu via `list:workflow --onlyId` |
| Redémarrage de l'hôte pendant le pull des images IRIS | Pulls Docker lents (~1 Mo/s) et reboot imprévu de la machine | Nettoyage des verrous `.lck` VMware, redémarrage des VM, reprise du service `soc-iris-install` ; les images `app` et `worker` finissent par se télécharger et les 6 conteneurs deviennent `healthy` |

## Durée et publication

- Durée : environ 3 h de travail effectif sur la journée du 31 décembre 2026
  (09:00–16:15 pour l'installation, les configurations et la campagne, puis
  19:40–19:55 pour les captures web, les relevés de preuve et la rédaction),
  avec un redémarrage de l'hôte en cours de route.
- Date de publication : 31 décembre 2026.
- Auteur : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- Suite possible : ajouter d'autres règles de corrélation et playbooks n8n
  (enrichissement threat intel, notification), activer TLS interne avec une
  autorité de laboratoire, tester le mode cluster Wazuh et brancher une
  supervision des composants SOC (Wazuh, IRIS, n8n) dans le tableau de bord.
