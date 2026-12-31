# Rapport d'audit — SOC de laboratoire (Wazuh, n8n, DFIR-IRIS)

Projet `11-538` · parc VMware `lab-linux-02/03` · 31 décembre 2026

## Fiche 1 — Contexte et besoin

Le parc ne disposait ni de collecte centralisée des événements de sécurité, ni
de traitement automatique des alertes, ni d'outil de gestion d'incident. Une
force brute SSH ou un dépôt de fichier sur un serveur n'aurait laissé qu'une
ligne dans `/var/log/auth.log` ou sur le disque de la machine concernée. Le
besoin est une chaîne SOC complète et **prouvée de bout en bout** en
laboratoire : un SIEM qui détecte et déclenche une réponse active, un SOAR qui
normalise et route l'alerte, et une gestion de cas qui ouvre une enquête. Le
projet démontre deux scénarios réels : dépôt de fichier dans une zone
surveillée (FIM) et force brute SSH.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| SIEM / SOAR / cas | `lab-linux-02` (192.168.99.12) — Ubuntu 22.04.5, 2 vCPU, 6 Go RAM, 28 Go |
| Agent surveillé | `lab-linux-03` (192.168.99.13) — Ubuntu 22.04.5, agent Wazuh ID `001` |
| SIEM | Wazuh 4.14.12 all-in-one : indexer, manager, dashboard 8443, Filebeat 7.10.2 |
| SOAR | n8n 2.50.23, conteneur Docker, port 5678 |
| Gestion de cas | DFIR-IRIS v3.0.0, 6 conteneurs Docker (app, worker, frontend, nginx, db PostgreSQL 18, rabbitmq), port 9443 |
| Règles | règle locale `100210` (niveau 12) ; règles du jeu Wazuh `5710`/`5712` (force brute SSH, niveau 10) |
| Intégration | `custom-soc.py` → webhook n8n `/webhook/soc-alert`, niveau ≥ 10 |
| Réponse active | `firewall-drop`, agent `001`, règle `5712`, 300 s |
| Source d'attaque simulée | adresse secondaire `192.168.99.50/24` sur `ens33` de `.12` (le temps du test) |
| Accès | SSH par clé (`test`, sudo), secrets générés localement et absents du dépôt |

## Fiche 3 — Prérequis vérifiés

1. État initial relevé sur `.12` et `.13` : Wazuh, Docker et IRIS absents,
   SSH actif, `/opt/soc-demo` inexistant ; ressources libres suffisantes
   (16 Go sur 28 Go côté `.12`, 2,1 Go sur 9,8 Go côté `.13`).
2. Réseau `192.168.99.0/24` plat entre les VM, parenthèse DNS corrigée sur `.12`
   (voir fiche 9).
3. Wazuh 4.14.12 installable via l'assistant officiel ; l'API REST accepte les
   comptes `wazuh` / `wazuh-wui`.
4. Docker Engine 29.1.3 et plugin compose 2.40.3 disponibles dans les dépôts
   Ubuntu 22.04 ; dépôt `dfir-iris/iris-web` tag `v3.0.0` cloné.
5. Image `n8nio/n8n:2.50.23` disponible ; n8n v2 gère `import:workflow` et
   `publish:workflow`.
6. `sshpass` et le client SSH sont présents sur `.12` pour le scénario.
7. Les secrets (mots de passe Wazuh, `.env` IRIS, clé API IRIS, `n8n.env`)
   restent sur `.12` dans des fichiers `600` ; les logs publiés sont expurgés.

## Fiche 4 — Architecture et flux

```
                 ┌──────────────────────── lab-linux-02 (192.168.99.12) ───────────────────────┐
lab-linux-03     │                                                                              │
 (192.168.99.13) │  Wazuh manager ──(règle 100210 niv.12 / 5712 niv.10)──► alerts.json          │
  agent 001 ────►│       │                                                    │                 │
  auth.log       │       ├─ intégration custom-soc.py (niv. ≥ 10) ──► n8n :5678               │
  /opt/soc-demo  │       │                                            │                       │
  (FIM temps réel)│      └─ réponse active firewall-drop (5712, 300 s) │ POST /api/v2/alerts   │
                 │                                                    ▼                       │
                 │  Wazuh indexer (9200) ◄─ Filebeat ─ alerts   DFIR-IRIS :9443              │
                 │  Wazuh dashboard (8443)                        └─ si niv. ≥ 12 : escalade  │
                 │                                                   en cas (case #3)         │
                 └──────────────────────────────────────────────────────────────────────────────┘
                                   ▲
                    source de test 192.168.99.50 (secondaire ens33)
```

Le flux nominal est : événement agent → règle manager → **deux branches
parallèles** (intégration SOAR et, pour 5712, réponse active) → alerte IRIS et
escalade conditionnelle en cas. L'agent `001` est la seule cible de la réponse
active (`defined-agent` + `agent_id 001`) : le blocage ne s'applique pas au
serveur `.12` ni aux autres machines du parc.

## Fiche 5 — Détections et automatisation

