# Rapport d'audit — Centralisation des journaux avec rsyslog

Projet `01-50` · parc VMware `lab-linux-01/02/03` · 12 décembre 2026

## Fiche 1 — Contexte et besoin

Les journaux de trois serveurs Linux étaient consultés machine par machine. En cas
d'incident, il fallait ouvrir trois sessions SSH pour reconstituer une chronologie,
et rien ne garantissait qu'un journal local n'avait pas été altéré ou tronqué. Le
besoin est un point de collecte unique, chiffré, avec une preuve d'arrivée par hôte
et une conservation maîtrisée.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Collecteur | `lab-linux-02` (192.168.99.12), Ubuntu 22.04.5 |
| Clients | `lab-linux-01` (192.168.99.11), `lab-linux-03` (192.168.99.13) |
| Logiciel | rsyslog 8.2112.0 + `rsyslog-gnutls` |
| Ports | TCP 6514 (TLS), UDP 514 (secours) |
| Identité | CA « Lab Logging CA », CN serveur `log.lab`, CN clients `client01.lab` / `client03.lab` |
| Rétention | 30 jours, rotation quotidienne, compression |

## Fiche 3 — Prérequis vérifiés

1. Les trois VM répondent en SSH par clé et le compte `test` dispose de sudo.
2. `rsyslog` est actif partout, mais aucun socket 514/6514 n'écoute.
3. `rsyslog-gnutls` est absent des trois machines.
4. `/var/log/remote` n'existe pas encore.
5. Le pare-feu `ufw` est inactif ; le réseau 192.168.99.0/24 est plat.
6. AppArmor est en mode *enforce* : le profil `usr.sbin.rsyslogd` autorise
   `/var/log/**` mais pas `/etc/rsyslog/tls`.

## Fiche 4 — Architecture et flux

```
lab-linux-01 ── TCP 6514 / TLS 1.3 / mTLS ──┐
                                             ├──► lab-linux-02
lab-linux-03 ── TCP 6514 / TLS 1.3 / mTLS ──┤      ├─ /var/log/remote/lab-linux-01/AAAA-MM-JJ.log
             └─ UDP 514 (secours) ──────────┘      ├─ /var/log/remote/lab-linux-03/AAAA-MM-JJ.log
                                                    └─ logrotate 30 jours
```

Le collecteur ne reçoit pas de connexion non authentifiée : `imtcp` charge
`gtls` avec `AuthMode="x509/name"` et une liste `PermittedPeer` limitée aux deux
CN clients. Le client vérifie de son côté `StreamDriverPermittedPeers="log.lab"`.

## Fiche 5 — PKI et certificats

| Objet | Sujet | Usage |
|---|---|---|
| CA | `CN=Lab Logging CA` | signature des certificats, 10 ans |
| Serveur | `CN=log.lab`, SAN `log.lab`, `lab-linux-02`, `192.168.99.12` | authentification du collecteur |
| Client 01 | `CN=client01.lab` | authentification de `lab-linux-01` |
| Client 03 | `CN=client03.lab` | authentification de `lab-linux-03` |

Contrôles : `openssl verify -CAfile ca.crt` renvoie `OK` pour le serveur et les
deux clients. Les clés privées ne sont pas publiées : seuls les scripts de
génération et les chemins d'installation figurent dans le dépôt.

## Fiche 6 — Configuration du serveur

- `module(load="imtcp" StreamDriver.Name="gtls" StreamDriver.Mode="1"
  StreamDriver.AuthMode="x509/name" PermittedPeer=[...])`
- `module(load="imudp")` pour le flux 514 de secours.
- Template `RemoteLogs` :
  `/var/log/remote/%HOSTNAME%/%$YEAR%-%$MONTH%-%$DAY%.log`.
- `omfile` avec `dirCreateMode="0750"` et `fileCreateMode="0640"`.
- Répertoire `/var/log/remote` : `syslog:adm`, `0750`.
- Complément AppArmor : lecture de `/etc/rsyslog/tls/**`.
- Rotation : `/var/log/remote/*/*.log`, quotidienne, 30 rotations, compression,
  rechargement via `/usr/lib/rsyslog/rsyslog-rotate`.

## Fiche 7 — Configuration des clients et résilience

Chaque client installe la CA, son certificat et sa clé en
`/etc/rsyslog/tls/{ca,client}.crt|key`, puis une action `omfwd` :

- cible `192.168.99.12:6514`, protocole TCP, driver `gtls` ;
- vérification du pair `log.lab` ;
- file `LinkedList` avec `queue.filename="fwdqueue"`, `queue.maxdiskspace="50m"`,
  `queue.saveonshutdown="on"`, `action.resumeRetryCount="-1"`.

Cette configuration permet de survivre à une coupure du collecteur : les messages
restent en file et sont rejoués à la reprise, sans intervention.

## Fiche 8 — Tests et preuves

| Test | Résultat | Preuve |
|---|---|---|
| Écoute TLS 6514 | ✅ | `ss -tln` + capture 01 |
| Écoute UDP 514 | ✅ | `ss -uln` + capture 01 |
| Handshake TLS avec certificat client | ✅ TLS 1.3, `Verify return code: 0` | capture 03, journal 08 |
| Handshake sans certificat client | ✅ refusé | capture 04, journal 08 |
| Journaux des deux clients reçus | ✅ fichiers par hôte | capture 02, journal 07 |
| Message UDP 514 reçu | ✅ | capture 02, journal 07 |
| Rejeu après panne du serveur | ✅ 3/3 messages | capture 05, journal 09 |
| Rotation configurée | ✅ 30 jours | journal 11 |

## Fiche 9 — Problèmes et correctifs

| Problème | Diagnostic | Correctif |
|---|---|---|
| GnuTLS `-64` sur les clients | clé en `0600 root:root`, illisible par l'utilisateur `syslog` | clé en `0640 root:syslog` |
| `Permission denied` sur `/var/log/remote/...` | répertoire `root:root 0755` | `chown syslog:adm`, `chmod 0750` |
| Arrêt du serveur sans effet | `syslog.socket` réactivait le service | arrêter aussi `syslog.socket` |
| Verrou dpkg sur client 01 | `unattended-upgrades` en cours | attente puis relance |
| Fuseaux différents | `lab-linux-03` en UTC | documenté ; NTP traité au projet 08-358 |

## Fiche 10 — Conclusion et suite

La collecte est opérationnelle et prouvée : trois machines, un répertoire,
authentification mutuelle, rejet des clients inconnus, rejeu après panne et
rotation. Les limites restantes sont assumées :

- la CA et les certificats sont générés à la main, sans renouvellement automatique ;
- le flux UDP 514 n'est pas authentifié : il est réservé aux équipements legacy ;
- aucun alerting n'est branché sur l'absence de journaux d'un hôte.

Suite recommandée : envoyer ces fichiers vers Graylog/Wazuh, superviser le nombre
de messages par hôte et automatiser le renouvellement des certificats.
