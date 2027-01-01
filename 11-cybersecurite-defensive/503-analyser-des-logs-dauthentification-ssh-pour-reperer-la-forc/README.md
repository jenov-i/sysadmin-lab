# Analyser des logs d’authentification SSH pour repérer la force brute

## Objectif

Produire un scénario réel de **force brute SSH** entre deux VM du laboratoire
(`lab-linux-01` attaquant → `lab-linux-04` cible), puis **détecter
automatiquement l'attaque à partir de `/var/log/auth.log`** avec un script
d'analyse reproductible qui compte les échecs par IP et par compte, mesure le
pic sur une fenêtre glissante, repère un succès survenu après les échecs et
rend un verdict argumenté. Le projet prouve aussi la réponse : blocage
`iptables` de l'attaquant vérifié par sonde, configuration `sshd` durcie
proposée, journal figé par empreinte SHA-256 et nettoyage complet de la cible.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | VMware Workstation 17, réseau NAT `vmnet8` 192.168.99.0/24, instantané de référence `base-propre-2026-11-15` |
| VM attaquante | `lab-linux-01` (192.168.99.11), Ubuntu 22.04, OpenSSH `8.9p1 Ubuntu-3ubuntu0.18` |
| VM cible | `lab-linux-04` (192.168.99.14), Ubuntu 22.04.5 LTS, noyau `5.15.0-203-generic`, `sshd` et `rsyslog` actifs |
| Point de départ `sshd` | `PasswordAuthentication yes`, `MaxAuthTries 6`, `PermitRootLogin without-password`, `LoginGraceTime 120`, `KbdInteractiveAuthentication no` |
| Journal | `/var/log/auth.log` remis à zéro avec marqueur `MARQUEUR-DEBUT-503` puis copié en journal figé |
| Journal figé | [`logs/auth.log.scenario-503.txt`](logs/auth.log.scenario-503.txt) : 1 210 lignes, 135 918 octets, SHA-256 `35c23368784b5c4b823bcee7eb7069d85ac514aec81d4959a1eadb24068ad029` |
| Horodatage | VM en UTC ; hôte en WAT (UTC+1) : les journaux affichent 10:40–10:46 UTC pour 11:40–11:46 WAT |
| Cadre | laboratoire local isolé, seules les deux VM du parc sont sollicitées, aucun secret publié |

## Architecture

![Schéma : attaquant lab-linux-01 → sshd lab-linux-04 → auth.log → détecteur → verdict → blocage iptables](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg).

Le scénario se déroule en trois temps :

1. **Préparer et simuler** : remise à zéro du journal et création d'un compte
   de test `victime` avec un mot de passe aléatoire conservé hors journal
   ([`scripts/01-preparer-cible.sh`](scripts/01-preparer-cible.sh)), puis
   boucle SSH de force brute depuis `lab-linux-01` avec un dictionnaire de 8
   mots de passe faibles et le secret de test
   ([`scripts/02-simuler-bruteforce.sh`](scripts/02-simuler-bruteforce.sh),
   dictionnaire [`configs/liste-mots-de-passe-test.txt`](configs/liste-mots-de-passe-test.txt)).
2. **Figer, analyser, bloquer** : le journal réel est analysé par le détecteur
   ([`scripts/03-analyser-authlog.sh`](scripts/03-analyser-authlog.sh)), puis
   l'IP attaquante est bloquée par `iptables`
   ([`scripts/04-bloquer-attaquant.sh`](scripts/04-bloquer-attaquant.sh)),
   une sonde TCP est envoyée depuis l'attaquant, et le blocage est vérifié
   avant retrait de la règle
   ([`scripts/05-debloquer-et-verifier.sh`](scripts/05-debloquer-et-verifier.sh)).