| Élément | Valeur | Rôle |
|---|---|---|
| Règle locale `100210` | niveau 12, `if_sid 550,553,554`, `file ^/opt/soc-demo/` | détecte dépôt, modification ou suppression dans la zone FIM |
| Règle Wazuh `5712` | niveau 10, 8 occurrences de `5710` en 120 s, même IP source | détecte la force brute SSH avec utilisateurs inexistants |
| Intégration `custom-soc` | `<level>10</level>`, POST JSON vers `http://192.168.99.12:5678/webhook/soc-alert` | envoie chaque alerte du seuil au SOAR |
| Workflow n8n `socWazuhIris001` | Webhook → Code (normalisation) → HTTP POST alerte IRIS → IF niveau ≥ 12 → HTTP POST escalade | crée l'alerte IRIS (sévérité 6/5/3 selon le niveau) et le cas automatique |
| Mapping sévérité IRIS | niveau ≥ 12 → `Critical` (6) ; ≥ 10 → `High` (5) ; sinon `Informational` (3) | classe l'alerte dans IRIS |
| Réponse active | `firewall-drop`, `rules_id 5712`, `timeout 300`, agent `001` | bloque l'IP source 300 s sur `lab-linux-03` |

Les deux parcours sont volontairement distincts : `100210` (niveau 12) crée
une alerte **et** un cas, `5712` (niveau 10) crée une alerte `High` sans cas
mais déclenche un blocage immédiat de la source. Une alerte de test à vide
(postée avant la campagne pour valider le webhook) a créé une alerte
`Informational` supprimée ensuite.

## Fiche 6 — Configuration des composants

- **Wazuh manager** (`/var/ossec/etc/ossec.conf`) : blocs `integration`,
  `command` et `active-response` ajoutés par `scripts/05-configurer-siem.sh`
  (idempotent, sauvegarde `.orig`). Le module `vulnerability-detection` et le
  connecteur indexer du manager sont désactivés pour le format disque du lab.
- **Règle locale** : `/var/ossec/etc/rules/local_rules.xml` (1 règle, groupe
  `soc_demo,syscheck`).
- **Intégration** : `/var/ossec/integrations/custom-soc.py` + lanceur
  exécutable `custom-soc` (sans extension), `root:wazuh` `750` ; journal
  dédié `/var/ossec/logs/soc-integration.log` (`660 root:wazuh`).
- **Agent** (`lab-linux-03`) : blocs `localfile /var/log/auth.log` et
  `syscheck /opt/soc-demo` (`realtime="yes"`, `report_changes="yes"`,
  `check_all="yes"`) insérés dans `/var/ossec/etc/ossec.conf`.
- **DFIR-IRIS** : dépôt `v3.0.0`, `.env` généré localement (mots de passe
  PostgreSQL, clés secrètes, mot de passe et clé API administrateur aléatoires),
  certificat auto-signé `CN=192.168.99.12`, pile Docker composée.
- **n8n** : conteneur `--restart unless-stopped`, volume `/opt/n8n/data`
  (`1000:1000`, `700`), `/root/n8n.env` (`600`) contenant `IRIS_BASE_URL` et
  `IRIS_API_KEY` ; workflow importé puis publié, webhook actif.
- **Secrets** : mots de passe Wazuh dans `/root/wazuh-admin-password.txt`,
  `/root/wazuh-api-wazuh.txt`, `/root/wazuh-api-wazuh-wui.txt` ; clé API IRIS
  dans `/root/iris-admin-api-key.txt` ; aucun secret dans le dépôt.

## Fiche 7 — Journalisation, preuves et conservation

- **Wazuh** : `/var/ossec/logs/alerts/alerts.json` (toutes les alertes),
  `ossec.log` (cycle de vie manager et intégrations), `soc-integration.log`
  (une ligne par POST vers n8n avec code HTTP).
- **Agent** : `/var/log/auth.log` (source), `/var/ossec/logs/active-responses.log`
  (trace `Starting`/`add`/`delete`/`Ended` de `firewall-drop` et IP bloquée).
- **IRIS** : alertes et cas consultables via l'API v2 (`/api/v2/alerts`,
  `/api/v2/cases`) et l'interface web ; historique d'escalade conservé.
- **n8n** : table `execution_entity` de `database.sqlite` (statut, workflow,
  début/fin) ; l'UI affiche trois exécutions en succès.
- **Dépôt** : journaux horodatés dans `logs/` (`08-preuves-incident.log`,
  `08-alertes-wazuh.json`, `08-reponse-active-lab-linux-03.log`,
  `08-executions-n8n.log`) et captures dans `screenshots/`. Les secrets sont
  expurgés et les captures ne montrent aucun mot de passe.

## Fiche 8 — Tests et preuves

