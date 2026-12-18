# Rapport d'audit — Zeek pour analyser le trafic réseau

Projet `11-515` · parc VMware `lab-linux-01/02/03` · 18 décembre 2026

## Fiche 1 — Contexte et besoin

`lab-linux-02` exposait déjà Apache sur :80, OpenSSH sur :22 et Suricata en
mode IDS, mais aucun outil ne produisait de journaux applicatifs structurés
par protocole (HTTP, DNS, SSH, connexions). L'objectif est de déployer Zeek
comme capteur réseau sur `ens33`, d'écrire des détections maison au-dessus de
ses événements, puis de démontrer le silence sur trafic légitime et le
déclenchement sur des signaux réels émis depuis une autre VM.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Capteur | `lab-linux-02` — 192.168.99.12, `ens33`, Ubuntu 22.04.5 |
| Source du trafic | `lab-linux-01` — 192.168.99.11 |
| Administration | 192.168.99.1 (SSH, scripts `vmexec`/`vmshot`) |
| Hors test | `lab-linux-03` — 192.168.99.13 |
| Moteur | Zeek 9.0.2-0 (OBS `security:/zeek`, Ubuntu 22.04) |
| Mode | standalone ZeekControl, interface `ens33`, 1 nœud |
| Services cibles | Apache 2.4 (:80), OpenSSH (:22), dnsmasq de labo (:53) |
| Journalisation | `/opt/zeek/logs/current/*.log` |
| Scripts maison | `lab-detection.zeek` : 4 gestionnaires d'événements, 4 notices |
| Coexistence | Suricata 6.0.4 reste actif sur `ens33` (projet 11-514) |

## Fiche 3 — Prérequis vérifiés

Relevés effectués le 18/12/2026 avant déploiement :

1. `zeek`, `zeekctl` et `/opt/zeek` absents des trois VM ; aucun dépôt Zeek
   configuré ; paquet `zeek` absent d'Ubuntu 22.04 (`Candidate: (none)`).
2. Le dépôt openSUSE OBS `download.opensuse.org/repositories/security:/zeek/`
   pour `xUbuntu_22.04` répond en HTTP et sa clé GPG est téléchargeable ;
   version candidate : `9.0.2-0`.
3. `lab-linux-02` dispose de 2 vCPU, 2,9 Go de RAM (≈ 1,9 Go libres) et
   17 Go libres sur `/` ; Apache, SSH et Suricata y sont actifs.
4. UDP/53 est libre sur 192.168.99.12 (systemd-resolved n'écoute que sur
   127.0.0.53:53), ce qui permet un résolveur de labo non intrusif.
5. Les trois VM communiquent sur 192.168.99.0/24 ; `lab-linux-01` dispose de
   `curl`, `dig` et `ssh`.