3. **Nettoyer et contre-vérifier** : suppression du compte et du secret de
   test, restauration du journal d'origine, conservation du journal scénario et
   nouveau passage du détecteur sur la copie figée
   ([`scripts/06-nettoyer-et-verifier.sh`](scripts/06-nettoyer-et-verifier.sh)).
   Le durcissement recommandé est fourni dans
   [`configs/sshd-durcissement-recommande.conf`](configs/sshd-durcissement-recommande.conf).

## Étapes clés

1. **Préparer la cible** ([`scripts/01-preparer-cible.sh`](scripts/01-preparer-cible.sh),
   [journal 01](logs/01-preparation-cible.txt)) : sauvegarde de
   `/var/log/auth.log` (222 lignes, 22 418 octets), remise à zéro, marqueur
   `MARQUEUR-DEBUT-503 2027-01-01T10:40:40+00:00`, création de `victime`
   (uid/gid 1001) avec mot de passe aléatoire de 16 caractères stocké dans
   `/root/.503-mot-de-passe` (mode 600). Configuration `sshd -T` relevée avant
   toute modification : `passwordauthentication yes`, `maxauthtries 6`.
2. **Simuler la force brute** ([`scripts/02-simuler-bruteforce.sh`](scripts/02-simuler-bruteforce.sh),
   [journal 02](logs/02-simulation-bruteforce.txt)) : 10 comptes ciblés
   (`root`, `admin`, `oracle`, `postgres`, `ubuntu`, `test`, `support`,
   `stagiaire`, `victime`, `deploy`) × 9 mots de passe = **90 tentatives en
   30 s**, via `ssh` et un helper `SSH_ASKPASS` (10 boucles en parallèle).
   Résultat réel : **89 échecs, 1 succès** — `victime` authentifié par mot de
   passe depuis `192.168.99.11`, puis commande post-exploitation exécutée
   dans cette session (`uid=1001(victime)`, `hostname` → `lab-linux-04`).
3. **Analyser le journal en direct** ([`scripts/03-analyser-authlog.sh`](scripts/03-analyser-authlog.sh),
   [journal 04](logs/04-analyse-authlog.txt) et [JSON 04](logs/04-analyse-authlog.json)) :
   parse de `/var/log/auth.log` (445 lignes à 10:41:45 UTC), 89 échecs de mot
   de passe, 10 comptes ciblés, 1 IP attaquante détectée avec un pic de
   **89 échecs en 60 s** (seuil 10) et **2 succès `victime` après échecs**
   → alertes `FORCE BRUTE` et `COMPROMISSION PROBABLE`, verdict global
   **COMPROMISSION PROBABLE**.
4. **Contrôle témoin sur le journal d'origine** ([journal 05](logs/05-controle-journal-temoin.txt)) :
   le journal d'avant scénario (222 lignes) contient 3 échecs et 18 succès ;
   le même seuil signale `192.168.99.1` en `COMPROMISSION PROBABLE` car deux
   échecs d'administration précèdent un succès par mot de passe. C'est un
   **faux positif réel** du seuil, documenté comme limite (fiche 9 du rapport).
5. **Figer le journal et vérifier les compteurs** ([journal 03](logs/03-extrait-authlog.txt),
   [journal 11](logs/11-analyse-journal-fige.txt) et [JSON 11](logs/11-analyse-journal-fige.json)) :
   après le scénario et l'activité d'administration, la copie
   `/var/log/auth.log.scenario-503` compte 1 210 lignes / 135 918 octets
   (SHA-256 `35c23368…`) ; compteurs `sshd` réels : **63 échecs sur comptes
   inexistants + 26 échecs sur comptes existants = 89**, **2 `Accepted
   password`** (`victime` à 10:41:28 et 10:41:36) et 77 `Accepted publickey`
   d'administration. L'analyse du journal figé redonne exactement 89 échecs,
   pic 89 en 60 s, verdict `COMPROMISSION PROBABLE`.
