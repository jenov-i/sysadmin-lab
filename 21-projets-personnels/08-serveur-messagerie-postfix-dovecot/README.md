# Serveur de messagerie Postfix + Dovecot avec anti-spam et antivirus

## Objectif

Déployer pas à pas un **serveur de messagerie complet** sur Ubuntu Server 22.04 LTS
dans un laboratoire virtuel de trois machines : Postfix comme MTA (SMTP 25 et
submission 587), Dovecot comme MDA (IMAP/IMAPS, POP3/POP3S et remise LMTP), un
filtrage anti-spam **SpamAssassin** avec `spamass-milter`, un antivirus **ClamAV**
avec `freshclam`, un chiffrement **TLS** par certificat auto-signé OpenSSL et un
serveur **Bind9** pour le domaine `lab.local` (zones directe et inverse, MX, SPF,
PTR). Les deux postes clients (Ubuntu Desktop 22.04 et Windows 10) utilisent
Thunderbird. Ce dossier publie les extraits de configuration, des scripts de
contrôle, des journaux de synthèse et des rendus fidèles de 14 pages du rapport
de 30 pages ; aucun mot de passe ni clé privée n’est reproduit dans les fichiers
texte, et le PDF source est joint dans [`document/`](document/).

## Environnement

| Élément | Détail |
|---|---|
| Cadre | Rapport de TP Master 1 — Sciences et Technologies du Numérique, UE « Administration Système & Réseau sous Linux », année universitaire 2024–2025 (30 pages) |
| Équipe du TP | DANDOU Jenovi, GOMA BIYOT Glade, MAMPOUYA Joslin |
| Réseau | Réseau interne dédié `192.168.20.0/24` |
| VM1 — `mail` | Ubuntu Server 22.04 LTS, `192.168.20.10`, FQDN annoncé `mail-srv.lab.local` (`myhostname = mail.lab.local`), héberge Postfix, Dovecot, SpamAssassin, ClamAV et Bind9 |
| VM2 — `client-ubuntu` | Ubuntu Desktop 22.04, `192.168.20.20`, Thunderbird, DNS `192.168.20.10`, suffixe `lab.local` |
| VM3 — `client-windows` | Windows 10, `192.168.20.30`, Thunderbird, DNS préféré `192.168.20.10` |
| Domaine | `lab.local` — zone directe `db.lab.local`, zone inverse `20.168.192.in-addr.arpa` |
| Ports serveur | 25/TCP SMTP · 587/TCP Submission STARTTLS · 143/TCP IMAP · 993/TCP IMAPS · 995/TCP POP3S · 53/UDP+TCP DNS |
| Logiciels | Postfix, Dovecot (`core`, `imapd`, `pop3d`, `lmtpd`), `spamassassin`, `spamc`, `spamass-milter`, `clamav`, `clamav-daemon`, `bind9`, `bind9utils`, OpenSSL, Thunderbird |
| DNS | A `mail-srv → 192.168.20.10`, MX 10, TXT SPF `v=spf1 ip4:192.168.20.10 mx -all`, PTR `.10/.20/.30` |
| Secrets | Le PDF source (pages 29–30) et les captures 13–14 contiennent des identifiants de test du laboratoire (environnement de test, dépôt privé) ; aucun n’est recopié dans les fichiers texte, configs, scripts ou journaux |

## Architecture

![Architecture de la messagerie Postfix + Dovecot : réseau, chaîne de traitement, DNS et TLS](schemas/architecture.png)

Source vectorielle : [`schemas/architecture.svg`](schemas/architecture.svg).
Extraits de configuration publiés dans [`configs/`](configs/) et scripts de
reprise dans [`scripts/`](scripts/).

```
   VM2 client-ubuntu                        VM3 client-windows
   192.168.20.20 · Thunderbird              192.168.20.30 · Thunderbird
   IMAP 993 / SMTP 587                      IMAP 993 / SMTP 587
              \                                    /
               ▼                                  ▼
   VM1 mail — 192.168.20.10 · Ubuntu Server 22.04 LTS · lab.local
   ┌──────────────────────────────────────────────────────────────┐
   │ Postfix — MTA                                                │
   │   25/TCP SMTP · 587/TCP submission (STARTTLS obligatoire)    │
   │   SASL Dovecot (private/auth) · anti-relay                   │
   │   non_smtpd_milters / smtpd_milters → spamass-milter.sock    │
   └───────────────┬───────────────────────────┬──────────────────┘
                   ▼                           ▼
        SpamAssassin (required_score 5.0)   ClamAV (EICAR)
        sujet [SPAM] · Bayes
                   └───────────────┬───────────┘
                                   ▼
   Dovecot — MDA / IMAP / POP3 / LMTP (PAM Linux, Maildir ~/Maildir)
        sockets private/auth et private/dovecot-lmtp
   Bind9 — lab.local : A, MX 10, SPF, PTR · certificat TLS auto-signé
```

