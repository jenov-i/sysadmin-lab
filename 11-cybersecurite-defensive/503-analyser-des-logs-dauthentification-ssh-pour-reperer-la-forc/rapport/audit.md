# Rapport d'audit — analyse des logs SSH et détection de force brute

Projet `11-503` · `lab-linux-01` → `lab-linux-04` · 1er janvier 2027

## Fiche 1 — Contexte et cadre

L'objectif est de **détecter une attaque par force brute SSH à partir du
journal d'authentification réel** de la cible, de prouver la compromission
éventuelle et de vérifier une réponse concrète. Le livrable est un script
d'analyse (`scripts/03-analyser-authlog.sh`, wrapper Bash autour de Python 3)
et un rapport appuyé sur une exécution réelle : 90 tentatives SSH depuis
`lab-linux-01` vers `lab-linux-04`, dont 89 échecs et 1 succès sur un compte
de test `victime`.

Le cadre est un laboratoire local isolé : deux VM jetables du parc VMware
(`lab-linux-01` 192.168.99.11 et `lab-linux-04` 192.168.99.14, réseau NAT privé
`192.168.99.0/24`), aucune cible externe, aucune donnée réelle et aucun secret
publié. Le mot de passe de test est aléatoire (16 caractères) et n'apparaît ni
dans les journaux ni dans le dépôt ; il est effacé au nettoyage.

## Fiche 2 — Périmètre et cible

