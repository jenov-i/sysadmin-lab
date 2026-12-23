# Téléphonie IP avec Kamailio, Asterisk et Linphone

## Objectif

Construire un **laboratoire VoIP/SIP avancé** en neuf travaux pratiques (TP0
à TP8) sur VMware Workstation : **Linphone** et appels SIP directs
peer-to-peer, **Wireshark** pour disséquer SIP, SDP, RTP et RTCP, **Kamailio**
avec MariaDB comme proxy/registrar SIP à authentification Digest, **Bind9**
pour les zones SRV/NAPTR et ENUM, puis **Asterisk 20 LTS** comme IP-PBX
PJSIP avec dialplan, messagerie vocale et conférences **ConfBridge**. Le guide
couvre aussi le calcul de bande passante par codec, les seuils de qualité
(jitter, latence, perte), le dimensionnement d’un lien VoIP et un guide de
dépannage global.

Ce dossier publie la fiche du guide de laboratoire **VoIP/SIP avancé — TP0 à
TP8** (49 pages, document sans auteur nommé, créé avec ONLYOFFICE 9.3.1.8) :
14 configurations extraites, 7 scripts de reprise, 3 journaux de synthèse,
un schéma d’architecture et **49 rendus fidèles de pages** du PDF source.
Le guide est un **support de TP** : il ne contient ni captures d’exécution ni
journaux horodatés, et les sorties RTP/SIP qu’il imprime sont des exemples
pédagogiques. La fiche le dit explicitement et ne présente aucun résultat
comme une mesure réelle.

## Environnement

| Élément | Détail |
|---|---|
| Cadre | Guide de laboratoire VoIP/SIP avancé, TP0 à TP8, 49 pages (11 mai 2026) — [PDF source](document/guide_voip_sip.pdf) |
| Hyperviseur | VMware Workstation, réseau **Host-Only** `192.168.50.0/24`, DHCP désactivé, passerelle `192.168.50.1` (le guide cite « vmnet2 ou vmnet non utilisé ») |
| `kamailio-server` | Ubuntu Server 24.04 LTS, `192.168.50.20/24`, 2 vCPU / 2 Go / 20 Go — Kamailio (proxy/registrar), MariaDB, modules MySQL/TLS/utils/WebSocket |
| `asterisk-server` | Ubuntu Server 24.04 LTS, `192.168.50.30/24`, 2 vCPU / 4 Go / 30 Go — Asterisk 20 LTS (PJSIP), Bind9 (DNS/ENUM) |
| `client1` | Ubuntu Desktop 24.04 LTS, `192.168.50.40/24`, 2 vCPU / 4 Go / 25 Go — Linphone (`alice`), Wireshark |
| `client2` | Ubuntu Desktop 24.04 LTS, `192.168.50.41/24`, 2 vCPU / 4 Go / 25 Go — Linphone (`bob`), Wireshark |
| Plan de nommage | `rtn.sn` pour Kamailio (SIP `alice@rtn.sn`, `bob@rtn.sn`) ; `ec2lt.sn` pour Asterisk (postes `1000` et `2000`) ; `e164.arpa` pour ENUM |
| Ports | `5060/UDP-TCP` SIP (Kamailio et Asterisk) · `5061/TLS` déclaré en SRV mais non configuré · `53/UDP-TCP` Bind9 · RTP dynamique (ex. `49172`, plage `10000–20000` pour Asterisk) |
| Logiciels | Linphone, Wireshark, Kamailio + modules, MariaDB, Bind9, Asterisk 20 LTS, `sngrep`, `tcpdump`, `kamcmd`/`kamctl` |
| Secrets | Le PDF source imprime des mots de passe de laboratoire (base, comptes SIP, PIN) ; ils ne sont **pas recopiés** dans les fichiers texte : configurations et scripts utilisent des placeholders `<MOT_DE_PASSE_…>` / `<PIN_…>`, et les captures restent dans le cadre du dépôt privé |

## Architecture

![Architecture du laboratoire VoIP/SIP : réseau Host-Only 192.168.50.0/24, quatre VM, signalisation SIP, DNS/ENUM et flux RTP](schemas/architecture.png)

Source vectorielle : [`schemas/architecture.svg`](schemas/architecture.svg).
Configurations extraites : [`configs/`](configs/) · scripts de reprise :
[`scripts/`](scripts/) · journaux de synthèse : [`logs/`](logs/).

```
client1 .40 (alice)                           client2 .41 (bob)
Ubuntu Desktop 24.04 · Linphone               Ubuntu Desktop 24.04 · Linphone
        │  TP0 : appel direct SIP P2P (sans proxy)
        └──────────────────┬────────────────────────────┘
                           │  SIP 5060/UDP-TCP · SDP · RTP/RTCP dynamique
             ┌─────────────┴──────────────┐
             ▼                            ▼
kamailio-server .20                asterisk-server .30
Ubuntu Server 24.04                Ubuntu Server 24.04
Kamailio (proxy/registrar)         Asterisk 20 LTS (IP-PBX B2BUA, PJSIP)
MariaDB · domaine rtn.sn           Bind9 : rtn.sn, ec2lt.sn, e164.arpa
REGISTER Digest (401 → 200 OK)     endpoints 1000/2000 · dialplan lab-context
Record-Route / AUTH / usrloc       voicemail · ConfBridge 8000–8002
        │                            tronc kamailio-trunk → .20:5060
        └────────────── sip/rtp ─────┘
RTP/RTCP : média audio (G.711, GSM, Opus…) · QoS dans Wireshark (TP1, TP5)
ENUM : NAPTR E2U+sip dans e164.arpa · résolution NAPTR → SRV → A
```

