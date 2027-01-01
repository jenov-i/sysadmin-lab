# Installer et configurer un serveur SSH avec bannière et logs détaillés

## Objectif

Verrouiller un serveur OpenSSH : accès par clé uniquement, root interdit sauf
depuis la passerelle d'administration, bannière légale avant authentification,
et journalisation détaillée dans un fichier dédié. Six connexions réelles
prouvent que chaque règle tient, de la clé acceptée au compte inconnu jusqu'à
l'arrêt par `MaxAuthTries 3`.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | QEMU/KVM, machine `srv-ssh` (VM jetable, 2 Go de RAM, disque 20 Go) |
| Système | Debian GNU/Linux 13.2 « trixie », noyau 6.12.57+deb13-amd64 |
| SSH | OpenSSH **1:10.0p1-7+deb13u4** (`sshd` et `ssh`) |
| Journalisation | `rsyslog` **8.2504.0-1+deb13u2**, installé par [`scripts/01-preparer-serveur.sh`](scripts/01-preparer-serveur.sh) |
| Réseau | NAT QEMU `10.0.2.15/24`, passerelle d'administration `10.0.2.2`, accès par redirection `2222` |
| Comptes | `ops` (uid 1000, clé ED25519, mot de passe verrouillé `L`) ; `root` par clé depuis `10.0.2.2` uniquement |

## Architecture

![Architecture du serveur SSH](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg).

Le réglage tient en trois fichiers :

- [`configs/10-lab-ssh.conf`](configs/10-lab-ssh.conf) → `/etc/ssh/sshd_config.d/10-lab-ssh.conf` :
  `LogLevel VERBOSE`, `Banner /etc/issue.net`, `PasswordAuthentication no`,
  `KbdInteractiveAuthentication no`, `PermitEmptyPasswords no`,
  `PermitRootLogin no`, `AllowUsers ops root`, `MaxAuthTries 3`,
  `LoginGraceTime 20`, `MaxSessions 4`, `ClientAliveInterval 300`,
  `ClientAliveCountMax 2`, transferts X11/agent/TCP désactivés, `sftp`
  restreint à `internal-sftp`.
- [`configs/issue.net`](configs/issue.net) → `/etc/issue.net` : la bannière
  affichée avant toute authentification.
- [`configs/rsyslog-10-ssh.conf`](configs/rsyslog-10-ssh.conf) →
  `/etc/rsyslog.d/10-ssh.conf` : route les programmes `sshd`, `sshd-session` et
  `sshd-auth` vers `/var/log/ssh/sshd.log` (horodatage RFC 3339, `0640 root:adm`,
  puis `stop` pour ne pas dupliquer dans `syslog`).

Le fichier principal reçoit en fin de course un bloc `Match Address 10.0.2.2`
qui autorise root par clé depuis la seule passerelle d'administration. Depuis
`127.0.0.1`, root reste refusé même avec une clé présente dans
`/root/.ssh/authorized_keys`.

## Étapes clés

1. **État initial** ([`logs/01-installation.txt`](logs/01-installation.txt)) :
   OpenSSH déjà installé, `passwordauthentication yes`, `maxauthtries 6`,
   `permitrootlogin without-password`, `banner none`, `loglevel INFO`, aucun
   journal dédié, `rsyslog` absent ; installation de `rsyslog` et démarrage.
2. **Nom d'hôte** ([`scripts/01b-nom-hote.sh`](scripts/01b-nom-hote.sh)) : la VM
   installée par preseed s'appelait `debian` ; corrigée en `srv-ssh` dans
   `hostnamectl` et `/etc/hosts` ([`logs/01b-nom-hote.txt`](logs/01b-nom-hote.txt)).
3. **Configuration** ([`scripts/02-configurer-sshd.sh`](scripts/02-configurer-sshd.sh)) :
   déploiement des trois fichiers et du bloc `Match`, validation par `sshd -t`
   et `rsyslogd -N1`, redémarrage des services, puis lecture de `sshd -T` pour
   trois contextes (`ops` depuis `127.0.0.1`, `root` depuis `127.0.0.1`,
   `root` depuis `10.0.2.2`) — voir
   [`logs/02-configuration.txt`](logs/02-configuration.txt).