| Élément | Valeur |
|---|---|
| VM attaquante | `lab-linux-01`, 192.168.99.11, Ubuntu 22.04, OpenSSH `8.9p1 Ubuntu-3ubuntu0.18` |
| VM cible | `lab-linux-04`, 192.168.99.14, Ubuntu 22.04.5 LTS, noyau `5.15.0-203-generic` |
| Services cibles | `ssh` et `rsyslog` `active / enabled`, journal `/var/log/auth.log` (640 `syslog:adm`) |
| Configuration `sshd -T` avant scénario | `passwordauthentication yes`, `pubkeyauthentication yes`, `kbdinteractiveauthentication no`, `permitrootlogin without-password`, `maxauthtries 6`, `logingracetime 120`, `maxstartups 10:30:100` |
| Outils cible | `sshd`, `iptables`, `python3`, `sha256sum`, `bash` (pas d'`ausearch` installé) |
| Outils attaquant | `ssh` avec helper `SSH_ASKPASS` (`setsid -w`), dictionnaire de test copié dans `/tmp/liste-mots-de-passe-test.txt` |
| Instantané de référence | `base-propre-2026-11-15` (restauré en fin de projet) |

Le contrat d'accès par mot de passe est volontairement laissé actif pendant
la mesure : sans `PasswordAuthentication yes`, la rafale ne produirait aucun
échec `Failed password` dans `auth.log`. Le durcissement est proposé après
mesure dans `configs/sshd-durcissement-recommande.conf`.

## Fiche 3 — Préparation de la cible et journal de référence

Le script [`scripts/01-preparer-cible.sh`](../scripts/01-preparer-cible.sh)
([journal 01](../logs/01-preparation-cible.txt)) prépare la cible :

1. relève l'identité de la VM, l'état des services et la configuration
   `sshd -T` ;
2. sauvegarde le journal courant `/var/log/auth.log.avant-503`
   (22 418 octets, 222 lignes) puis remet `/var/log/auth.log` à zéro ;
3. redémarre `rsyslog` et pose un marqueur horodaté
   `MARQUEUR-DEBUT-503 2027-01-01T10:40:40+00:00` (journal attesté par
   `logger -p auth.info -t ssh-503`) ;
4. crée le compte de test `victime` (uid/gid 1001, shell `/bin/bash`) avec un
   mot de passe aléatoire de 16 caractères tiré par `openssl rand`, stocké dans
   `/root/.503-mot-de-passe` (mode 600, hors journal) ;
5. vérifie la disponibilité de `sshd`, `iptables`, `python3` et `sha256sum`.

Le journal de référence d'avant scénario est conservé par le script 06 sous
`/var/log/auth.log` restauré ; son analyse témoin est produite par le même
détecteur ([journal 05](../logs/05-controle-journal-temoin.txt)). Il contient
222 lignes, 3 échecs et 18 succès, dont deux échecs d'administration suivis
d'un succès : c'est le point de départ du faux positif étudié en fiche 9.

## Fiche 4 — Dictionnaire de test et stratégie de simulation

Le dictionnaire [`configs/liste-mots-de-passe-test.txt`](../configs/liste-mots-de-passe-test.txt)
contient 8 mots de passe faibles génériques (`123456`, `password`, `admin`,
`ubuntu`, `root`, `toor`, `letmein`, `Passw0rd!`), sans aucun secret réel. Le
script [`scripts/02-simuler-bruteforce.sh`](../scripts/02-simuler-bruteforce.sh)
lui ajoute, uniquement sur la VM attaquante, le mot de passe aléatoire de
`victime` (copié dans `/tmp/.503-pass`, mode 600, effacé en fin de script)
afin de démontrer qu'une détection de succès après échecs fonctionne.

Stratégie de la rafale :

- 10 comptes ciblés : `root`, `admin`, `oracle`, `postgres`, `ubuntu`, `test`,
  `support`, `stagiaire`, `victime`, `deploy` ;
- 9 candidats par compte (8 faibles + le secret de test) = **90 tentatives** ;
- 10 boucles `ssh` en parallèle, une par compte, avec
  `PreferredAuthentications=password`, `PubkeyAuthentication=no`,
  `KbdInteractiveAuthentication=no`, `NumberOfPasswordPrompts=1`,
  `ConnectTimeout=3` et `LogLevel=ERROR` ;
- mot de passe fourni par `SSH_ASKPASS` (`setsid -w`) pour rester non
  interactif ; aucun mot de passe n'est écrit dans le journal.

Le script a été corrigé en cours de route : le secret relu via SSH depuis
la cible contenait un saut de ligne final (17 octets au lieu de 16). Le
fichier est désormais normalisé avant copie et le script applique
`tr -d '\r\n'` puis recompte les entrées avec `grep -c .`.

## Fiche 5 — Détecteur `03-analyser-authlog.sh`

Le script [`scripts/03-analyser-authlog.sh`](../scripts/03-analyser-authlog.sh)
est un wrapper Bash qui exécute un programme Python embarqué. Il accepte un
journal (défaut `/var/log/auth.log`), `--seuil N` (défaut 10), `--fenetre S`
(défaut 60), `--top N`, `--json fichier` et `--resume` (sortie compacte pour
la console).

Traitement :

1. lecture binaire du journal et calcul du **SHA-256** (empreinte publiée) ;
2. expression régulière stricte des lignes syslog
   `Mois Jour HH:MM:SS hôte programme[pid]: message`, avec gestion d'année ;
3. reconnaissance de quatre motifs : `Failed password for invalid user …`,
   `Failed password for …`, `Invalid user …`, `Accepted <méthode> for …` ;
4. agrégation par IP source : nombre d'échecs, comptes distincts, comptes
   ciblés, nombre de succès, premier/dernier échec ;
5. calcul du **pic sur fenêtre glissante** (deux pointeurs sur les horodatages
   triés) : nombre maximal d'échecs dans `--fenetre` secondes ;
6. qualification :
   - `COMPROMISSION PROBABLE` si au moins un succès suit le premier échec de
     l'IP ;
   - `FORCE BRUTE` si le pic ≥ seuil ;
   - `ACTIVITE NORMALE` si succès sans échec ; `A SURVEILLER` si échecs sous le
     seuil ; `NORMAL` sinon ;
7. alertes textuelles par IP et verdict global, sortie JSON structurée.

Le journal 04 ([texte](../logs/04-analyse-authlog.txt),
[JSON](../logs/04-analyse-authlog.json)) est la première analyse en direct à
10:41:45 UTC (445 lignes) ; le journal 11
([texte](../logs/11-analyse-journal-fige.txt),
[JSON](../logs/11-analyse-journal-fige.json)) est l'analyse du journal figé
après nettoyage (1 210 lignes). Les deux donnent le même verdict et le même
volume d'échecs.

## Fiche 6 — Simulation réelle de force brute

Le journal [`logs/02-simulation-bruteforce.txt`](../logs/02-simulation-bruteforce.txt)
est la sortie réelle de `02-simuler-bruteforce.sh` exécuté sur
`lab-linux-01` le 1er janvier 2027 à 11:41:06 WAT (10:41:06 UTC) :

- attaquant `lab-linux-01` (192.168.99.11) → cible `192.168.99.14:22` ;
- dictionnaire : 8 mots de passe faibles + 1 secret aléatoire de test ;
- 10 comptes ciblés, 90 tentatives prévues ;
- phase 1 : **90 tentatives en 30 s**, **89 échecs et 1 succès** ;
- succès : compte `victime` authentifié par mot de passe depuis
  `192.168.99.11` à `2027-01-01T10:41:29Z` ;
- commande post-exploitation exécutée dans la session obtenue :
  `uid=1001(victime) gid=1001(victime) groups=1001(victime)`,
  `lab-linux-04`, `session ouverte par authentification par mot de passe`.

Le compte `victime` a donc réellement été compromis par la rafale, ce qui
justifie le verdict `COMPROMISSION PROBABLE` du détecteur. Aucun autre compte
n'a été authentifié : les 8 mots de passe faibles n'ont donné aucun succès.

## Fiche 7 — Blocage `iptables` et vérification de l'effet

La réponse est appliquée par
[`scripts/04-bloquer-attaquant.sh`](../scripts/04-bloquer-attaquant.sh)
([journal 06](../logs/06-blocage-iptables.txt)) : ajout en tête de `INPUT` de
la règle `-A INPUT -s 192.168.99.11/32 -j DROP`.

Vérifications réelles :

- **sonde active** : depuis `lab-linux-01`, trois tentatives de connexion TCP
  vers `192.168.99.14:22` expirent en timeout (code 124, durée 4–5 s),
  [journal 07](../logs/07-sonde-pendant-blocage.txt) ;
- **journal** : dans la fenêtre de blocage `10:42:09 → 10:42:26 UTC`,
  le journal contient 31 lignes (dont 15 `sshd`/session, 10 `sudo` et
  9 `systemd-logind`) mais **0 ligne provenant de `192.168.99.11`**
  ([journal 09](../logs/09-controle-source-pendant-blocage.txt)) ;
- **levée** : `iptables -D INPUT -s 192.168.99.11 -j DROP` retire la règle,
  `-P INPUT ACCEPT` est de retour et la ligne de contrôle `DROP` est absente
  ([journal 08](../logs/08-verification-levement.txt)).

Le journal 08 signale 20 nouvelles lignes `auth.log` pendant la fenêtre : ce
sont les sessions d'administration `test` (192.168.99.1) qui exécutent les
scripts, pas l'attaquant. Ce point est documenté comme problème rencontré
(fiche 9).

## Fiche 8 — Résultats de détection et analyse du journal figé

Après le scénario et les opérations d'administration, le journal est copié en
`/var/log/auth.log.scenario-503` puis récupéré dans
[`logs/auth.log.scenario-503.txt`](../logs/auth.log.scenario-503.txt) :
**1 210 lignes, 135 918 octets, SHA-256
`35c23368784b5c4b823bcee7eb7069d85ac514aec81d4959a1eadb24068ad029`**.

Compteurs exacts (lignes `sshd` uniquement,
[journal 03](../logs/03-extrait-authlog.txt)) :

| Événement `sshd` | Nombre | Détail |
|---|---:|---|
| `Failed password for invalid user` | 63 | 7 comptes inexistants × 9 (postgres, ubuntu, admin, stagiaire, oracle, deploy, support) |
| `Failed password for` (compte existant) | 26 | root, test, victime (9+9+8) |
| **Total échecs** | **89** | du 10:41:08 au 10:41:34 UTC, tous depuis 192.168.99.11 |
| `Accepted password` | 2 | `victime` à 10:41:28 et 10:41:36 UTC |
| `Accepted publickey` | 77 | sessions d'administration `test` depuis 192.168.99.1 |
| Marqueur `MARQUEUR-DEBUT-503` | 1 | 10:40:40 UTC |

Analyse du détecteur sur le journal figé
([journal 11](../logs/11-analyse-journal-fige.txt)) :

| IP source | Échecs | Comptes | Pic 60 s | Succès | Verdict |
|---|---:|---:|---:|---:|---|
| `192.168.99.11` | 89 | 10 | 89 (10:41:08→10:41:34) | 2 (`victime`, password) | **COMPROMISSION PROBABLE** |
| `192.168.99.1` | 0 | 0 | 0 | 77 (admin, publickey) | ACTIVITE NORMALE |

Le verdict global est `COMPROMISSION PROBABLE`, avec deux alertes :
`force brute — 89 échec(s), pic de 89 en 60 s (seuil 10)` et
`compromission probable — succès 'victime' (password) après 89 échec(s)`.

Première analyse en direct (journal 04, 445 lignes à 10:41:45 UTC) : mêmes
89 échecs et même pic de 89 en 60 s sur `192.168.99.11`, 2 succès `victime`,
3 succès d'administration sur `192.168.99.1` ; verdict identique.

## Fiche 9 — Problèmes rencontrés, limites et faux positif témoin

| Problème | Cause | Correctif / traitement |
|---|---|---|
| Secret de test relu avec un saut de ligne (17 octets au lieu de 16) | `cat` via SSH ajoute un `\n` final | Normalisation `rstrip` côté hôte, `tr -d '\r\n'` et `grep -c .` dans le script 02 ; relance validée sur 90 tentatives |
| `ligne de contrôle : ABSENTE` au premier blocage malgré la règle active | `iptables -S` imprime `-s 192.168.99.11/32`, le motif cherchait sans `/32` | Motif corrigé en `-s ${IP}(/32)? -j DROP` dans les scripts 04 et 05 ; règle retirée, blocage rejoué, journal 06 cohérent |
| 20 nouvelles lignes `auth.log` comptées pendant le blocage | Sessions `test` d'administration (192.168.99.1) : `sudo` et `systemd-logind` | Analyse par source et fenêtre horaire (journal 09) : 0 ligne de `192.168.99.11` ; les lignes admin sont nommées et expliquées |
| Premiers compteurs d'extrait faux (`64`/`27` échecs, `3` succès mot de passe) | `grep 'Accepted password'` comptait aussi les lignes `sudo: COMMAND=…` contenant le motif, inscrites dans `auth.log` par les commandes d'administration | Compteurs ancrés sur `sshd\[[0-9]+\]: …` ; journal 03 et capture 03 refaits sur le journal figé : 63+26, 2, 77 |
| Le journal témoin est classé `COMPROMISSION PROBABLE` | Le seuil « au moins un succès après le premier échec » sans nombre minimal d'échecs ni fenêtre qualifie 2 erreurs d'administration suivies d'un succès légitime (192.168.99.1) | Faux positif documenté ; limite connue du détecteur. Recommandations : liste blanche d'IP d'administration, corrélation avec le volume d'échecs/la fenêtre, ou `fail2ban` avec `ignoreip` |
| Le volume de `Accepted publickey` croît entre deux exécutions | Chaque commande d'administration via SSH crée une session `test` par clé | Analyse figée sur une copie horodatée (SHA-256), succès admin isolés sur `192.168.99.1` et distingués des succès `password` de l'attaquant |
| Sorties console tronquées à 98 colonnes | Console 800×600 | Scripts `afficher-01` à `afficher-06` : raccourcissement des lignes `sshd`, repli `fold -s -w 88` pour les alertes ; captures relues avant publication |
| `bin/vmexec.py` ne préfixe `sudo` qu'à la première commande | Le préfixe porte sur le script, pas sur les commandes d'un heredoc | Scripts `.sh` autonomes ; contrôles ponctuels par `sudo bash /tmp/script.sh` copié sur la VM |
| `userdel: victime mail spool (/var/mail/victime) not found` | Aucune boîte mail créée pour le compte de test | Message bénin conservé dans le journal 10 ; `id victime` retourne `no such user` |

Autres limites du détecteur :

- il suppose un journal au format syslog classique (`/var/log/auth.log`),
  pas encore `journald` binaire ni syslog centralisé ;
- il ne regroupe pas les IP par sous-réseau et ne gère pas IPv6 (motif
  `\S+` pour l'IP, donc compatible IPv6 en l'état mais non testé) ;
- il ne fait pas de réputation d'IP ni de corrélation avec les succès
  `publickey` ; le seuil est volontairement simple et paramétrable
  (`--seuil`, `--fenetre`).

## Fiche 10 — Nettoyage, contre-vérification et conclusion

Le script [`scripts/06-nettoyer-et-verifier.sh`](../scripts/06-nettoyer-et-verifier.sh)
([journal 10](../logs/10-nettoyage-et-contre-verification.txt)) rétablit
l'état propre :

- `victime` supprimé (`id: ‘victime’: no such user`) ;
- `/root/.503-mot-de-passe` effacé (`No such file or directory`) ;
- aucune règle `iptables -j DROP` résiduelle (`-P INPUT ACCEPT`) ;
- `/var/log/auth.log` d'origine restauré (222 lignes, 22 418 octets) ;
- journal scénario conservé sous `/var/log/auth.log.scenario-503` (1 210
  lignes, 135 918 octets, SHA-256 `35c23368…`) ;
- `ssh` et `rsyslog` toujours `active / enabled`, `sshd -t` OK ;
- le détecteur relancé sur le journal figé retrouve 89 échecs, 2 IP et le
  verdict `COMPROMISSION PROBABLE`.

Conclusion : la chaîne **préparation → simulation de force brute → analyse
de `auth.log` → blocage `iptables` vérifié → journal figé → nettoyage** est
reproductible sur deux VM Ubuntu 22.04. Le détecteur transforme un journal
d'authentification réel en verdict horodaté (89 échecs en 26 s, pic 89 en
60 s, 2 succès `victime` après échecs) et sait distinguer l'attaquant de
l'activité d'administration. Le scénario a aussi mis en évidence une limite
concrète : un seuil trop naïf produit un faux positif sur le journal témoin,
ce qui plaide pour une liste blanche d'administration et une corrélation
volume/fenêtre avant mise en production.

Suite possible : brancher le détecteur sur un syslog centralisé ou un SIEM
(Wazuh, projet 11-538), générer automatiquement une règle `fail2ban` depuis
l'IP détectée, tester le durcissement `PasswordAuthentication no` en
relançant la même rafale pour vérifier qu'elle échoue entièrement, et ajouter
des tests unitaires sur des journaux synthétiques pour couvrir les faux
positifs.