6. **Bloquer l'attaquant** ([`scripts/04-bloquer-attaquant.sh`](scripts/04-bloquer-attaquant.sh),
   [journal 06](logs/06-blocage-iptables.txt)) : règle
   `-A INPUT -s 192.168.99.11/32 -j DROP` posée en tête de `INPUT`. Depuis
   `lab-linux-01`, trois sondes TCP vers `192.168.99.14:22` expirent en
   timeout (code 124, [journal 07](logs/07-sonde-pendant-blocage.txt)) ; dans
   la fenêtre de blocage 10:42:09 → 10:42:26 UTC, **0 ligne `auth.log` ne
   provient de `192.168.99.11`** ([journal 09](logs/09-controle-source-pendant-blocage.txt)).
7. **Retirer la règle** ([`scripts/05-debloquer-et-verifier.sh`](scripts/05-debloquer-et-verifier.sh),
   [journal 08](logs/08-verification-levement.txt)) : la règle est supprimée,
   `INPUT` revient à `-P INPUT ACCEPT`. Les 20 lignes `auth.log` apparues
   pendant la fenêtre sont celles des sessions d'administration
   (`sudo`, `systemd-logind` depuis `192.168.99.1`), pas de l'attaquant.
8. **Nettoyer et contre-vérifier** ([`scripts/06-nettoyer-et-verifier.sh`](scripts/06-nettoyer-et-verifier.sh),
   [journal 10](logs/10-nettoyage-et-contre-verification.txt)) : compte
   `victime` supprimé (`no such user`), `/root/.503-mot-de-passe` effacé,
   aucune règle `DROP` résiduelle, `/var/log/auth.log` d'origine restauré
   (222 lignes), journal scénario conservé en `auth.log.scenario-503`,
   `ssh` et `rsyslog` `active/enabled`, `sshd -t` OK, détecteur toujours
   exploitable sur la copie figée.
9. **Captures de console** : six captures 800×600 prises sur les consoles des
   VM via `bin/vmshot.py` et les scripts `afficher-01` à `afficher-06`. La
   capture 02 lit le journal de simulation de `lab-linux-01` ; les captures
   03 et 04 relisent le journal figé après nettoyage ; la capture 05 relit
   les journaux horodatés du blocage ; les captures 01 et 06 montrent l'état
   réel de la cible.

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![Cible préparée](screenshots/01-preparation-cible.png) | `hostname`/noyau/OS de `lab-linux-04`, `sshd -T` avant durcissement (`passwordauthentication yes`, `maxauthtries 6`), marqueur `MARQUEUR-DEBUT-503` et début de rafale `Failed password` depuis `192.168.99.11` |
| ![Simulation force brute](screenshots/02-simulation-bruteforce.png) | Journal réel de `lab-linux-01` : 8 mots de passe faibles + 1 secret de test, 10 comptes, 90 tentatives en 30 s, **89 échecs / 1 succès**, `victime` authentifié, commande post-exploitation `uid=1001(victime)` sur `lab-linux-04` |
| ![Extrait journal figé](screenshots/03-extrait-authlog.png) | Journal figé 1 210 lignes / 135 918 octets / SHA-256 `35c23368…` : compteurs `sshd` exacts (63 + 26 échecs, 2 `Accepted password`, 77 `Accepted publickey`, 1 marqueur) et lignes réelles de la rafale puis des deux succès `victime` |
| ![Détection force brute](screenshots/04-analyse-detection.png) | Sortie `--resume` du détecteur sur le journal figé : `192.168.99.11` → 89 échecs, 10 comptes, pic 89 en 60 s, 2 succès, verdict `COMPROMISSION PROBABLE` ; `192.168.99.1` → 0 échec, activité normale ; alertes `force brute` et `compromission probable` |
| ![Blocage iptables](screenshots/05-blocage-iptables.png) | Relecture des journaux 06 à 09 : règle `-A INPUT -s 192.168.99.11/32 -j DROP`, 3 sondes TCP en timeout depuis l'attaquant, **0 ligne `auth.log` venant de `192.168.99.11`** pendant la fenêtre, règle retirée et `INPUT` revenu à `ACCEPT` |
| ![Nettoyage et preuve](screenshots/06-nettoyage-preuve.png) | Après nettoyage : `victime` inconnu, `/root/.503-mot-de-passe` absent, aucune règle `DROP`, `auth.log` d'origine restauré, journal scénario conservé (1 210 lignes, même SHA-256), `ssh`/`rsyslog` actifs, `sshd -t` OK, détecteur toujours fonctionnel |

