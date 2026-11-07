# Rapport d’audit — Serveur de messagerie Postfix + Dovecot avec anti-spam et antivirus

Projet `21-08` · *Projets personnels & académiques* · 22 décembre 2026, refondu le 23 décembre 2026

## Fiche 1 — Contexte et besoin

Le rapport de TP décrit le déploiement pas à pas d’un serveur de messagerie
complet sur Ubuntu Server 22.04 LTS dans un laboratoire virtuel de trois
machines : Postfix (MTA), Dovecot (MDA, IMAP/POP3 et LMTP), SpamAssassin via
`spamass-milter`, ClamAV avec `freshclam`, un chiffrement TLS par certificat
auto-signé OpenSSL et Bind9 pour le domaine `lab.local` (zones directe et
inverse, MX, SPF, PTR). Deux postes clients (Ubuntu Desktop 22.04 et Windows 10)
utilisent Thunderbird. Le besoin est double : disposer d’une chaîne de
messagerie interne fonctionnelle et documenter précisément sa configuration et
ses tests de validation.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Cadre | Rapport de TP Master 1 — Sciences et Technologies du Numérique, UE « Administration Système & Réseau sous Linux », 2024–2025, 30 pages |
| Équipe du TP | DANDOU Jenovi, GOMA BIYOT Glade, MAMPOUYA Joslin |
| Réseau | `192.168.20.0/24` interne, trois VM |
| VM1 | Ubuntu Server 22.04 LTS, `192.168.20.10`, serveur mail + DNS, FQDN `mail-srv.lab.local` (`myhostname = mail.lab.local`) |
| VM2 | Ubuntu Desktop 22.04, `192.168.20.20`, Thunderbird |
| VM3 | Windows 10, `192.168.20.30`, Thunderbird |
| Domaine | `lab.local` ; zone inverse `20.168.192.in-addr.arpa` |
| Ports | 25/TCP SMTP · 587/TCP Submission STARTTLS · 143/TCP IMAP · 993/TCP IMAPS · 995/TCP POP3S · 53/UDP+TCP DNS |
| Logiciels | Postfix, Dovecot (`core`, `imapd`, `pop3d`, `lmtpd`), SpamAssassin, `spamc`, `spamass-milter`, ClamAV, `clamav-daemon`, Bind9, OpenSSL, Thunderbird |
| Livrables publiés | `README.md`, ce rapport, PDF source dans `document/`, 14 captures de pages, 1 schéma SVG/PNG, 12 fichiers de configuration, 4 scripts, 3 journaux de synthèse |
| Hors périmètre | Relais sortant réel vers Internet, DKIM/DMARC, haute disponibilité, filtrage de contenu avancé |
| Secrets | Le PDF source et les captures 13–14 montrent les identifiants de test du laboratoire (pages 29–30), publiés à la demande de l’auteur dans le dépôt privé ; aucun identifiant n’est recopié dans les fichiers texte |

## Fiche 3 — Prérequis

1. Trois VM sur un réseau interne `192.168.20.0/24` : VM1 Ubuntu Server 22.04
   LTS, VM2 Ubuntu Desktop 22.04, VM3 Windows 10.
2. Accès Internet temporaire sur VM1 pour `apt update`, les paquets et
   `freshclam` ; accès au dépôt de signatures antivirus.
3. Domaine de laboratoire `lab.local` et résolution locale cohérente (hôtes
   statiques ou Bind9).
4. Paquets : `postfix`, `mailutils`, `dovecot-core`, `dovecot-imapd`,
   `dovecot-pop3d`, `dovecot-lmtpd`, `spamassassin`, `spamc`,
   `spamass-milter`, `clamav`, `clamav-daemon`, `bind9`, `bind9utils`.
5. Les quatre comptes Linux du projet (`test`, `steven`, `jeremy`, `jenovi`) et
   leurs boîtes Maildir ; les mots de passe sont saisis interactivement et ne
   figurent pas dans les livrables.
6. Thunderbird installé sur VM2 et VM3 ; le certificat auto-signé doit être
   accepté comme exception de sécurité en laboratoire.
7. Aucune donnée personnelle réelle, aucun secret de production.

## Fiche 4 — Architecture et flux

- **Une VM serveur (`192.168.20.10`)** concentre Postfix, Dovecot,
  SpamAssassin, ClamAV, Bind9 et le certificat TLS.
- **Deux clients** : VM2 (Ubuntu Desktop, `192.168.20.20`) et VM3 (Windows 10,
  `192.168.20.30`), tous deux configurés avec `mail.lab.local` comme serveur
  IMAP 993 (SSL/TLS) et SMTP 587 (STARTTLS).
