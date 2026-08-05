# Configurer rsyslog pour centraliser les logs de plusieurs serveurs Linux

## Objectif

Faire de `lab-linux-02` le collecteur de journaux du lab et y envoyer les logs de
`lab-linux-01` et `lab-linux-03`, sans passer par un partage de fichiers ni une
lecture manuelle sur chaque machine. Le transport est chiffré (TLS 1.3) et
authentifié dans les deux sens : le client vérifie le serveur, le serveur refuse
tout client qui ne présente pas un certificat signé par la CA du labo. Un flux
UDP 514 reste ouvert pour les équipements qui ne savent pas faire de TLS.

Le projet ne se contente pas d'afficher une configuration : il prouve le
handshake, le rejet d'un client non certifié, l'arrivée des messages des trois
machines dans une arborescence unique, et le rejeu des messages après une panne
du serveur.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | VMware Workstation 17, réseau `vmnet8` 192.168.99.0/24 |
| Serveur de logs | `lab-linux-02` — Ubuntu 22.04.5 LTS, 192.168.99.12 |
| Clients | `lab-linux-01` (192.168.99.11) et `lab-linux-03` (192.168.99.13), Ubuntu 22.04.5 |
| Logiciel | rsyslog 8.2112.0, `rsyslog-gnutls`, logrotate 3.19 |
| Transport | TCP 6514 en TLS 1.3 avec certificats clients ; UDP 514 en secours |
| PKI | CA locale « Lab Logging CA », RSA 2048, validité 10 ans ; certificats serveur et clients 825 jours |
| Stockage | `/var/log/remote/<hôte>/<AAAA-MM-JJ>.log`, rotation quotidienne sur 30 jours |
| Accès | SSH par clé (`test`, sudo), scripts exécutés depuis le poste d'administration |

## Architecture

![Architecture de la centralisation rsyslog](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg).

Les clients n'écrivent pas directement dans le répertoire du serveur : ils
ouvrent une session TLS vers `log.lab` (CN du certificat serveur), présentent
leur propre certificat et poussent les messages via `omfwd`. Le serveur écrit
un fichier par machine et par jour à l'aide du template `RemoteLogs`.

## Étapes clés

1. **État des lieux** sur les trois VM : rsyslog actif mais aucun écouteur
   514/6514, `rsyslog-gnutls` absent, `/var/log/remote` inexistant
   ([`scripts/01-etat-initial.sh`](scripts/01-etat-initial.sh),
   [journal 01](logs/01-etat-initial-lab-linux-01.log)).
2. **Fabrication de la PKI** : CA, certificat serveur (`CN=log.lab`, SAN
   `log.lab`, `lab-linux-02`, `192.168.99.12`) et un certificat par client
   (`client01.lab`, `client03.lab`), tous vérifiés par `openssl verify`
   ([`scripts/02-generer-pki.sh`](scripts/02-generer-pki.sh),
   [journal 02](logs/02-generation-pki.log)).
3. **Installation du serveur** : `rsyslog-gnutls`, complément AppArmor pour
   `/etc/rsyslog/tls`, certificats en `0640 root:syslog`, écoute TLS 6514 et
   UDP 514, template de stockage
   ([`scripts/03-installer-serveur.sh`](scripts/03-installer-serveur.sh),
   [configuration](configs/10-remote-server.conf),
   [journal 03](logs/03-installation-serveur.log)).
4. **Installation des clients** : CA + certificat propre à chaque machine,
   action `omfwd` en TLS avec `StreamDriverPermittedPeers="log.lab"` et file
   disque-assistée qui conserve les messages si le serveur tombe
   ([`scripts/04-installer-client.sh`](scripts/04-installer-client.sh),
   [configuration](configs/50-remote.conf),
   [journal client 01](logs/04-installation-client-01.log),
   [journal client 03](logs/05-installation-client-03.log)).
5. **Envoi de messages** depuis les deux clients, avec `logger`, plus un
   message UDP 514 émis depuis `lab-linux-03`
   ([`scripts/05-envoyer-messages.sh`](scripts/05-envoyer-messages.sh)).
6. **Vérification de la collecte** : fichiers par hôte, permissions, connexions
   établies ([`scripts/06-verifier-centralisation.sh`](scripts/06-verifier-centralisation.sh),
   [journal 07](logs/07-centralisation.log)).
7. **Contrôle TLS** : handshake nominal avec `openssl s_client`, puis tentative
   sans certificat client et relevé du rejet côté serveur
   ([`scripts/07-tester-tls.sh`](scripts/07-tester-tls.sh),
   [journal 08](logs/08-test-tls.log)).
8. **Test de panne** : arrêt de `rsyslog.service` **et** de `syslog.socket`,
   trois messages émis depuis `lab-linux-01`, redémarrage, rejeu automatique
   ([`scripts/08-tester-file-attente.sh`](scripts/08-tester-file-attente.sh),
   [journal 09](logs/09-test-file-attente.log)).