## Étapes clés

1. **Réseau et hôtes** — plan d’adressage des trois VM, ports, configuration
   Netplan de VM1 (`192.168.20.10/24`, DNS `.10` et `8.8.8.8`), nom d’hôte FQDN
   `mail-srv.lab.local` et table `/etc/hosts`. Fichiers :
   [`configs/netplan-net-conf.yaml`](configs/netplan-net-conf.yaml),
   [`configs/hosts`](configs/hosts) ; extrait :
   [`logs/01-extrait-reseau-postfix.log`](logs/01-extrait-reseau-postfix.log) ;
   captures : `01-architecture-reseau.png`, `02-configuration-netplan.png`.
2. **Installation et configuration de Postfix** — `apt update && apt upgrade`,
   installation de `postfix` et `mailutils` (réponses Internet Site /
   `lab.local`), sauvegarde de `main.cf`, domaines locaux, `mynetworks`
   `127.0.0.0/8, 192.168.20.0/24`, `Maildir/`, SASL Dovecot, restrictions
   anti-relay, TLS, limites 50 Mo / 500 Mo, remise LMTP ; activation du service
   `submission` sur 587 dans `master.cf`. Fichiers :
   [`configs/postfix-main.cf`](configs/postfix-main.cf),
   [`configs/postfix-master.cf`](configs/postfix-master.cf) ; script :
   [`scripts/01-installer-services.sh`](scripts/01-installer-services.sh).
3. **Dovecot** — installation de `dovecot-core`, `imapd`, `pop3d`, `lmtpd` ;
   `mail_location = maildir:~/Maildir` ; authentification PAM PLAIN/LOGIN avec
   `disable_plaintext_auth = yes` ; sockets Unix `private/auth` (SASL) et
   `private/dovecot-lmtp` (LMTP) partagés avec Postfix. Fichiers :
   [`configs/dovecot-10-mail.conf`](configs/dovecot-10-mail.conf),
   [`configs/dovecot-10-auth.conf`](configs/dovecot-10-auth.conf),
   [`configs/dovecot-10-master.conf`](configs/dovecot-10-master.conf).
4. **Comptes et remise locale** — utilisateurs Linux `test`, `steven`, `jeremy`,
   `jenovi` (création interactive, mot de passe saisi par `passwd`), structure
   `Maildir/{cur,new,tmp}` en `700`, puis test `sendmail -f test@lab.local
   steven@lab.local` et lecture du message reçu. Capture :
   `06-utilisateurs-maildir.png` ; script :
   [`scripts/04-tests-filtrage.sh`](scripts/04-tests-filtrage.sh).
5. **TLS / SSL** — certificat auto-signé RSA 3650 jours `CN=mail.lab.local` dans
   `/etc/ssl/certs/mail.crt` et `/etc/ssl/private/mail.key` (644 / 640, groupe
   `ssl-cert`, `dovecot` membre), `ssl = required`, `ssl_min_protocol =
   TLSv1.2`, liste d’algorithmes ECDHE/AES-GCM/CHACHA20, tests `s_client` sur
   587 (STARTTLS) et 993 (IMAPS). Fichier :
   [`configs/dovecot-10-ssl.conf`](configs/dovecot-10-ssl.conf) ; script :
   [`scripts/02-configurer-tls.sh`](scripts/02-configurer-tls.sh) ; capture :
   `07-tls-certificat-ssl.png`.
6. **Anti-spam et antivirus** — SpamAssassin (`required_score 5.0`, sujet
   `[SPAM]`, Bayes) et `spamass-milter` ; ClamAV, arrêt de `freshclam`, mise à
   jour manuelle puis `clamav-daemon` ; tests GTUBE et EICAR. Fichier :
   [`configs/spamassassin-local.cf`](configs/spamassassin-local.cf) ; extrait :
   [`logs/03-extrait-dns-filtrage-tests.log`](logs/03-extrait-dns-filtrage-tests.log) ;
   capture : `08-spamassassin-gtube.png`.