- **Postfix** reçoit le SMTP (25) et le submission authentifié (587, SASL
  Dovecot via le socket `private/auth`). Il applique les restrictions
  anti-relay (`permit_mynetworks`, `permit_sasl_authenticated`,
  `reject_unauth_destination`), les limites de taille et délègue la remise
  locale à Dovecot via LMTP (`virtual_transport = lmtp:unix:private/dovecot-lmtp`).
- **Chaîne de filtrage** : Postfix transmet les messages au milter
  `spamass-milter` (SpamAssassin, seuil 5.0, sujet `[SPAM]`) ; ClamAV fournit
  l’antivirus et `freshclam` les signatures.
- **Dovecot** stocke les messages en Maildir (`~/Maildir`, `mail_location =
  maildir:~/Maildir`), authentifie via PAM (`10-auth.conf`) et expose IMAP,
  POP3 et LMTP.
- **Bind9** sert la zone directe `lab.local` (A, NS, MX 10, TXT SPF) et la zone
  inverse `20.168.192.in-addr.arpa` (PTR). Schéma publié :
  [`../schemas/architecture.svg`](../schemas/architecture.svg) et
  [`../schemas/architecture.png`](../schemas/architecture.png).

```
VM2 (Thunderbird) ── IMAPS 993 / SMTP 587 ──┐
VM3 (Thunderbird) ── IMAPS 993 / SMTP 587 ──┤
                                             ▼
VM1 192.168.20.10 — Postfix (25, 587) ── spamass-milter / SpamAssassin ── ClamAV
                                             │ LMTP (private/dovecot-lmtp)
                                             ▼
                                          Dovecot (Maildir, PAM, IMAP/POP3)
                                             ▲
                                          Bind9 : A, MX, SPF, PTR
```

## Fiche 5 — Réseau, hôtes et configuration Postfix

- **Adressage** : VM1 `.10`, VM2 `.20`, VM3 `.30` en `/24` ; ports 25, 587,
  993, 995, 143 et 53 listés dans le rapport.
- **Netplan VM1** : fichier publié dans
  [`../configs/netplan-net-conf.yaml`](../configs/netplan-net-conf.yaml)
  (`version: 2`, `renderer: networkd`, `ens33`, `dhcp4: false`,
  `192.168.20.10/24`, DNS `192.168.20.10` et `8.8.8.8`). La capture de la page 3
  montre toutefois un fichier édité avec `renderer: NetworkManager`, une route
  par défaut via `192.168.20.2` et trois DNS (`192.168.20.10`, `8.8.8.8`,
  `1.1.1.1`). Écart consigné en fiche 9.
- **Hôte et résolution** : `hostnamectl set-hostname mail-srv.lab.local` et
  entrées `/etc/hosts` pour `mail.lab.local`, `client1` et `client2`
  ([`../configs/hosts`](../configs/hosts)).
- **Postfix `main.cf`** ([`../configs/postfix-main.cf`](../configs/postfix-main.cf)) :
  `myhostname = mail.lab.local`, `mydomain = lab.local`, `inet_interfaces = all`,
  `inet_protocols = ipv4`, `mydestination = $myhostname, localhost.$mydomain,
  localhost, $mydomain`, `mynetworks = 127.0.0.0/8, 192.168.20.0/24`,
  `home_mailbox = Maildir/`, SASL Dovecot (`smtpd_sasl_auth_enable = yes`,
  `smtpd_sasl_type = dovecot`, `smtpd_sasl_path = private/auth`), restrictions
  anti-relay, TLS (`smtpd_use_tls = yes`, `smtpd_tls_security_level = may`,
  `smtpd_tls_auth_only = yes`), limites 52 428 800 et 524 288 000 octets,
  `smtpd_banner = $myhostname ESMTP`, remise LMTP et milter SpamAssassin.
- **`master.cf`** ([`../configs/postfix-master.cf`](../configs/postfix-master.cf)) :
  décommentage du service `submission` (587) avec `smtpd_tls_security_level=encrypt`,
  `smtpd_sasl_auth_enable=yes`, `smtpd_sasl_path=private/auth` et restriction
  `permit_sasl_authenticated,reject`. Contrôles annoncés : `postfix check` sans
  erreur, écoute sur 25 et 587.
- Extrait de synthèse :
  [`../logs/01-extrait-reseau-postfix.log`](../logs/01-extrait-reseau-postfix.log).