9. **Vérification finale** : écoute, permissions, volumétrie par hôte,
   simulation de rotation, validité du certificat
   ([`scripts/09-verification-finale.sh`](scripts/09-verification-finale.sh),
   [journal 11](logs/11-verification-finale.log)).

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![écoute](screenshots/01-serveur-ecoute-tls.png) | Le collecteur écoute en TLS sur `0.0.0.0:6514` et en UDP sur `514`, présente le certificat `CN=log.lab` et n'autorise que `client01.lab` et `client03.lab` |
| ![journaux](screenshots/02-logs-centralises.png) | Les fichiers `lab-linux-01/2026-12-12.log` et `lab-linux-03/2026-12-12.log` existent en `0640 syslog:syslog`, avec les messages des deux clients et le message UDP 514 |
| ![TLS](screenshots/03-tls-verifie.png) | Handshake réussi en **TLS 1.3**, cipher `TLS_AES_256_GCM_SHA384`, `Verify return code: 0 (ok)` : le client authentifie le serveur par la CA |
| ![sans certificat](screenshots/04-tls-sans-certificat.png) | Un client sans certificat est rejeté : `peer did not provide a certificate, not permitted to talk to it`, session fermée |
| ![rejeu](screenshots/05-file-attente.png) | Les trois messages émis pendant l'arrêt du serveur arrivent après redémarrage, et les connexions TLS sont rétablies |
| ![client](screenshots/06-client-tls.png) | Côté `lab-linux-01` : rsyslog actif, connexion établie vers `192.168.99.12:6514`, certificat `CN=client01.lab`, configuration `omfwd` et `queue.type="LinkedList"` |

**Mesures relevées**

- `openssl s_client` : `TLSv1.3`, `TLS_AES_256_GCM_SHA384`, `Verify return code: 0 (ok)`.
- Client non certifié : rejet journalisé par le serveur, aucune écriture.
- Panne serveur : 3 messages émis à `04:17:32`, rejoués à `04:17:32` après reprise (fichier `lab-linux-01/2026-12-12.log`).
- Rotation : `rotating pattern: /var/log/remote/*/*.log after 1 days (30 rotations)`.
- Permissions : fichiers `0640 syslog:syslog`, répertoire `/var/log/remote` en `0750 syslog:adm`.

Journaux détaillés :

- [État initial — lab-linux-01](logs/01-etat-initial-lab-linux-01.log), [02](logs/01-etat-initial-lab-linux-02.log), [03](logs/01-etat-initial-lab-linux-03.log)
- [Génération de la PKI](logs/02-generation-pki.log)
- [Installation du serveur](logs/03-installation-serveur.log) et [premier essai en échec (permissions)](logs/03a-echec-permissions-serveur.log)
- [Installation client 01](logs/04-installation-client-01.log), [client 03](logs/05-installation-client-03.log) et [échec initial (clé illisible)](logs/04a-echec-permissions-client.log)
- [Envoi depuis lab-linux-01](logs/06-envoi-lab-linux-01.log), [depuis lab-linux-03](logs/06-envoi-lab-linux-03.log)
- [Collecte vérifiée](logs/07-centralisation.log), [contrôle TLS](logs/08-test-tls.log), [rejeu après panne](logs/09-test-file-attente.log)
- [Diagnostic des permissions](logs/10-diagnostic-permissions.log), [vérification finale](logs/11-verification-finale.log)

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| `error adding our certificate. GnuTLS error -64` sur les clients | La clé privée était installée en `0600 root:root` ; rsyslog abandonne ses privilèges et tourne sous `syslog`, qui ne pouvait pas la lire | Installer la clé en `0640 root:syslog` et redémarrer rsyslog |
| `creating parent directories for file '/var/log/remote/lab-linux-03/...' failed: Permission denied` | `/var/log/remote` appartenait à `root:root` en `0755`, alors que rsyslog écrit en tant que `syslog` | `chown syslog:adm` + `chmod 0750` sur le répertoire, puis redémarrage |
| `systemctl stop rsyslog` n'arrêtait pas réellement le service | `syslog.socket` réactivait le service à la première connexion | Arrêter `rsyslog.service` **et** `syslog.socket` pour le test de panne |
| `Could not get lock /var/lib/dpkg/lock-frontend` sur `lab-linux-01` | `unattended-upgrades` tenait le verrou pendant l'installation du client | Attendre la fin de la mise à jour et relancer le script |
| Les horodatages de `lab-linux-03` sont en UTC, ceux du serveur en `+01:00` | La VM 03 n'a pas le même fuseau que les deux autres | Comportement attendu : rsyslog conserve l'heure de l'émetteur ; le projet 08-358 traite la synchronisation NTP du parc |

Le détail des erreurs est conservé dans
[`logs/10-diagnostic-permissions.log`](logs/10-diagnostic-permissions.log) et
dans les journaux « échec » ci-dessus.

## Durée et publication

- Durée : environ 1 heure (préparation, PKI, configuration, tests et captures).
- Date de publication : 12 décembre 2026.
- Auteur : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- Suite possible : envoyer ces journaux vers Graylog ou Wazuh, ajouter une alerte
  sur l'absence de logs d'un hôte, et automatiser le renouvellement des
  certificats.