7. **DNS Bind9** — zones directe et inverse déclarées dans
   `named.conf.local`, enregistrements A, NS, MX 10, SPF et PTR, vérification
   `named-checkconf` / `named-checkzone`, redémarrage et tests `dig`, puis
   configuration DNS de VM2 et VM3. Fichiers :
   [`configs/bind-named.conf.local`](configs/bind-named.conf.local),
   [`configs/bind-db.lab.local`](configs/bind-db.lab.local),
   [`configs/bind-db.192.168.20`](configs/bind-db.192.168.20) ; captures :
   `09-dns-zone-directe.png`, `10-dns-verification.png`.
8. **Thunderbird et validation** — comptes IMAP 993 SSL/TLS et SMTP 587
   STARTTLS (serveur `mail.lab.local`, alerte certificat auto-signé à accepter),
   envoi entre VM2 et VM3, SMTP authentifié en ligne de commande, IMAP chiffré
   et tableau de validation. Script :
   [`scripts/03-verifier-chaine.sh`](scripts/03-verifier-chaine.sh) ; captures :
   `11-thunderbird-config.png`, `12-tests-thunderbird.png`.

## Résultat prouvé

Le rapport de 30 pages imprime des copies d’écran de terminal et de Thunderbird.
Les 14 captures ci-dessous sont des **rendus fidèles de pages entières du PDF**
à 120 dpi (993 × 1404 px), et non des recréations. Les pages 29–30 montrent
des tests en ligne de commande avec les identifiants de test du laboratoire ;
elles sont publiées telles quelles, et le PDF source est joint dans
[`document/Examen_M1_TP_Linux_messagerie_serveur_DANDOU_GOMA_MANPOUYA.pdf`](document/Examen_M1_TP_Linux_messagerie_serveur_DANDOU_GOMA_MANPOUYA.pdf).

| Capture | Ce que la page documente |
|---|---|
| ![Présentation, adressage et architecture](screenshots/01-architecture-reseau.png) | Page 2 — services déployés, plan d’adressage des 3 VM, ports réseau (25, 587, 993, 995, 143, 53) et début de la configuration Netplan de VM1 |
| ![Configuration Netplan](screenshots/02-configuration-netplan.png) | Page 3 — fragment Netplan et copie d’écran de l’éditeur : `ens33`, `192.168.20.10/24`, DNS `192.168.20.10`, `8.8.8.8`, `1.1.1.1` (voir écarts ci-dessous) |
| ![Postfix main.cf](screenshots/03-postfix-main-cf.png) | Page 6 — début de `main.cf` : `myhostname`, `mydomain`, `mynetworks`, `Maildir/`, SASL Dovecot et restrictions anti-relay |
| ![Postfix master.cf](screenshots/04-postfix-master-cf.png) | Page 8 — capture nano de `main.cf` (interfaces, domaines, relais, alias) puis activation du service `submission` 587 dans `master.cf` et contrôles `postfix check` / `ss` |
| ![Sockets Dovecot](screenshots/05-dovecot-sockets.png) | Page 12 — `10-master.conf` (sockets `auth` et `dovecot-lmtp`) et sortie `ls` listant `auth`, `dovecot-lmtp` et `lmtp` le 8 mai |
| ![Utilisateurs et Maildir](screenshots/06-utilisateurs-maildir.png) | Page 14 — test de remise locale `sendmail`, message dans `Maildir/new` de `steven` : `Delivered-To: steven@lab.local`, `X-Spam-Status: No, score=2.4 required=5.0`, `SpamAssassin 3.4.6`, corps « Test de messagerie local » ; début du chapitre TLS |
| ![Certificat TLS](screenshots/07-tls-certificat-ssl.png) | Page 15 — certificat auto-signé : `Not After: May 4 00:48:05 2036 GMT`, sujet `C=FR, ST=Paris, L=Paris, O=Lab Universite, OU=Informatique, CN=mail.lab.local` ; `10-ssl.conf` et tests `s_client` 587/993 |
| ![SpamAssassin GTUBE](screenshots/08-spamassassin-gtube.png) | Page 17 — `spamassassin.service` `active (running)` depuis le 8 mai 2026 19:49:15 UTC (PID 3129, 122,5 Mio), `local.cf` et début du milter Postfix |
| ![Zone DNS directe](screenshots/09-dns-zone-directe.png) | Page 21 — zone `db.lab.local` (SOA, NS, A, MX 10, TXT SPF) et capture nano de la zone (SOA `mail.lab.local.`, sérial 2) |
| ![Vérification DNS et clients](screenshots/10-dns-verification.png) | Page 23 — `named-checkzone`, tests `dig` A/MX/TXT/inverse, configuration Netplan de VM2 et capture nano (VM2 `192.168.20.20/24`) |
| ![Configuration Thunderbird](screenshots/11-thunderbird-config.png) | Page 25 — installation de Thunderbird et tableaux de paramètres : entrant IMAP `mail.lab.local:993` SSL/TLS, sortant SMTP `mail.lab.local:587` STARTTLS, alerte certificat auto-signé |
| ![Tests Thunderbird](screenshots/12-tests-thunderbird.png) | Page 27 — compte Thunderbird `Jeremy <jeremy@lab.local>` créé, puis procédure de test d’envoi VM2 → VM3, `journalctl -u postfix -f` et contrôle du Maildir de `jeremy` |
| ![Tests SMTP et IMAP en ligne de commande](screenshots/13-tests-smtp-imap-cli.png) | Page 29 — Test 2 SMTP authentifié (hash base64 `AUTH PLAIN`, `openssl s_client -starttls smtp` sur 587, dialogue EHLO/MAIL/RCPT/DATA) et début du Test 3 IMAP chiffré (port 993, compte de test) ; identifiants de test du laboratoire visibles dans le PDF |
| ![Tableau de validation](screenshots/14-tableau-validation.png) | Page 30 — tableau de validation (Postfix/Dovecot, ports 25/587/993, sockets, TLS, DNS A/MX/SPF, SpamAssassin, GTUBE, ClamAV, EICAR, envoi Thunderbird) et fin du Test 3 IMAP (`LOGIN`, `SELECT INBOX`, `FETCH`) avec les identifiants de test du laboratoire |