4. **Six tests de connexion réels** ([`scripts/03-tester-connexions.sh`](scripts/03-tester-connexions.sh),
   [`logs/03-tests-connexion.txt`](logs/03-tests-connexion.txt)) :

   | # | Scénario | Code | Résultat |
   |---|---|---|---|
   | 1 | `ops` avec clé autorisée | 0 | bannière affichée puis `id=ops uid=1000`, session `127.0.0.1 55362 127.0.0.1 22` |
   | 2 | `ops` avec clé non autorisée | 255 | bannière puis `Permission denied (publickey).` |
   | 3 | compte `inconnu` avec la clé de `ops` | 255 | `Permission denied (publickey).` |
   | 4 | `ops` en mot de passe (`PubkeyAuthentication=no`) | 255 | `Permission denied (publickey).`, aucune méthode mot de passe proposée |
   | 5 | `root` depuis `127.0.0.1` avec la clé présente dans `authorized_keys` | 255 | `Permission denied (publickey).` et `ROOT LOGIN REFUSED` dans le journal |
   | 6 | quatre mauvaises clés successives | 255 | `Received disconnect from 127.0.0.1 port 22:2: Too many authentication failures` |

5. **Journal détaillé** ([`scripts/04-extraire-journal.sh`](scripts/04-extraire-journal.sh),
   [`logs/04-logs-detailles.txt`](logs/04-logs-detailles.txt)) : 59 lignes,
   8 311 octets, SHA-256 `a965cb89…65d85a` ; l'extrait depuis le début des tests
   contient 48 lignes, avec empreinte de clé, fichier `authorized_keys:1`,
   `Invalid user inconnu`, `ROOT LOGIN REFUSED FROM 127.0.0.1`, `maximum
   authentication attempts exceeded` et `Accepted publickey for root from 10.0.2.2`.
6. **Persistance** ([`scripts/05-redemarrer.sh`](scripts/05-redemarrer.sh),
   [`scripts/06-persistance.sh`](scripts/06-persistance.sh),
   [`logs/06-persistance.txt`](logs/06-persistance.txt)) : après redémarrage à
   18:00:00, `ssh` et `rsyslog` `enabled/active`, `sshd -t` OK, les réglages
   sont toujours là, le journal a conservé ses lignes (189) et une nouvelle
   connexion `ops` par clé répond `code=0`.
7. **Nettoyage** ([`scripts/07-nettoyer-et-verifier.sh`](scripts/07-nettoyer-et-verifier.sh),
   [`logs/07-nettoyage.txt`](logs/07-nettoyage.txt)) : clé privée de test
   supprimée, 0 clé privée dans `/root/projet` et `/home/ops`, état final
   `enabled/active`, journal 212 lignes / 28 963 octets ; SHA-256 des fichiers
   déployés conservés.

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![installation](screenshots/01-installation-et-etat.png) | État après installation : OpenSSH `1:10.0p1-7+deb13u4`, `rsyslog` `8.2504.0-1+deb13u2` `enabled/active`, port 22 en écoute, réglages effectifs `maxauthtries 3`, `permitrootlogin no`, `banner /etc/issue.net`, `loglevel VERBOSE`, journal `/var/log/ssh/sshd.log` créé |
| ![configuration](screenshots/02-configuration-sshd.png) | Le drop-in et le bloc `Match Address 10.0.2.2` en place, `sshd -t` et `rsyslogd -N1` OK, et les contextes `sshd -T -C` : `permitrootlogin no` pour `ops` et `root` depuis `127.0.0.1`, `permitrootlogin without-password` pour `root` depuis `10.0.2.2` |
| ![bannière](screenshots/03-banniere-et-connexion.png) | La bannière `/etc/issue.net` et une connexion réelle `ops@127.0.0.1` par clé ED25519 : la bannière s'affiche avant la commande, puis `id=ops uid=1000`, `hote=srv-ssh`, `session=127.0.0.1 43944 127.0.0.1 22`, `code=0` ; clé publique `SHA256:zvfzkTNqW8Z9W4IDowFy29BiuNMeYa3hgWnmb89Zpio`, mot de passe `L` |
| ![journal](screenshots/04-logs-detailles.png) | Sept preuves extraites de `/var/log/ssh/sshd.log` : clé `ops` reconnue (`found at /home/ops/.ssh/authorized_keys:1`), `Invalid user inconnu`, `ROOT LOGIN REFUSED FROM 127.0.0.1`, clé refusée pour `ops`, `maximum authentication attempts exceeded` après 3 essais, `Accepted publickey for root from 10.0.2.2`, session PAM ouverte pour `ops` |
| ![refus](screenshots/05-refus-et-tentatives.png) | Le bilan des six tests : 1 seul code `0`, les cinq refus en `code=255` avec leur message exact ; les règles appliquées (`maxauthtries 3`, `permitrootlogin no`, `passwordauthentication no`, `allowusers ops`/`root`) et le `Match 10.0.2.2 : permitrootlogin without-password` |
| ![persistance](screenshots/06-persistance-et-nettoyage.png) | Après redémarrage et nettoyage : `demarrage 2027-01-01 18:00:00`, services `enabled/active`, `sshd -t : OK`, réglages persistants, bannière 397 octets / 5 lignes, journal 223 lignes / 30 445 octets, clé privée de test supprimée, 0 clé privée dans `/root/projet` |