- Script de reprise : [`../scripts/01-installer-services.sh`](../scripts/01-installer-services.sh)
  (mise à jour, paquets, activation des services, comptes et Maildir ; aucun
  mot de passe stocké).

## Fiche 6 — Dovecot, comptes et TLS

- **Dovecot** : `mail_location = maildir:~/Maildir`, `mail_privileged_group =
  mail` ([`../configs/dovecot-10-mail.conf`](../configs/dovecot-10-mail.conf)) ;
  `disable_plaintext_auth = yes`, `auth_mechanisms = plain login`, inclusion PAM
  ([`../configs/dovecot-10-auth.conf`](../configs/dovecot-10-auth.conf)) ;
  sockets `private/auth` (mode 0660, `postfix:postfix`) et `private/dovecot-lmtp`
  (mode 0600, `postfix:postfix`) dans
  [`../configs/dovecot-10-master.conf`](../configs/dovecot-10-master.conf).
- **Sockets constatés** sur la copie d’écran de la page 12 : `auth` et
  `dovecot-lmtp` créés le 8 mai (18:29), `lmtp` le 9 mai (08:19).
- **Comptes** : création de `steven`, `jeremy`, `jenovi` avec `useradd -m -s
  /bin/bash` et mot de passe saisi par `passwd` ; `test` est utilisé dans les
  tests mais sa commande de création n’apparaît pas. Structure Maildir
  `{cur,new,tmp}` en mode 700. Le test de remise locale `sendmail -f
  test@lab.local steven@lab.local` (page 14) montre dans le message reçu :
  `Delivered-To: steven@lab.local`, date du 15 mai 2026 13:05:35 UTC,
  `Message-ID: <20260515130535.2B6F560DD0@mail.lab.local>`,
  `X-Spam-Status: No, score=2.4 required=5.0`, `SpamAssassin 3.4.6
  (2021-04-09) on mail.lab.local`, corps « Test de messagerie local ».
- **TLS** ([`../configs/dovecot-10-ssl.conf`](../configs/dovecot-10-ssl.conf)) :
  certificat auto-signé RSA 3650 jours, `ssl = required`, `ssl_cert =
  </etc/ssl/certs/mail.crt`, `ssl_key = </etc/ssl/private/mail.key`,
  `ssl_min_protocol = TLSv1.2`, `ssl_cipher_list =
  ECDHE+AESGCM:ECDHE+CHACHA20:DHE+AESGCM:!RC4:!aNULL:!MD5`. La capture de la page
  15 montre `Not After: May 4 00:48:05 2036 GMT` et le sujet `C=FR, ST=Paris,
  L=Paris, O=Lab Universite, OU=Informatique, CN=mail.lab.local`. Clé en mode
  640, groupe `ssl-cert`, `dovecot` ajouté au groupe.
- **Tests TLS annoncés** : `openssl s_client -starttls smtp -connect
  localhost:587` (attendu TLSv1.2/1.3) et `openssl s_client -connect
  localhost:993` (attendu `* OK Dovecot ready.`). Captures : pages 14 et 15.
- Extrait : [`../logs/02-extrait-dovecot-tls.log`](../logs/02-extrait-dovecot-tls.log) ;
  scripts : [`../scripts/02-configurer-tls.sh`](../scripts/02-configurer-tls.sh)
  et [`../scripts/03-verifier-chaine.sh`](../scripts/03-verifier-chaine.sh).

## Fiche 7 — Anti-spam, antivirus et DNS

- **SpamAssassin** ([`../configs/spamassassin-local.cf`](../configs/spamassassin-local.cf)) :
  `required_score 5.0`, `rewrite_header Subject [SPAM]`, `add_header all Report
  _REPORT_`, `use_bayes 1`, `bayes_auto_learn 1`. Intégration milter :
  `smtpd_milters` et `non_smtpd_milters = unix:/var/run/spamass-milter/spamass-milter.sock`,
  `milter_default_action = accept`. La capture de la page 17 montre
  `spamassassin.service` `active (running)` depuis le 8 mai 2026 19:49:15 UTC
  (Main PID 3129 `spamd`, 3 tâches, 122,5 Mio, 4,338 s CPU).
- **GTUBE** : chaîne de test soumise à `spamc` ; résultat attendu
  `X-Spam-Status: Yes, score=1000.0` et sujet `[SPAM] Test GTUBE SpamAssassin`.
- **ClamAV** : `clamav` et `clamav-daemon`, arrêt de `clamav-freshclam`,
  `freshclam` manuel puis redémarrage ; test EICAR attendu
  `Eicar-Signature FOUND` et `Infected files: 1`.