- **TP0 — appels directs** : les deux Linphone se joignent par IP
  (`sip:bob@192.168.50.41`), sans proxy ; Wireshark capture SIP et RTP.
- **TP2 — Kamailio** : les clients s’enregistrent sur `192.168.50.20` avec
  `alice@rtn.sn` / `bob@rtn.sn` ; Kamailio authentifie en Digest MD5, stocke
  les localisations dans MySQL (`usrloc`, `db_mode 2`) et reste dans le chemin
  de signalisation via `record_route()`.
- **TP3 — Bind9** : `asterisk-server` sert les zones `rtn.sn`, `ec2lt.sn` et
  `e164.arpa`, avec enregistrements A, SRV SIP et NAPTR (dont `E2U+sip`).
- **TP6 à TP8 — Asterisk** : les comptes `1000`/`2000` s’enregistrent sur
  `192.168.50.30` ; le dialplan `lab-context` route les appels, renvoie vers
  la messagerie vocale (contexte `lab-voicemail`) et ouvre les salles
  ConfBridge `8000`, `8001` (PIN) et `8002` (enregistrée). Un tronc
  `kamailio-trunk` vers `192.168.50.20:5060` est déclaré pour le routage
  inter-domaines `_1XXXX`, sans test d’appel imprimé dans le guide.
- **Média** : RTP transporte la voix, RTCP les rapports QoS (SR/RR) ; le guide
  compare G.711, G.729A, GSM, Opus et G.722, et calcule la bande passante
  (G.711 ≈ 80 kbps/appel, 160 kbps en bidirectionnel).
- **Wireshark** : filtres `sip`, `sip || rtp`, `udp.port == 5060`, `rtp`, et
  analyse `Telephony → RTP → RTP Streams` (SSRC, jitter, paquets perdus).

## Étapes clés

1. **Réseau VMware et hôtes** — création d’un réseau Host-Only `192.168.50.0/24`
   sans DHCP, quatre VM (deux serveurs Ubuntu Server 24.04, deux clients
   Ubuntu Desktop 24.04), adressage statique `.20`, `.30`, `.40`, `.41`.
   Fichiers Netplan : [`configs/netplan-kamailio-server.yaml`](configs/netplan-kamailio-server.yaml),
   [`configs/netplan-asterisk-server.yaml`](configs/netplan-asterisk-server.yaml),
   [`configs/netplan-client1.yaml`](configs/netplan-client1.yaml) (client2 :
   même fichier avec `.41`) ; script :
   [`scripts/01-preparer-reseau.sh`](scripts/01-preparer-reseau.sh) ; captures
   08 à 10 ; extrait :
   [`logs/01-extrait-theorie-reseau-tp0-tp1.log`](logs/01-extrait-theorie-reseau-tp0-tp1.log).
2. **TP0 — Linphone, Wireshark et appels P2P** — installation de Linphone,
   Wireshark (`wireshark-qt`), `pulseaudio` et `alsa-utils`, ajout au groupe
   `wireshark`, configuration `linphonerc` sans proxy avec PCMU/PCMA/GSM/Opus
   ([`configs/linphonerc-client`](configs/linphonerc-client)), appel
   `sip:bob@192.168.50.41` depuis `client1`, analyse des filtres Wireshark,
   exemple d’INVITE et comparaison des codecs (G.711 ≈ 80 kbps, GSM ≈ 29 kbps,
   Opus ≈ 32–40 kbps). Captures 11 à 14.
3. **TP1 — Analyse SIP, SDP, RTP et RTCP** — capture
   `tcpdump -i ens33 -w /tmp/sip_capture.pcap 'port 5060 or portrange 10000-20000'`,
   lecture de l’INVITE, du `100 Trying`, `180 Ringing`, `200 OK` (SDP answer
   PCMU), `ACK`, `BYE`, puis des flux RTP et du Sender Report RTCP ; exemples
   chiffrés du guide explicitement illustratifs. Captures 15 à 18.