Valeurs et sorties documentées dans le rapport (copies d’écran des pages
ci-dessus ; il s’agit de constats imprimés dans le rapport, pas de journaux
d’exécution fournis séparément) :

| Élément | Valeur documentée |
|---|---|
| Adressage | VM1 `192.168.20.10`, VM2 `192.168.20.20`, VM3 `192.168.20.30`, réseau `192.168.20.0/24` |
| Sockets Dovecot | `auth` et `dovecot-lmtp` créés le 8 mai 18:29, `lmtp` le 9 mai 08:19 (voir capture p. 12) |
| Certificat TLS | RSA 3650 jours, `Subject: C=FR, ST=Paris, L=Paris, O=Lab Universite, OU=Informatique, CN=mail.lab.local`, expiration 4 mai 2036 00:48:05 GMT |
| SpamAssassin | service `active (running)` depuis le 8 mai 2026 19:49:15 UTC, Main PID 3129 (`spamd`), 3 tâches, 122,5 Mio, 4,338 s CPU |
| Message local remis | `Message-ID: <20260515130535.2B6F560DD0@mail.lab.local>`, date 15 mai 2026 13:05:35 UTC, `X-Spam-Status: No, score=2.4 required=5.0`, `SpamAssassin 3.4.6 (2021-04-09) on mail.lab.local` |
| Thunderbird | compte `Jeremy <jeremy@lab.local>` créé (« Account successfully created ») |
| Zone directe (capture p. 21) | SOA `mail.lab.local.`, sérial 2, NS `mail.lab.local.`, A `192.168.20.10/.20/.30`, MX 10 `mail.lab.local.` |
| Résultats attendus (tableau p. 30) | Postfix/Dovecot actifs, ports 25/587/993 en écoute, TLS 1.2 ou 1.3 sur 587, `* OK Dovecot ready.` sur 993, A/MX/SPF résolus, GTUBE `X-Spam-Status: Yes` (score annoncé 1000.0), EICAR `Eicar-Signature FOUND`, envoi Thunderbird reçu |
| Statut de preuve | Copies d’écran et commandes du rapport ; **aucun journal d’exécution horodaté n’est joint**. Les lignes attendues (dont `postfix/lmtp: ... status=sent (250 2.0.0 Saved)`) sont des attendus du rapport, pas des mesures indépendantes |

Journaux de synthèse (extraits du rapport, sans secret ni chemin local) :

- [`logs/01-extrait-reseau-postfix.log`](logs/01-extrait-reseau-postfix.log) — plan d’adressage, ports, Netplan, hôtes, `main.cf` et `master.cf`.
- [`logs/02-extrait-dovecot-tls.log`](logs/02-extrait-dovecot-tls.log) — Dovecot, sockets, comptes, certificat et tests TLS documentés.
- [`logs/03-extrait-dns-filtrage-tests.log`](logs/03-extrait-dns-filtrage-tests.log) — SpamAssassin, ClamAV, Bind9 et tableau de validation.