- **Bind9** : zones déclarées dans
  [`../configs/bind-named.conf.local`](../configs/bind-named.conf.local) ; zone
  directe [`../configs/bind-db.lab.local`](../configs/bind-db.lab.local) (SOA
  `mail-srv.lab.local.`, NS, A `mail-srv`/`client1`/`client2`, MX 10
  `mail-srv.lab.local.`, TXT `v=spf1 ip4:192.168.20.10 mx -all`) ; zone inverse
  [`../configs/bind-db.192.168.20`](../configs/bind-db.192.168.20) (PTR
  `.10/.20/.30`). La capture nano de la page 21 montre une version antérieure
  avec SOA `mail.lab.local.`, sérial 2 et temporisations 604800/86400/2419200/604800.
- **Clients DNS** : VM2 Netplan avec DNS `192.168.20.10` et recherche
  `lab.local` ; VM3 Windows avec DNS préféré `192.168.20.10` et auxiliaire
  `8.8.8.8`. Tests `dig @127.0.0.1` et `nslookup` annoncés.
- Extrait : [`../logs/03-extrait-dns-filtrage-tests.log`](../logs/03-extrait-dns-filtrage-tests.log) ;
  script : [`../scripts/04-tests-filtrage.sh`](../scripts/04-tests-filtrage.sh).

## Fiche 8 — Tests, résultats et preuves

Le rapport présente un tableau de validation (page 30) et des copies d’écran
intégrées aux pages. Les preuves publiées sont les **rendus fidèles des pages
2, 3, 6, 8, 12, 14, 15, 17, 21, 23, 25, 27, 29 et 30** (120 dpi, 993 × 1404 px),
listés dans le README avec leur légende. Les pages 29–30, qui montrent les
tests SMTP/IMAP en ligne de commande et le tableau de validation, contiennent
les identifiants de test du laboratoire ; elles sont publiées telles quelles
avec le PDF source dans `document/`, sans que ces identifiants soient recopiés
dans les fichiers texte.

| Test | Vérification | Résultat documenté |
|---|---|---|
| Postfix | `systemctl status postfix`, `ss -tlnp` | service actif, ports 25 et 587 en écoute |
| Dovecot | `systemctl status dovecot`, `ss -tlnp` | service actif, port 993 (et 143/110/995) |
| Sockets | `ls` dans `private/` | `auth` et `dovecot-lmtp` présents (capture p. 12) |
| TLS SMTP | `openssl s_client -starttls smtp -connect localhost:587` | TLSv1.2 ou TLSv1.3 attendu |
| TLS IMAP | `openssl s_client -connect localhost:993` | `* OK Dovecot ready.` attendu |
| DNS | `named-checkzone`, `dig` A/MX/TXT/-x | zones `OK`, A `192.168.20.10`, MX `10 mail.lab.local.`, SPF, PTR |
| SpamAssassin | `systemctl status spamassassin`, GTUBE | service actif (capture p. 17) ; `X-Spam-Status: Yes` attendu (score 1000.0) |
| ClamAV | `clamscan` sur fichier EICAR | `Eicar-Signature FOUND` attendu |
| Thunderbird | envoi VM2 → VM3, `journalctl -u postfix -f` | compte `jeremy@lab.local` créé (capture p. 27) ; message reçu et `status=sent (250 2.0.0 Saved)` attendus |
| SMTP authentifié CLI (p. 29) | `openssl s_client -starttls smtp` sur 587, hash `AUTH PLAIN`, EHLO/MAIL/RCPT/DATA | procédure documentée avec le compte de test `steven` ; identifiants de test du laboratoire |
| IMAP chiffré CLI (p. 29–30) | `openssl s_client -connect ...:993`, `LOGIN`, `SELECT INBOX`, `FETCH ENVELOPE` | procédure documentée avec le compte de test `test` ; identifiants de test du laboratoire |

**Niveau de preuve** : les copies d’écran prouvent la configuration réalisée et
certaines sorties (certificat, sockets, service SpamAssassin, message local
remis avec score 2.4, compte Thunderbird). Les autres lignes du tableau de
validation sont des **attendus du rapport** : aucun journal d’exécution horodaté
n’est joint. Les pages 29–30 montrent des procédures de test en ligne de
commande avec identifiants de laboratoire ; elles sont diffusées dans le dépôt
privé à la demande de l’auteur, dans un environnement de test.

## Fiche 9 — Sécurité, limites et problèmes