**Synthèse mesurée de la détection** (journal figé) :

| Indicateur | Valeur observée |
|---|---|
| IP attaquante | `192.168.99.11` (`lab-linux-01`) |
| Échecs de mot de passe | **89** (63 comptes inexistants + 26 comptes existants) |
| Comptes ciblés | **10** (8 frappes de 8 ou 9 échecs, `victime` comprise) |
| Fenêtre de la rafale | `10:41:08 → 10:41:34` UTC (26 s) |
| Pic fenêtre glissante 60 s | **89 échecs** (seuil configuré : 10) |
| Succès après échecs | **2** : `victime` par mot de passe à `10:41:28` et `10:41:36` |
| Verdict | **COMPROMISSION PROBABLE** |
| Blocage | sonde TCP timeout ×3, 0 nouvelle ligne `auth.log` de `.11` |
| Contrôle témoin | 222 lignes, 3 échecs / 18 succès → 1 faux positif admin (`192.168.99.1`) |

**Chronologie mesurée** (horodatages internes aux VM, UTC ; ajouter 1 h pour
l'hôte en WAT) :

| Étape | Heure UTC | Résultat observé | Preuve |
|---|---|---|---|
| Préparation | 10:40:38 → 10:40:40 | Journal remis à zéro, marqueur posé, `victime` créé (uid 1001) | [journal 01](logs/01-preparation-cible.txt) |
| Simulation | 10:41:06 → 10:41:36 | 90 tentatives en 30 s, 89 échecs, succès `victime` à 10:41:28/10:41:36 | [journal 02](logs/02-simulation-bruteforce.txt) |
| Analyse en direct | 10:41:45 | 445 lignes, 89 échecs, pic 89/60 s, `COMPROMISSION PROBABLE` | [journal 04](logs/04-analyse-authlog.txt) |
| Contrôle témoin | 10:41:55 | 222 lignes, 3 échecs, 18 succès, 1 faux positif admin | [journal 05](logs/05-controle-journal-temoin.txt) |
| Blocage | 10:42:09 | Règle `DROP` posée, 3 sondes en timeout, 0 ligne de `.11` | [journaux 06–09](logs/06-blocage-iptables.txt) |
| Levée | 10:42:26 | Règle retirée, `INPUT` à `ACCEPT` | [journal 08](logs/08-verification-levement.txt) |
| Nettoyage | 10:46:24 | Compte et secret supprimés, `auth.log` restauré, journal scénario conservé | [journal 10](logs/10-nettoyage-et-contre-verification.txt) |
| Analyse du journal figé | 10:49:09 | 1 210 lignes, 89 échecs, 79 succès (dont 77 clés admin), même verdict | [journal 11](logs/11-analyse-journal-fige.txt) |

Le détail en 10 fiches (contexte, périmètre, préparation, dictionnaire,
détecteur, simulation, blocage, résultats, problèmes, conclusion) est dans
[`rapport/audit.md`](rapport/audit.md). Les scripts sont dans
[`scripts/`](scripts/) et les configurations dans
[`configs/`](configs/).

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| Le secret `victime` faisait 17 octets au lieu de 16 et pouvait contenir un saut de ligne | `ssh`/`sudo cat` ajoute un `\n` final au fichier relu | Le secret est normalisé (`rstrip`) avant copie, et `02-simuler-bruteforce.sh` applique `tr -d '\r\n'` puis recompte les entrées avec `grep -c .` ; relance validée avec un secret de 16 octets |
| `iptables -S` affichait `-s 192.168.99.11/32` alors que le script cherchait `-s 192.168.99.11 -j DROP` | L'option `-S` normalise les hôtes seuls en `/32` | Motif corrigé en `-s ${IP}(/32)? -j DROP` dans les scripts 04 et 05 ; règle retirée puis scénario de blocage rejoué, journal 06 cohérent |
| `05-debloquer-et-verifier.sh` a compté 20 nouvelles lignes `auth.log` pendant le blocage | Ces lignes viennent des sessions d'administration de `test` (`sudo`, `systemd-logind` depuis `192.168.99.1`) qui pilotent les scripts | Contrôle complémentaire par fenêtre horaire (journal 09) : **0 ligne** provenant de `192.168.99.11`, les 31 lignes de la fenêtre étant `sudo`/`logind` ; distinction documentée |
| Premiers compteurs d'extrait faux (`64` / `27` / `3` échecs ou succès) | Le motif `grep 'Accepted password'` comptait aussi la ligne `sudo: COMMAND=/usr/bin/bash -c 'echo Accepted password : $(grep -c ...)'` inscrite dans `auth.log` par l'administration | Les compteurs sont désormais ancrés sur `sshd\[[0-9]+\]: …` ; chiffres exacts : 63 + 26 échecs, 2 succès mot de passe, 77 clés publiques (journal 03 et capture 03 refaits sur le journal figé) |
| Le détecteur signale le journal témoin en `COMPROMISSION PROBABLE` | Le seuil `succès après ≥1 échec` sans fenêtre ni liste blanche qualifie deux erreurs de mot de passe d'administration suivies d'un succès légitime | Faux positif documenté comme limite (fiche 9) ; recommandation : corréler avec la source d'administration, pondérer par le nombre d'échecs et la fenêtre, ou utiliser `fail2ban` avec liste blanche |
| Le nombre de succès `Accepted publickey` augmente entre deux captures | Chaque commande d'administration SSH (dont `bin/vmexec.py`) crée une session `test` par clé et s'inscrit dans `auth.log` | Analyse du journal figé à un instant fixe, empreinte SHA-256 publiée ; les succès d'administration sont comptés séparément (77 clés sur `192.168.99.1`) des 2 succès mot de passe de l'attaquant |
| Sorties console tronquées à 98 colonnes | Console 800×600 de `vmshot.py` | Scripts d'affichage `afficher-01..06` : lignes `sshd` raccourcies (préfixe retiré, `from` → `@`), sortie du détecteur repliée avec `fold -s -w 88` |
| `bin/vmexec.py` ne préfixe `sudo` qu'à la première commande | Le préfixe s'applique au script, pas aux commandes d'un heredoc | Scripts autonomes en `.sh`, vérifications ponctuelles par SSH avec `sudo bash` sur un script copié dans `/tmp` |
| `userdel: victime mail spool (/var/mail/victime) not found` | Aucune boîte mail n'a été créée pour le compte de test | Message bénin conservé tel quel dans le journal 10 ; `id victime` confirme la suppression |

## Durée et publication

- Durée : environ 40 minutes de travail effectif le 1er janvier 2027
  (11:30–11:50 WAT environ) : démarrage des VM, préparation, simulation
  (30 s de rafale réelle), analyse, blocage/levée, captures, nettoyage et
  rédaction.
- La VM `lab-linux-04` est remise sur l'instantané `base-propre-2026-11-15`
  puis arrêtée, ainsi que `lab-linux-01` ; aucune VM laissée allumée.
- Publication : 1er janvier 2027 sur `main` du dépôt privé `sysadmin-lab`
  (branche dédiée, PR et CI verte).
- Auteur : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- Suite possible : brancher le détecteur sur `journald`/rsyslog centralisé,
  ajouter une liste blanche d'administration et une fenêtre de corrélation,
  générer automatiquement une règle `fail2ban` à partir de l'IP détectée, et
  tester le durcissement `PasswordAuthentication no` avec une nouvelle
  tentative de force brute pour vérifier qu'elle échoue intégralement.