## Problèmes rencontrés

| Problème | Écart constaté dans le rapport | Correctif ou précaution |
|---|---|---|
| Nom d’hôte variable | Le texte fixe `mail-srv.lab.local`, `main.cf` déclare `myhostname = mail.lab.local`, la zone directe nomme `mail-srv` mais la capture nano montre `mail.lab.local.` ; des tests visent `mail.lab.local` | Harmoniser un seul FQDN (`mail-srv.lab.local` ou `mail.lab.local`) avant reprise ; la fiche conserve les valeurs telles que documentées |
| Interfaces réseau divergentes | Le texte annonce `enp0s8`/`enp0s3`, les YAML utilisent `ens33` ; la capture VM1 montre `renderer: NetworkManager`, passerelle `192.168.20.2` et DNS `1.1.1.1`, alors que le fragment écrit indique `networkd` sans route | Vérifier les noms d’interface réels (`ip link`) et appliquer un seul YAML cohérent par VM |
| Zone DNS : texte ≠ capture | Le texte final indique sérial `2024010101`, SOA `mail-srv.lab.local.` et des temporisations 3600/1800/604800/86400 ; la capture nano montre sérial 2, SOA `mail.lab.local.` et 604800/86400/2419200/604800 | Rejouer `named-checkzone` sur la version retenue et incrémenter le sérial à chaque modification |
| Chemin du socket milter | Chapitre 4 : `non_smtpd_milters = unix:/spamass/spamass.sock` ; chapitre 9 : `smtpd_milters` et `non_smtpd_milters = unix:/var/run/spamass-milter/spamass-milter.sock` | La valeur du chapitre 9 est retenue dans [`configs/postfix-main.cf`](configs/postfix-main.cf) ; vérifier le socket réellement créé par `spamass-milter` |
| Destinataire du test Thunderbird | Le message est adressé à `steven@lab.local` mais la vérification porte sur le `Maildir/new` de `jeremy`, compte configuré dans Thunderbird | Adresser le test au compte réellement configuré ou vérifier la boîte de `steven` |
| Compte `test` | `test` est utilisé dans les tests (`LOGIN test`, boucle Maildir) mais les commandes `useradd` visibles ne créent que `steven`, `jeremy`, `jenovi` | Créer explicitement `test` ou retirer ce compte des tests |
| Certificat auto-signé | Thunderbird affiche une alerte de sécurité ; le sujet réel (`O=Lab Universite`, `OU=Informatique`) diffère de la commande (`O=Lab`, `OU=Info`) | Accepter l’exception uniquement en laboratoire ; en production prévoir une CA interne ou Let’s Encrypt |
| Secrets dans le rapport | Les pages 29–30 impriment des mots de passe de test et un hash base64 d’authentification, dans le cadre d’un laboratoire | Pages 29–30 capturées et PDF source joint à la demande de l’auteur (dépôt privé) ; aucun identifiant recopié dans les configs, scripts, journaux ou textes |

## Durée et publication

- **Source** : rapport de TP de 30 pages, créé le 15 mai 2026 avec ONLYOFFICE
  9.3.1.8, équipe DANDOU Jenovi, GOMA BIYOT Glade et MAMPOUYA Joslin (Master 1
  STN, UE Administration Système & Réseau sous Linux, 2024–2025), publié dans
  [`document/`](document/). Les copies d’écran internes portent des dates des
  8–9 mai 2026 et du 15 mai 2026.
- **Durée d’exécution** : non renseignée dans le rapport ; aucune durée n’est
  avancée. La refonte de cette fiche (extraction des configs, scripts, journaux,
  14 rendus de pages et schéma) a été réalisée le 23 décembre 2026.
- **Publication** : fiche publiée le 22 décembre 2026 dans `sysadmin-lab`,
  catégorie *Projets personnels & académiques* (`21-projets-personnels`), puis
  refondue le 23 décembre 2026 sur la base du rapport d’équipe fourni.
- **Auteur de la fiche** : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou) ;
  le projet source est un travail d’équipe à trois auteurs cités ci-dessus.
- **Suite possible** : ajouter DKIM/DMARC et un relais sortant, passer le
  certificat sur une CA interne, activer `smtpd_tls_security_level = encrypt`
  partout et instrumenter les tests avec des journaux horodatés reproductibles.