- **Sécurité mise en place** : TLS sur SMTP et IMAP, `smtpd_tls_auth_only`,
  restrictions anti-relay (`reject_unauth_destination`, `mynetworks` limité au
  réseau interne), SASL Dovecot, SPF et PTR, `disable_plaintext_auth`, Maildir
  en 700, clé privée en 640, SpamAssassin et ClamAV.
- **Limites** : certificat auto-signé (alerte Thunderbird), pas de DKIM/DMARC,
  pas de relais sortant réel, pas de haute disponibilité, environnement
  strictement `lab.local`, absence de journaux d’exécution horodatés.

| Problème / écart | Détail | Précautions |
|---|---|---|
| Nom d’hôte variable | `mail-srv.lab.local` (FQDN), `mail.lab.local` (`myhostname`), capture nano avec `mail.lab.local.` | Harmoniser un seul FQDN avant reprise |
| Interfaces et passerelle | Texte `enp0s8`/`enp0s3`, YAML `ens33` ; capture VM1 `NetworkManager` + passerelle `.2` + DNS `1.1.1.1`, texte `networkd` sans route ; VM2 texte `enp0s3` via `.1`, capture `ens33` via `.2` | Vérifier `ip link` et retenir un YAML unique par VM |
| Zone DNS : texte ≠ capture | Texte : sérial 2024010101, SOA `mail-srv.lab.local.`, temporisations 3600/1800/604800/86400 ; capture : sérial 2, SOA `mail.lab.local.`, 604800/86400/2419200/604800 | Rejouer `named-checkzone` et incrémenter le sérial |
| Socket milter | Chapitre 4 : `/spamass/spamass.sock` ; chapitre 9 : `/var/run/spamass-milter/spamass-milter.sock` | Chemin du chapitre 9 retenu dans `configs/postfix-main.cf` |
| Test Thunderbird | Envoi vers `steven@lab.local`, vérification dans le Maildir de `jeremy` | Vérifier la boîte réellement destinataire |
| Compte `test` | Utilisé dans les tests et la boucle Maildir, création non montrée | Créer explicitement le compte ou l’ôter des tests |
| Secrets du rapport | Pages 29–30 avec identifiants de test et hash base64 | Capturées et PDF joint à la demande de l’auteur (dépôt privé, environnement de test) ; identifiants non recopiés dans les fichiers texte |

## Fiche 10 — Traçabilité

- **Document de référence** : `Examen_M1_TP_Linux_messagerie_serveur_DANDOU_GOMA_MANPOUYA.pdf`,
  30 pages, 3 293 300 octets, SHA-256
  `eb0fef247683acc19c0b99c606aca329f4ffcc99aa1574564af438a93c363ece`,
  créé le 15 mai 2026 15:59:29 WAT avec ONLYOFFICE 9.3.1.8 ; copie publiée
  dans [`../document/Examen_M1_TP_Linux_messagerie_serveur_DANDOU_GOMA_MANPOUYA.pdf`](../document/Examen_M1_TP_Linux_messagerie_serveur_DANDOU_GOMA_MANPOUYA.pdf).
- **Auteurs du rapport** : DANDOU Jenovi, GOMA BIYOT Glade, MAMPOUYA Joslin —
  Master 1 Sciences et Technologies du Numérique, UE Administration Système &
  Réseau sous Linux, année 2024–2025.
- **Captures** : 14 rendus de pages entières du PDF à 120 dpi (pages 2, 3, 6, 8,
  12, 14, 15, 17, 21, 23, 25, 27, 29, 30), publiés dans `screenshots/`. Les
  copies d’écran qu’elles contiennent sont celles imprimées dans le rapport ;
  les pages 29–30 montrent les tests en ligne de commande et le tableau de
  validation, avec les identifiants de test du laboratoire.
- **Configurations** : 12 fichiers dans `configs/`, extraits fidèlement des
  pages du rapport (avec la note sur le chemin milter retenu).
- **Scripts** : 4 scripts de reprise/contrôle dans `scripts/`, sans secret ni
  chemin local.
- **Journaux** : 3 extraits de synthèse dans `logs/` (réseau/Postfix,
  Dovecot/TLS, DNS/filtrage/tests) ; ce sont des extraits du rapport, pas des
  journaux d’exécution. Aucun fichier de provenance séparé n’est conservé.
- **Écart de version** : la fiche antérieure s’appuyait sur un guide de
  43 pages présenté par un autre auteur ; elle est remplacée par le présent
  rapport d’équipe. Le PDF source et les captures 13–14 sont publiés dans le
  dépôt privé à la demande de l’auteur (environnement de test) ; aucun secret
  n’est recopié dans les fichiers texte, configs, scripts ou journaux, et aucun
  chemin local n’est publié.