Journaux et preuves :

- [`logs/01-installation.txt`](logs/01-installation.txt) — état initial, paquets,
  installation de `rsyslog`.
- [`logs/01b-nom-hote.txt`](logs/01b-nom-hote.txt) — correction du nom d'hôte.
- [`logs/02-configuration.txt`](logs/02-configuration.txt) — déploiement,
  validations, `sshd -T` et contextes `-C`.
- [`logs/03-tests-connexion.txt`](logs/03-tests-connexion.txt) — les six tests.
- [`logs/04-logs-detailles.txt`](logs/04-logs-detailles.txt) — extrait du journal
  depuis le début des tests et empreinte SHA-256.
- [`logs/preuve-journal-sshd.txt`](logs/preuve-journal-sshd.txt) — copie brute
  de `/var/log/ssh/sshd.log` après les tests (48 lignes).
- [`logs/05-redemarrage.txt`](logs/05-redemarrage.txt) — demande de redémarrage.
- [`logs/06-persistance.txt`](logs/06-persistance.txt) — contrôles après
  redémarrage et nouvelle connexion `ops`.
- [`logs/07-nettoyage.txt`](logs/07-nettoyage.txt) — nettoyage, état final et
  empreintes SHA-256 des fichiers déployés.

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| La VM s'appelait `debian`, le preseed demandait `srv-ssh` | Le preseed est lu après `netcfg` : la question du nom d'hôte est déjà répondue | [`scripts/01b-nom-hote.sh`](scripts/01b-nom-hote.sh) (`hostnamectl` + `/etc/hosts`) |
| `rsyslogd -N1` refusait la configuration : `syntax error on token 'startswith'` ligne 8 | Le filtre `if startswith($programname, "sshd")` n'est pas accepté par `rsyslog 8.2504.0` dans ce contexte | Filtre réécrit avec des tests d'égalité `if ($programname == 'sshd' or …)`, validé par `rsyslogd -N1 : OK` |
| Le premier journal dédié ne contenait que 2 lignes (`srclimit_penalise`) et aucun échec d'authentification | OpenSSH 10 éclate le service en trois programmes : `sshd` (écoute), `sshd-session` et `sshd-auth` ; filtrer `sshd` seul perd les lignes de session | Filtre étendu aux trois noms ; journal purgé puis tests relancés pour un extrait propre |
| Le bilan des tests était illisible : lignes coupées et `22tication failures` | Les messages de `ssh` contiennent un retour chariot (`\r`) qui réécrivait la ligne, et le format ne gardait que la fin | Bilan reformaté (`tr -d '\r'`, `fold -s -w 86`), captures refaites |
| La capture 05 montrait l'écran de l'étape 01 | La console virtuelle 4 était encore occupée par le processus `openvt` du premier affichage (`sleep 900`) : `openvt` refusait de réutiliser le VT | Capture refaite sur une console libre après redémarrage |
| Root devait rester joignable pour l'administration tout en étant refusé depuis le réseau local | `PermitRootLogin no` bloque tout root, y compris la session de gestion du lab | Bloc `Match Address 10.0.2.2` avec `PermitRootLogin prohibit-password` : root par clé uniquement depuis la passerelle, refusé depuis `127.0.0.1` (test 5) |

## Durée et publication

- Durée : environ 35 minutes, dont 22 minutes d'installation de la VM QEMU
  (téléchargement des paquets Debian) et les six tests rejoués après correction
  du filtre `rsyslog`.
- Post LinkedIn : à venir.