4. **TP2 — Kamailio + MariaDB** — installation de Kamailio et de ses modules,
   MariaDB, création de la base `kamailio`, configuration `kamailio.cfg`
   ([`configs/kamailio.cfg`](configs/kamailio.cfg)) et `kamctlrc`
   ([`configs/kamctlrc`](configs/kamctlrc)), initialisation `kamdbctl create`,
   comptes SIP `alice` / `bob` créés interactivement, validation
   `kamailio -c`, démarrage, REGISTER en deux étapes (401 puis 200 OK),
   debug `kamctl`/`kamcmd`/`sngrep`, Via et Record-Route. Script :
   [`scripts/02-installer-kamailio-mariadb.sh`](scripts/02-installer-kamailio-mariadb.sh)
   et [`scripts/05-verifier-kamailio.sh`](scripts/05-verifier-kamailio.sh) ;
   captures 19 à 26 ; extrait :
   [`logs/02-extrait-kamailio-dns-rtp.log`](logs/02-extrait-kamailio-dns-rtp.log).
5. **TP3 — Bind9, SRV/NAPTR et ENUM** — installation de Bind9 sur
   `asterisk-server`, déclaration des zones dans
   [`configs/bind-named.conf.local`](configs/bind-named.conf.local), fichiers
   [`configs/bind-db.rtn.sn`](configs/bind-db.rtn.sn),
   [`configs/bind-db.ec2lt.sn`](configs/bind-db.ec2lt.sn) et
   [`configs/bind-db.e164.arpa`](configs/bind-db.e164.arpa), validation
   `named-checkconf` / `named-checkzone`, redémarrage et tests `dig` A/SRV/NAPTR
   et ENUM. Script :
   [`scripts/03-configurer-dns-enum.sh`](scripts/03-configurer-dns-enum.sh) ;
   captures 27 à 30.
6. **TP4 — SDP approfondi et SIP SIMPLE** — structure complète d’une offre SDP
   (audio, vidéo optionnelle, `rtcp`, `ptime`, `sendrecv`), négociation
   offre/réponse RFC 3264 et choix du codec commun, messagerie `MESSAGE` et
   présence `SUBSCRIBE`/`NOTIFY` avec corps PIDF XML. Captures 31 à 33 ; extrait
   [`logs/02-extrait-kamailio-dns-rtp.log`](logs/02-extrait-kamailio-dns-rtp.log).
7. **TP5 — RTP, RTCP et dimensionnement** — structure d’un paquet G.711 de
   214 octets, formules PPS/payload/bande passante, tableau comparatif des
   codecs (20 et 30 ms), seuils de latence/jitter/perte, calcul pour 50 appels
   simultanés et exemple Erlang-B (40 Erlangs, GoS 1 %, ≈ 55 circuits,
   ≈ 8,8 Mbps), métriques Wireshark. Captures 34 à 36.
8. **TP6 — Asterisk 20 LTS, PJSIP et dialplan** — compilation depuis les
   sources, compte système `asterisk`, transports UDP/TCP 5060, endpoints
   `1000`/`2000` avec auth et aor, tronc `kamailio-trunk`, dialplan
   `lab-context` (1000, 2000, 9999 Echo, 8000 ConfBridge, 8500 VoicemailMain,
   8600 SayUnixTime, `_1XXXX` inter-domaines). Fichiers :
   [`configs/asterisk-pjsip.conf`](configs/asterisk-pjsip.conf),
   [`configs/asterisk-extensions.conf`](configs/asterisk-extensions.conf) ;
   scripts :
   [`scripts/04-installer-asterisk.sh`](scripts/04-installer-asterisk.sh),
   [`scripts/06-verifier-asterisk-dns.sh`](scripts/06-verifier-asterisk-dns.sh) ;
   captures 37 à 41.
9. **TP7 — Messagerie vocale** — `voicemail.conf` avec formats
   `wav49|gsm|wav`, langue française, fuseau `Europe/Paris`, boîtes `1000` et
   `2000` dans le contexte `lab-voicemail`, renvoi depuis `Dial()`, consultation
   via `8500`, stockage dans `/var/spool/asterisk/voicemail/lab-voicemail/1000/INBOX/`
   (`msg0000.wav/.gsm/.txt`). Fichier :
   [`configs/asterisk-voicemail.conf`](configs/asterisk-voicemail.conf) ;
   captures 43 et 44 ; extrait :
   [`logs/03-extrait-asterisk-depannage.log`](logs/03-extrait-asterisk-depannage.log).
10. **TP8 — Conférences ConfBridge et dépannage** — profils `default_user`,
    `moderator_user`, ponts `default_bridge` (10 participants) et
    `recording_bridge` (20 participants, enregistrement), salles `8000`,
    `8001` (PIN) et `8002` (enregistrée), mixage audio N entrant + N sortant,
    commandes CLI `confbridge`. Fichier :
    [`configs/asterisk-confbridge.conf`](configs/asterisk-confbridge.conf) ;
    script de diagnostic :
    [`scripts/07-diagnostic-global.sh`](scripts/07-diagnostic-global.sh) ;
    captures 45 à 49.

## Résultat prouvé

Le **guide de 49 pages est un support de TP**, pas un rapport d’exécution :
il ne contient **aucune capture d’écran** ni journal horodaté. Les **49
captures** ci-dessous sont des **rendus fidèles de pages entières du PDF**
à 120 dpi (993 × 1404 px), une par page, dans l’ordre du document. Les trames
SIP, les compteurs RTP (2543 paquets, jitter 1,2 ms…) et les sorties de
commandes présentés dans les TP1 et TP5 sont des **exemples pédagogiques**
imprimés dans le guide, pas des mesures relevées. Le PDF source est joint dans
[`document/guide_voip_sip.pdf`](document/guide_voip_sip.pdf).