6. Le trafic unicast destiné à `.12` est visible par le capteur ; le trafic
   DNS sortant de `.11` vers la passerelle NAT `.2` ne traverse pas `.12`
   (d'où le résolveur dnsmasq local pour produire un `dns.log`).

## Fiche 4 — Architecture et flux

```
lab-linux-01 (.11)                                 lab-linux-02 (.12)
  curl / dig / ssh  ─── HTTP 80, DNS 53, SSH 22 ───►  Apache :80 · dnsmasq :53 · sshd :22
                                                        │
                                               ens33 (capture)
                                                        │
                                                  Zeek 9.0.2 standalone
                                                  site/local.zeek
                                                        │  @load lab-detection
                                                        ▼
                              ┌─────────────────────────┼─────────────────────────┐
                              ▼                         ▼                         ▼
                     journaux natifs            lab-detection.zeek           stats.log
              conn · http · dns · ssh · ssl    4 événements / 4 notices      0 paquet perdu
                              │                         │
                              └───────────────► notice.log (5 LAB::)
```

Le capteur en mode standalone sur `ens33` voit tout le trafic adressé à
`lab-linux-02`. En production, on placerait Zeek sur un port miroir (SPAN) ou
un TAP, ou en cluster manager/workers pour absorber un débit plus élevé.

## Fiche 5 — Détections maison

Script : `configs/lab-detection.zeek`, installé dans
`/opt/zeek/share/zeek/site/lab-detection.zeek`, chargé par
`@load lab-detection` dans `site/local.zeek`.

| Règle | Événement | Condition | Notice | Déclenchements |
|---|---|---|---|---|
| Scanner Nikto | `http_header` | `is_orig`, nom d'en-tête `USER-AGENT`, valeur contenant `Nikto` (casse ignorée) | `LAB::Scan_Web_Nikto` | 1 |
| Chemin sensible | `http_request` | URI contenant `/.env` ou `/.git/config` | `LAB::Sensitive_Path` | 2 |
| DNS d'exfiltration | `dns_request` | requête contenant `exfil.lab.test` | `LAB::DNS_Exfiltration` | 1 |
| Rafale SSH | `new_connection` | port destination 22, source ≠ 192.168.99.1, ≥ 5 connexions en 10 s par source | `LAB::SSH_Burst` | 1 |

Détails d'implémentation :

- `SSH_Burst` conserve les horodatages par `addr` source dans un
  `table[addr] of set[time]`, purge les entrées de plus de 10 s, puis remet le
  compteur à zéro après l'émission de la notice.
- La source `192.168.99.1` (poste d'administration) est exclue pour éviter que
  les scripts SSH de gestion ne déclenchent la règle.
- Zeek 9 normalise les noms d'en-têtes HTTP en majuscules (`USER-AGENT`) : le
  motif compare donc des classes de caractères `[Uu][Ss]...` plutôt qu'une
  casse unique.
- La policy intégrée `policy/protocols/ssh/detect-bruteforcing` n'a pas été
  retenue : avec OpenSSH 8.9, l'authentification est chiffrée et `ssh.log`
  affiche `auth_success=-`, `auth_attempts=0`. La rafale est donc détectée au
  niveau TCP, ce qui reste vrai même avec un chiffrement de transport.

## Fiche 6 — Configuration Zeek et DNS

- Dépôt : `deb https://download.opensuse.org/repositories/security:/zeek/xUbuntu_22.04/ /`
  et clé dans `/etc/apt/trusted.gpg.d/security_zeek.gpg` ; paquets `zeek 9.0.2-0`
  et `zeekctl`, installation dans `/opt/zeek`.
- `/opt/zeek/etc/node.cfg` : `[zeek]`, `type=standalone`, `interface=ens33`
  (original conservé en `node.cfg.orig`).
- `/opt/zeek/etc/networks.cfg` : ajout de `192.168.99.0/24 Lab VMware vmnet8`.
- `/opt/zeek/share/zeek/site/local.zeek` : original conservé en
  `local.zeek.orig`, seule ligne ajoutée `@load lab-detection`.
- Unité systemd `/etc/systemd/system/zeek.service` (oneshot,
  `ExecStart=/opt/zeek/bin/zeekctl deploy`, `ExecStop=/opt/zeek/bin/zeekctl stop`),
  activée et démarrée : `active / enabled`.
- dnsmasq : écoute `192.168.99.12:53` (`bind-interfaces`), sans toucher à
  systemd-resolved ; zones `www.lab.test` et `exfil.lab.test` → 192.168.99.12.
- Validation statique : `zeek -b` sur `lab-detection.zeek` et `local.zeek` OK ;
  `zeekctl status` : nœud `zeek standalone localhost running`.

## Fiche 7 — Journalisation et intégrité

- `/opt/zeek/logs/current/` : 16 fichiers `.log` au moment du contrôle, dont
  `conn.log`, `http.log`, `dns.log`, `ssh.log`, `notice.log`, `stats.log`,
  `ssl.log`, `files.log`, `weird.log`, `reporter.log`.
- `http.log` contient les méthodes, URI, User-Agent et hôtes ; `dns.log` les
  requêtes et types ; `ssh.log` les sessions ; `conn.log` les états et
  l'historique de paquets ; `notice.log` les notices horodatées.
- Les lectures se font avec `sudo` ou via `vmexec` (les journaux appartiennent
  à `root:zeek`). `zeek-cut` formate les colonnes et `-d` rend les horodatages
  lisibles.
- `stats.log` : `pkts_dropped = 0` au dernier relevé.
- La notice système `CaptureLoss::Too_Little_Traffic` apparaît parfois sur un
  segment calme : ce n'est pas une détection du labo, et les synthèses
  comptent uniquement les notices `LAB::`.
- Bruit de fond observé dans `conn.log` (hors test) : flux TLS 6514 de
  rsyslog (projet 01-50) et trafic de supervision ; ils n'ont produit aucune
  notice `LAB::`.

## Fiche 8 — Tests et preuves

Campagne du 18/12/2026 à 11:06:48–11:06:50, depuis `lab-linux-01` :

| Test | Attendu | Résultat | Preuve |
|---|---|---|---|
| `GET /` et `GET /index.html` | 0 notice | ✅ 0 notice | `http.log` (capture 04), journal 06 |
| DNS `www.lab.test` | 0 notice | ✅ 0 notice | `dns.log` (capture 04) |
| `GET /.env` (Apache 404) | `LAB::Sensitive_Path` | ✅ 1 notice | captures 03/04, journaux 05/06 |
| `GET /` avec `UA Nikto/2.5.0` | `LAB::Scan_Web_Nikto` | ✅ 1 notice | captures 03/04, journaux 05/06 |
| `GET /.git/config` (404) | `LAB::Sensitive_Path` | ✅ 1 notice | captures 03/04, journaux 05/06 |
| DNS `exfil.lab.test` | `LAB::DNS_Exfiltration` | ✅ 1 notice | captures 03/04, journaux 05/06 |
| 6 connexions SSH en < 10 s | `LAB::SSH_Burst` (seuil 5) | ✅ 1 notice | captures 03/05, journaux 05/06 |
| Total trafic suspect | 5 notices LAB | ✅ **5 notices** | capture 03, journal 06 |
| `conn.log` depuis `.11` | 6 vers :22, 5 vers :80, 2 vers :53 | ✅ conforme | capture 05, journal 06 |
| `ssh.log` depuis `.11` | 6 sessions | ✅ 6 sessions (`auth_success=-`) | capture 05, journal 06 |
| Service et configuration | actif, activé, syntaxe OK | ✅ `active/enabled`, 2 scripts OK | captures 01/06, journal 07 |
| Pertes de paquets | 0 | ✅ `pkts_dropped=0` | captures 01/06, journal 07 |

## Fiche 9 — Problèmes et correctifs

| Problème | Diagnostic | Correctif |
|---|---|---|
| `apt-cache policy zeek` sans candidat | Paquet hors dépôts Ubuntu 22.04 | Dépôt OBS `security:/zeek` + clé GPG |
| Règle Nikto muette au premier test | En-tête normalisé `USER-AGENT` par Zeek 9 | Motif `[Uu][Ss][Ee]...` sur nom et valeur |
| `http.log` sans `status_code` sur les requêtes | Zeek journalise requête et réponse sur deux lignes distinctes ; le code 200/404 est sur la ligne réponse | Lecture des deux lignes ; ne pas confondre avec une erreur |
| Policy SSH intégrée inactive | OpenSSH chiffre l'authentification, `ssh.log` sans résultat | Détection sur rafale de connexions TCP (`new_connection`) |
| Seconde notice `SSH_Burst` depuis `192.168.99.1` | `vmexec.py`/`vmshot.py` ouvrent plusieurs SSH en quelques secondes | Exclusion de la source d'administration |
| Pas de `dns.log` pour les requêtes de `.11` | Requêtes envoyées à la passerelle NAT `.2` | dnsmasq local sur `.12:53` + requêtes `dig @.12` |
| Notice parasite `CaptureLoss::Too_Little_Traffic` | Policy système sur réseau peu actif | Filtrage des synthèses sur `^LAB::`, expliqué dans l'audit |
| `ls`/`zeek-cut` en erreur de permission depuis `test` | Journaux `root:zeek`, redirections faites avant `sudo` | Commandes de lecture encapsulées dans `sudo bash -c` |
| Nombre de lignes `conn.log` instable après captures | Chaque connexion SSH d'administration ajoute une ligne | Preuves basées sur le filtrage de la source `.11` |

## Fiche 10 — Conclusion et suite

Le capteur Zeek est opérationnel, activé au démarrage, sans perte de paquets,
et les quatre détections maison se comportent comme prévu : aucune notice sur
le trafic légitime, cinq notices sur le trafic suspect, avec les journaux
natifs correspondants. Limites assumées :

- nœud unique standalone, sans répartition de charge ni haute disponibilité ;
- pas d'expédition des notices vers un SIEM ni de corrélation avec les alertes
  Suricata du projet 11-514 ;
- les règles sont spécifiques au labo (un seul domaine `lab.test`, pas de
  couverture de plusieurs scanners ou chemins sensibles) ;
- dnsmasq est un composant de test pour rendre le DNS observable, pas le
  résolveur de production du serveur ;
- la détection SSH mesure le volume de connexions, pas des identifiants
  compromis (limite imposée par le chiffrement de l'authentification).

Suite recommandée : passer en cluster ZeekControl (manager + workers), ajouter
des paquets `zkg` (JA3/JA3S, détection de tunneling DNS), envoyer `notice.log`
et `eve.json` vers Wazuh/Graylog, puis créer des tableaux de bord communs
Zeek + Suricata.