| Test | Résultat | Preuve |
|---|---|---|
| Services Wazuh actifs et activés, ports attendus | ✅ indexer/manager/dashboard/filebeat actifs, ports 8443/9200/1514/1515/55000 | capture 01, journal 02 |
| Agent `001` actif dans l'API | ✅ `lab-linux-03` `Active` | journal 02, capture 01 |
| Pile IRIS saine | ✅ 6 conteneurs `healthy`, HTTP 200 sur 9443 | journal 06 |
| n8n actif et workflow publié | ✅ `socWazuhIris001` actif, webhook POST 200 | journal 07, captures 08/09 |
| Dépôt FIM dans `/opt/soc-demo` | ✅ règle `100210` niveau 12 à 16:10:36 | `08-alertes-wazuh.json`, capture 05 |
| Intégration Wazuh → n8n | ✅ `http=200` pour `100210` et `5712` | `08-preuves-incident.log`, capture 02 |
| Alerte IRIS + escalade automatique | ✅ alerte `#3` Critical → cas `#3` créé à 16:10:37 | captures 06/07, `08-preuves-incident.log` |
| 9 échecs SSH depuis `192.168.99.50` | ✅ règle `5712` niveau 10 à 16:11:08 | `08-alertes-wazuh.json`, capture 05 |
| Alerte IRIS `5712` sans escalade | ✅ alerte `#4` High, statut New, aucun cas | capture 06, `08-preuves-incident.log` |
| Réponse active `firewall-drop` | ✅ `add` 16:11:08, source bloquée (timeout dès la 6ᵉ tentative), `delete` 16:16:09 (300 s) | `08-reponse-active-lab-linux-03.log`, capture 03 |
| Admin `.12 → .13` non bloqué | ✅ SSH toujours fonctionnel pendant le blocage | capture 03 |
| Exécutions n8n | ✅ 3 exécutions webhook en succès (#1 test, #2 FIM, #3 force brute) | capture 09, `08-executions-n8n.log` |

## Fiche 9 — Problèmes et correctifs

| Problème | Diagnostic | Correctif |
|---|---|---|
| Première installation Wazuh en échec, purge `wazuh-manager` bloquée | daemons résiduels et `postrm` du paquet en erreur | processus tués, `postrm` neutralisé (`exit 0`) puis `dpkg --purge`, ports libérés, relance de l'assistant |
| Disque 28 Go trop petit pour le miroir vulnérabilités | `vulnerability-detection` occupe ~19 Go | désactivation de `vulnerability-detection` et du connecteur indexer côté manager (patch de l'assistant) |
| Pulls Docker en échec sur `lookup … on 127.0.0.53:53: server misbehaving` | `dnsmasq` local de `.12` renvoyait SERVFAIL | DNS netplan basculé sur `8.8.8.8` (sauvegarde `.avant-dns3`) |
| `custom-soc` non chargé par wazuh-integratord | absence de lanceur exécutable sans extension | ajout du wrapper `custom-soc`, droits `750 root:wazuh`, redémarrage manager |
| API Wazuh refuse `admin` (`Invalid credentials`) | l'API a ses propres comptes | utilisation de `wazuh` / `wazuh-wui` avec les mots de passe dédiés |
| n8n en crash loop `EACCES /home/node/.n8n/config` | volume possédé par root, conteneur en uid 1000 | `chown -R 1000:1000 /opt/n8n/data`, `chmod 700` |
| Activation workflow impossible (`--activeState=fromJson`) puis `update:workflow` déprécié | changement de comportement de n8n v2 | `import:workflow` + `publish:workflow --id=…` + redémarrage |
| Reboot hôte pendant le pull IRIS | pulls lents (~1 Mo/s), arrêt brutal des VM | verrous `.lck` nettoyés, VM redémarrées, service de pull repris, 6 conteneurs `healthy` |
| Alertes/cas de test dans IRIS et exécution n8n à vide | validation API et test du webhook avant la campagne | suppression des alertes/cas de test via `DELETE`, test à vide conservé dans l'historique n8n et documenté |

## Fiche 10 — Conclusion et suite

La chaîne SOC est opérationnelle et chaque maillon a été vérifié sur un
incident réel : l'agent remonte l'événement, Wazuh applique la règle et
déclenche à la fois l'intégration SOAR et la réponse active, n8n crée l'alerte
DFIR-IRIS et escalade en cas au-dessus du seuil, et le blocage `firewall-drop`
est observé puis relâché après 300 s. Limites assumées :

- laboratoire mono-site, sans haute disponibilité ni sauvegarde des données
  IRIS/Wazuh ;
- certificats TLS auto-signés et comptes locaux, sans annuaire ni SSO ;
- module vulnérabilités de Wazuh désactivé faute de disque ;
- source d'attaque simulée par une adresse secondaire sur `.12` plutôt qu'une
  VM attaquante dédiée ;
- règles couvertes limitées à deux scénarios (FIM et force brute SSH), sans
  enrichissement threat intelligence ni notifications externes.

Suite recommandée : ajouter des playbooks n8n (notification, enrichissement,
blocage conditionnel), de nouvelles règles de corrélation (élévation de
privilèges, modification de comptes, connexions échouées sur d'autres
services), une VM d'attaque dédiée dans le lab, puis tester la montée en
charge et la supervision des composants SOC eux-mêmes.