| Capture | Ce que la page documente |
|---|---|
| ![Couverture](screenshots/01-couverture.png) | Page 1 — couverture : guide de laboratoire VoIP/SIP avancé TP0 à TP8, VMware Workstation, réseau `192.168.50.0/24`, rôles et adresses des quatre VM |
| ![Introduction VoIP et SIP](screenshots/02-introduction-voip-sip.png) | Page 2 — introduction théorique : définition de la VoIP, avantages, protocole SIP (RFC 3261), acteurs (UAC, UAS, proxy, registrar, B2BUA, TLS 5061) |
| ![Méthodes et codes SIP](screenshots/03-methodes-codes-sip.png) | Page 3 — méthodes SIP (INVITE, ACK, BYE, CANCEL, REGISTER, OPTIONS, INFO, REFER, SUBSCRIBE, NOTIFY, MESSAGE, UPDATE, PRACK), classes de réponses 1xx–6xx, début SDP |
| ![SDP et en-tête RTP](screenshots/04-sdp-rtp.png) | Page 4 — exemple SDP (PCMU, PCMA, Opus), note sur la négociation offre/réponse, schéma et champs de l’en-tête RTP (V, P, X, CC, M, PT, séquence, timestamp, SSRC) |
| ![RTCP, codecs et cycle d'appel](screenshots/05-rtcp-codecs.png) | Page 5 — types RTCP (SR, RR, SDES, BYE, APP, XR), tableau comparatif des codecs audio (G.711, G.729A, G.722, GSM, Opus, iLBC, Speex), début du cycle d’appel SIP |
| ![Cycle d'appel et en-têtes SIP](screenshots/06-cycle-appel-headers.png) | Page 6 — fin du diagramme d’appel (INVITE → 200 OK → ACK → RTP → BYE), tableau des en-têtes SIP essentiels, rôles de Kamailio et début d’Asterisk |
| ![Asterisk, ENUM et rôles](screenshots/07-kamailio-asterisk-enum.png) | Page 7 — rôle d’Asterisk (B2BUA, dialplan, voicemail, conférence, passerelle PSTN) et principe de DNS ENUM (RFC 6116, NAPTR dans `e164.arpa`) |
| ![Environnement VMware](screenshots/08-environnement-vmware.png) | Page 8 — création du réseau VMnet Host-Only, tableau des quatre VM (vCPU, RAM, disque, IP, rôle) et procédure de création des VM |
| ![Netplan des serveurs](screenshots/09-netplan-serveurs.png) | Page 9 — Netplan `kamailio-server` (`192.168.50.20/24`, DNS `.30` et `8.8.8.8`) et début du Netplan `asterisk-server` (`192.168.50.30/24`) |
| ![Netplan clients et connectivité](screenshots/10-netplan-clients-connectivite.png) | Page 10 — fin du Netplan `asterisk-server`, Netplan `client1` (`192.168.50.40/24`), note pour `client2` (`.41`), contrôles ping, `nc` port 5060, DNS et précaution ICMP |
| ![TP0 — terminaux et objectifs](screenshots/11-tp0-terminaux-objectifs.png) | Page 11 — objectifs du TP0, installation de Linphone, `pulseaudio`, `alsa-utils`, installation de Wireshark et permissions `dumpcap` |
| ![TP0 — configuration Linphone](screenshots/12-tp0-configuration-linphone.png) | Page 12 — configuration Linphone en P2P (`alice@.40`, `bob@.41`), extrait `linphonerc` sans proxy avec PCMU/PCMA/GSM/Opus, préparation de la capture |
| ![TP0 — appel direct](screenshots/13-tp0-appel-direct.png) | Page 13 — appel direct `sip:bob@192.168.50.41`, filtres Wireshark essentiels (SIP, RTP, INVITE, 2xx, port 5060, SSRC) et début de l’exemple d’INVITE |
| ![TP0 — INVITE et codecs](screenshots/14-tp0-analyse-invite-codecs.png) | Page 14 — fin de l’INVITE avec SDP, tableau comparatif des codecs, formule de bande passante G.711 (80 kbps) et conclusion TP0 |
| ![TP1 — analyse SIP](screenshots/15-tp1-analyse-sip-objectifs.png) | Page 15 — objectifs du TP1, capture `tcpdump` sur `ens33` (port 5060 et plage 10000–20000) et début de l’analyse de l’INVITE |
| ![TP1 — INVITE et séquence](screenshots/16-tp1-invite-sdp.png) | Page 16 — INVITE commenté (Via, Max-Forwards, From, To, Call-ID, CSeq, SDP), séquence complète d’un appel en huit étapes et début du 200 OK |
| ![TP1 — RTP, RTCP et conclusion](screenshots/17-tp1-sequence-rtp-rtcp.png) | Page 17 — 200 OK avec SDP answer PCMU, exemple de statistiques RTP, détail d’un paquet RTP, exemple de Sender Report RTCP et conclusion TP1 |
| ![TP1 — note RTCP](screenshots/18-tp1-conclusion.png) | Page 18 — dernière ligne de la conclusion TP1 rappelant que RTCP fournit les statistiques QoS (fraction lost, jitter, RTT) |
| ![TP2 — Kamailio et MariaDB](screenshots/19-tp2-kamailio-objectifs.png) | Page 19 — objectifs du TP2, installation des dépendances, Kamailio et modules, installation de MariaDB, création de la base et de l’utilisateur (mot de passe de laboratoire imprimé dans le guide) |
| ![TP2 — configuration Kamailio](screenshots/20-tp2-installation-kamailio.png) | Page 20 — début de `/etc/kamailio/kamailio.cfg` : `DBURL`, defines `WITH_*`, liste des modules et premiers `modparam` |
| ![TP2 — paramètres et routage](screenshots/21-tp2-configuration-kamailio.png) | Page 21 — paramètres `registrar`, `usrloc`, `auth_db` et `acc`, début de `request_route` (Max-Forwards, `sanity_check`, CANCEL, transactions, REGISTER) |
| ![TP2 — Registrar et Auth](screenshots/22-tp2-routes-registrar-auth.png) | Page 22 — fin de `request_route` (INVITE, `record_route`, `lookup`), routes `REGISTRAR` (`www_authorize`) et `AUTH` (`proxy_authorize`) |
| ![TP2 — base, comptes et démarrage](screenshots/23-tp2-base-donnees-comptes.png) | Page 23 — routes `RELAY` et `TOVOICEMAIL` (vide), `kamdbctl create`, `kamctlrc`, création des comptes `alice`/`bob` via `kamctl add` (identifiants de laboratoire) et début du démarrage |
| ![TP2 — démarrage et Linphone](screenshots/24-tp2-demarrage-linphone.png) | Page 24 — validation `kamailio -c`, activation/démarrage du service, écoute 5060, configuration Linphone `alice@rtn.sn` sur `192.168.50.20` et diagramme REGISTER en deux étapes |
| ![TP2 — REGISTER Digest](screenshots/25-tp2-register-digest.png) | Page 25 — trace détaillée REGISTER sans auth, réponse 401 avec `WWW-Authenticate`, REGISTER avec `Authorization: Digest`, 200 OK ; commandes de debug `kamctl`/`kamcmd` ; début `sngrep` |
| ![TP2 — debug, Record-Route et erreurs](screenshots/26-tp2-debug-record-route.png) | Page 26 — fin de `sngrep`, tableau Via/Record-Route/Route/Contact, erreurs fréquentes Kamailio et conclusion TP2 |
| ![TP3 — DNS et Bind9](screenshots/27-tp3-dns-objectifs.png) | Page 27 — objectifs du TP3, installation de Bind9, `named.conf.local` avec les zones `rtn.sn`, `ec2lt.sn`, `e164.arpa` et la zone inverse déclarée `50.168.192.in-addr.arpa` |
| ![TP3 — zones rtn.sn et ec2lt.sn](screenshots/28-tp3-zones-rtn-ec2lt.png) | Page 28 — zone `db.rtn.sn` (SOA, NS, A, SRV SIP, NAPTR), zone `db.ec2lt.sn` (SOA, A, SRV, NAPTR) et explication de l’inversion ENUM |
| ![TP3 — zone ENUM](screenshots/29-tp3-zone-enum-e164.png) | Page 29 — zone `db.e164.arpa` avec trois NAPTR `E2U+sip` (numéros d’exemple), validation `named-checkconf`/`named-checkzone`, redémarrage Bind9 et tests `dig` A/SRV/NAPTR/ENUM |
| ![TP3 — SRV, NAPTR et conclusion](screenshots/30-tp3-verification-conclusion.png) | Page 30 — tableau récapitulatif A / SRV / NAPTR / ENUM et conclusion TP3 (ordre de résolution NAPTR → SRV → A) |
| ![TP4 — SDP et SIP SIMPLE](screenshots/31-tp4-sdp-simple-objectifs.png) | Page 31 — objectifs du TP4, offre SDP complète (audio, vidéo optionnelle, `rtcp`, `ptime`), schéma de négociation offre/réponse |
| ![TP4 — MESSAGE et présence PIDF](screenshots/32-tp4-message-presence-pidf.png) | Page 32 — codec retenu PCMU, requête SIP `MESSAGE`, `SUBSCRIBE` de présence et `NOTIFY` avec corps PIDF XML (`open`, contact, note) |
| ![TP4 — conclusion](screenshots/33-tp4-conclusion.png) | Page 33 — conclusion TP4 : rôle de SDP, négociation offre/réponse, SIP SIMPLE (MESSAGE, SUBSCRIBE/NOTIFY/PIDF) et Via multiples via Kamailio |
| ![TP5 — RTP/RTCP et formules](screenshots/34-tp5-rtp-rtcp-objectifs.png) | Page 34 — objectifs du TP5, structure détaillée d’un paquet RTP G.711 de 214 octets, formules de débit et calcul G.711 avec/sans Ethernet |
| ![TP5 — bande passante et QoS](screenshots/35-tp5-bande-passante-codecs.png) | Page 35 — tableau des codecs (G.711 20/30 ms, G.729A, GSM, Opus, G.722), seuils de latence/jitter/perte/MOS, dimensionnement 50 appels et Erlang-B, début de l’analyse Wireshark |
| ![TP5 — métriques Wireshark](screenshots/36-tp5-jitter-wireshark.png) | Page 36 — bloc de métriques Wireshark (Max Jitter, Mean Jitter, 2543 paquets, 0 perdu) et conclusion TP5 |
| ![TP6 — Asterisk et installation](screenshots/37-tp6-asterisk-objectifs.png) | Page 37 — objectifs du TP6, dépendances, téléchargement d’Asterisk 20 LTS, `configure`, `make menuselect`, compilation et début de l’installation |
| ![TP6 — permissions et PJSIP](screenshots/38-tp6-installation-pjsip.png) | Page 38 — fin des permissions, activation du service, début de `pjsip.conf` : transports UDP/TCP sur 5060 et endpoint `1000` avec auth/aor (mot de passe de laboratoire) |
| ![TP6 — PJSIP et dialplan](screenshots/39-tp6-pjsip-dialplan.png) | Page 39 — endpoint `2000`, sections auth/aor, début d’`extensions.conf` (`general`, `globals`, `lab-context`, postes 1000 et 2000 avec renvoi vers `lab-voicemail`) |
| ![TP6 — dialplan et tronc Kamailio](screenshots/40-tp6-dialplan-trunk.png) | Page 40 — extensions 9999 Echo, 8000 ConfBridge, 8500 VoicemailMain, 8600 SayUnixTime, `_1XXXX` inter-domaines, tronc `kamailio-trunk` et début des commandes CLI |
| ![TP6 — CLI, tests et erreurs](screenshots/41-tp6-cli-tests-erreurs.png) | Page 41 — commandes CLI Asterisk (PJSIP, dialplan, RTP, logger), configuration des comptes Linphone `1000`/`2000`, test `core show channels`, erreurs fréquentes et conclusion TP6 |
| ![Page blanche](screenshots/42-page-blanche.png) | Page 42 — page sans contenu (en-tête et pied de page uniquement) |
| ![TP7 — messagerie vocale](screenshots/43-tp7-messagerie-vocale.png) | Page 43 — objectifs du TP7, `voicemail.conf` complet (formats, limites, langue `fr`, fuseau `Europe/Paris`), boîtes 1000 et 2000 dans `lab-voicemail`, intégration au dialplan |
| ![TP7 — test de la messagerie](screenshots/44-tp7-tests-voicemail.png) | Page 44 — rechargement du dialplan, procédure de test en huit étapes (appel 1000, non-réponse, message, consultation 8500), contrôle du spool `INBOX` et conclusion TP7 |
| ![TP8 — ConfBridge](screenshots/45-tp8-confbridge.png) | Page 45 — objectifs du TP8, `confbridge.conf` : profils `default_user` et `moderator_user`, pont `default_bridge` (10 participants) et début de `recording_bridge` |
| ![TP8 — profils et dialplan](screenshots/46-tp8-configuration-dialplan.png) | Page 46 — fin de `recording_bridge`, dialplan des salles 8000 (publique), 8001 (PIN) et 8002 (enregistrée), schéma du mixage audio à trois participants et début des commandes CLI |
| ![TP8 — CLI et conclusion](screenshots/47-tp8-analyse-cli-conclusion.png) | Page 47 — fin des commandes ConfBridge (unmute, startrecord/stoprecord) et conclusion TP8 (mixage, `dsp_drop_silence`, N×2 flux RTP) |
| ![Guide de dépannage](screenshots/48-guide-depannage.png) | Page 48 — tableau des erreurs fréquentes SIP (401, 403, 404, 408, 480, 486, one-way/no audio, Kamailio, Asterisk, Bind9, Linphone) et commandes de diagnostic réseau/Kamailio/Asterisk |
| ![Diagnostic DNS](screenshots/49-diagnostic-dns.png) | Page 49 — fin des commandes de diagnostic DNS (`dig` SRV/NAPTR, `named-checkconf`) |

Valeurs et constats imprimés dans le guide (les exemples TP1/TP5 sont
illustratifs et non des mesures) :

| Élément | Valeur documentée |
|---|---|
| Réseau | VMware Workstation Host-Only `192.168.50.0/24`, DHCP désactivé, passerelle `.1` ; quatre VM : `.20` Kamailio, `.30` Asterisk + Bind9, `.40` client1, `.41` client2 |
| Systèmes | Ubuntu Server 24.04 LTS (`.20`, `.30`) et Ubuntu Desktop 24.04 LTS (`.40`, `.41`) ; ressources 2 vCPU, 2/4 Go de RAM, 20/25/30 Go de disque |
| Kamailio | `kamailio.cfg` avec MySQL, `WITH_MYSQL/AUTH/USRLOCDB/ACCDB`, `tm`, `rr`, `registrar`, `usrloc` (`db_mode 2`), `auth_db`, `acc`, `dialog` ; domaine `rtn.sn` ; `kamctlrc` `SIP_DOMAIN=rtn.sn` |
| Comptes SIP | `alice@rtn.sn` et `bob@rtn.sn` créés par `kamctl add` ; mots de passe de laboratoire du guide non recopiés dans les fichiers texte |
| DNS | Zones `rtn.sn`, `ec2lt.sn`, `e164.arpa` et zone inverse `50.168.192.in-addr.arpa` déclarée ; SRV `_sip._udp/_sip._tcp` port 5060, `_sips._tcp` 5061 ; NAPTR `SIP+D2U`, `SIP+D2T`, `SIPS+D2T` ; ENUM `E2U+sip` |
| Asterisk | Version 20 LTS compilée depuis `asterisk-20-current.tar.gz` ; transports PJSIP UDP/TCP 5060 ; endpoints `1000`/`2000` (`ulaw`, `alaw`, `gsm`, `opus`, `direct_media=no`, `rtp_symmetric=yes`) ; tronc `kamailio-trunk` vers `192.168.50.20:5060` |
| Dialplan | `lab-context` : 1000 et 2000 (Dial 30 s puis `Voicemail(...,u)`), 9999 Echo, 8000/8001/8002 ConfBridge, 8500 VoicemailMain, 8600 SayUnixTime, `_1XXXX` via `kamailio-trunk` |
| Messagerie vocale | `lab-voicemail`, boîtes 1000 et 2000, formats `wav49|gsm|wav`, `maxmsg=100`, `maxsecs=300`, `language=fr`, `tz=Europe/Paris`, spool `/var/spool/asterisk/voicemail/` |
| Conférence | `default_bridge` 10 participants, `recording_bridge` 20 participants avec enregistrement, `dsp_drop_silence=yes`, `mixing_interval=20`, salles 8000/8001/8002 ; N participants = N×2 flux RTP |
| Bande passante | G.711 80 kbps/appel (160 kbps bidirectionnel), G.729A 24 kbps (48), GSM 29 kbps (58), Opus 32 kbps (64), G.722 80 kbps (160) ; 50 appels G.711 = 8 Mbps ; Erlang-B 40 Erlangs GoS 1 % ≈ 55 circuits ≈ 8,8 Mbps |
| Exemples TP1/TP5 | Flux RTP `.40:49172 → .41:49000`, SSRC `0xAB12CD34`, 2543 paquets, 0 perdu, jitter max 1,23 ms ; paquet RTP 214 octets ; **valeurs pédagogiques du guide, pas des mesures** |
| Statut de preuve | 49 rendus de pages du PDF ; **aucune capture d’exécution ni journal horodaté n’est fourni** ; les journaux de `logs/` sont des extraits de synthèse rédigés à partir du guide |

Journaux de synthèse (extraits du guide, sans secret ni chemin local) :

- [`logs/01-extrait-theorie-reseau-tp0-tp1.log`](logs/01-extrait-theorie-reseau-tp0-tp1.log) — théorie VoIP/SIP/SDP/RTP/RTCP, adressage, Netplan, TP0 et TP1.
- [`logs/02-extrait-kamailio-dns-rtp.log`](logs/02-extrait-kamailio-dns-rtp.log) — Kamailio/MariaDB, zones Bind9/ENUM, SDP/SIMPLE, RTP/RTCP et bande passante.
- [`logs/03-extrait-asterisk-depannage.log`](logs/03-extrait-asterisk-depannage.log) — Asterisk/PJSIP, dialplan, voicemail, ConfBridge, dépannage et limites.

## Problèmes rencontrés

| Problème / écart constaté | Détail dans le guide | Correctif ou précaution |
|---|---|---|
| Support de TP sans preuve d’exécution | Le PDF ne contient aucune capture d’écran ni journal horodaté ; les trames SIP et statistiques RTP des TP1/TP5 sont des exemples (« exemple », « devrait afficher ») | Présenter ces valeurs comme illustratives ; rejouer les TP sur les VM et joindre des captures et journaux horodatés avant de conclure à un résultat mesuré |
| Mots de passe de laboratoire en clair | Le guide imprime les mots de passe MariaDB/Kamailio, des comptes SIP `alice`/`bob`, des comptes PJSIP `1000`/`2000` et les PIN de messagerie/conférence | Remplacés par des placeholders dans `configs/`, `scripts/` et `logs/` ; si le guide est réutilisé, changer tous ces secrets et ne jamais les publier en clair |
| Zone inverse déclarée sans fichier | `named.conf.local` déclare `50.168.192.in-addr.arpa` vers `/etc/bind/db.192.168.50`, mais le guide ne fournit pas ce fichier | Créer la zone inverse (SOA, NS, PTR) ou retirer la déclaration avant de redémarrer Bind9 ; le script `03-configurer-dns-enum.sh` s’arrête si le fichier manque |
| Objectif ENUM côté Asterisk non traité | Le TP3 annonce « configurer Asterisk pour utiliser la résolution DNS ENUM » et des appels inter-domaines via DNS, mais ne montre que Bind9 et des tests `dig` | Ajouter la configuration `enum.conf`/résolution DNS dans Asterisk et un test d’appel réel avant de valider l’objectif |
| Deux plans SIP parallèles | `rtn.sn` (comptes `alice`/`bob` via Kamailio `.20`) et `ec2lt.sn` (postes `1000`/`2000` via Asterisk `.30`) coexistent ; le tronc `kamailio-trunk` et `_1XXXX` sont déclarés mais aucun appel de bout en bout Kamailio → Asterisk n’est imprimé | Choisir un plan de numérotation unique ou documenter le routage inter-domaines et le tester avec `sngrep` et le CLI Asterisk |
| `route[TOVOICEMAIL]` vide | Dans `kamailio.cfg`, la route appelée quand `lookup("location")` échoue contient seulement `return;`, puis le code renvoie 404/405 | Implémenter un renvoi vers Asterisk/voicemail ou renommer la route pour ne pas laisser croire à une fonction opérationnelle |
| « Stateless » contestable | La conclusion TP2 qualifie Kamailio de « proxy SIP stateless », alors que la configuration charge `tm`, `usrloc` avec `db_mode 2`, `registrar`, `auth_db` et `acc` | Décrire Kamailio comme proxy/registrar avec état de transaction et base de localisation ; « stateless » ne s’applique pas à ce `kamailio.cfg` |
| Zone ENUM hors zone | Dans `db.e164.arpa`, le SOA et le NS pointent vers `ns1.rtn.sn.`, hors de `e164.arpa` | Valider avec `named-checkzone e164.arpa /etc/bind/db.e164.arpa` et adapter les NS si la zone doit être autonome |
| `record_file` ConfBridge douteux | Les deux profils de pont utilisent `${STRFTIME(%Y%m%d%H%M%S,,%Y%m%d%H%M%S)}.wav` (double argument) ; la ligne est coupée par le rendu PDF | Simplifier en un seul appel `STRFTIME` et tester l’enregistrement avant production |
| Codec Opus non garanti | Le TP6 demande d’activer `codec_opus` « si disponible » lors de `make menuselect` ; le codec externe doit être téléchargé | Vérifier `core show codecs` ; sinon retirer `allow=opus` ou installer `codec_opus` avant les tests |
| Signalisation et média non chiffrés | `kamailio-tls-modules` est installé et `_sips._tcp` déclaré, mais aucun certificat/TLS ni SRTP n’est configuré ; l’authentification Digest MD5 protège le mot de passe sans chiffrer le reste | Réserver le labo au réseau Host-Only ; en production activer TLS 5061, SRTP et des ACL réseau |
| Page blanche | La page 42 du PDF ne contient que l’en-tête et le pied de page | Conservée dans les 49 rendus pour la fidélité de pagination ; signalée dans la table des captures |
| Ancienne fiche | L’ancienne fiche citait aussi un rapport de 107 pages « Téléphonie sur IP et Services » d’un autre groupe (EC2LT) et des affirmations non sourcées | Retiré : la présente fiche s’appuie uniquement sur le guide de 49 pages fourni pour ce projet ; l’écart est consigné en fiche 10 de l’audit |

## Durée et publication

- **Source** : `guide_voip_sip.pdf`, 49 pages, 421 995 octets, SHA-256
  `a479fcd6decc86d044db6ed18e38417bc9218ba2a4153f4e40a2d827c6b19f14`,
  A4, créé et modifié le 11 mai 2026 à 20:52:04 WAT avec ONLYOFFICE 9.3.1.8,
  auteur « Un-named » ; copie publiée dans
  [`document/guide_voip_sip.pdf`](document/guide_voip_sip.pdf).
- **Durée** : le guide ne donne aucune durée globale du projet ; seule la
  compilation d’Asterisk est annoncée à « 10–20 minutes selon le CPU ». La
  refonte de cette fiche (49 rendus de pages, 14 configurations, 7 scripts,
  3 journaux, schéma, README et audit) a été réalisée le 23 décembre 2026.
- **Publication** : fiche publiée le 22 décembre 2026 dans `sysadmin-lab`,
  catégorie *Projets personnels & académiques* (`21-projets-personnels`), puis
  refondue le 23 décembre 2026 sur la base du guide de laboratoire de 49 pages,
  PDF source joint.
- **Auteur de la fiche** : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- **Suite possible** : configurer TLS/SRTP, implémenter le renvoi
  `TOVOICEMAIL` et le routage inter-domaines Kamailio → Asterisk, ajouter la
  résolution ENUM côté Asterisk, créer la zone inverse manquante, rejouer les
  TP avec captures et journaux horodatés, et remplacer tous les secrets de
  laboratoire par une gestion dédiée.
