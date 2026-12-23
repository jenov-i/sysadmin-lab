# Rapport d’audit — Téléphonie IP avec Kamailio, Asterisk et Linphone

Projet `21-09` · *Projets personnels & académiques* · 22 décembre 2026, refondu le 23 décembre 2026

## Fiche 1 — Contexte et besoin

Le projet consiste à construire un laboratoire VoIP/SIP avancé sous VMware
Workstation, sous forme de neuf travaux pratiques (TP0 à TP8) : appels SIP
directs entre deux clients Linphone, analyse des trames SIP/SDP/RTP/RTCP
avec Wireshark, proxy/registrar SIP Kamailio adossé à MariaDB avec
authentification Digest, DNS SRV/NAPTR/ENUM avec Bind9, puis IP-PBX
Asterisk 20 LTS en PJSIP avec dialplan, messagerie vocale et conférences
ConfBridge. Le document de référence couvre aussi le calcul de bande
passante par codec, les seuils de qualité et un guide de dépannage global.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Cadre | Guide de laboratoire VoIP/SIP avancé, TP0 à TP8, 49 pages (11 mai 2026) |
| Réseau | VMware Workstation Host-Only `192.168.50.0/24`, DHCP désactivé, passerelle `.1` |
| `kamailio-server` | Ubuntu Server 24.04 LTS, `192.168.50.20/24`, 2 vCPU / 2 Go / 20 Go — Kamailio, MariaDB, domaine `rtn.sn` |
| `asterisk-server` | Ubuntu Server 24.04 LTS, `192.168.50.30/24`, 2 vCPU / 4 Go / 30 Go — Asterisk 20 LTS (PJSIP), Bind9, domaine `ec2lt.sn` |
| `client1` | Ubuntu Desktop 24.04 LTS, `192.168.50.40/24`, 2 vCPU / 4 Go / 25 Go — Linphone (`alice`), Wireshark |
| `client2` | Ubuntu Desktop 24.04 LTS, `192.168.50.41/24`, 2 vCPU / 4 Go / 25 Go — Linphone (`bob`), Wireshark |
| Ports | `5060/UDP-TCP` SIP (Kamailio, Asterisk) · `5061/TLS` déclaré en SRV mais non configuré · `53/UDP-TCP` Bind9 · RTP dynamique (ex. `49172`, plage `10000–20000`) |
| Logiciels | Linphone, Wireshark, Kamailio + modules MySQL/TLS/utils/WebSocket, MariaDB, Bind9, Asterisk 20 LTS, `sngrep`, `tcpdump` |
| Livrables publiés | `README.md`, ce rapport, PDF source dans `document/`, 49 rendus de pages dans `screenshots/`, schéma SVG/PNG, 14 configurations, 7 scripts, 3 journaux de synthèse |
| Hors périmètre | TLS/SRTP, exposition Internet, PKI, tests de charge, appels PSTN réels, validation de bout en bout Kamailio → Asterisk |

## Fiche 3 — Prérequis

1. VMware Workstation avec un réseau Host-Only `192.168.50.0/24` sans DHCP
   (le guide cite « vmnet2 ou vmnet non utilisé ») et quatre VM : deux
   Ubuntu Server 24.04 LTS (`.20`, `.30`) et deux Ubuntu Desktop 24.04 LTS
   (`.40`, `.41`).
2. Accès Internet temporaire sur les VM pour `apt`, le téléchargement de
   Kamailio/Asterisk 20 LTS (`asterisk-20-current.tar.gz`), les modules
   Kamailio et Linphone/Wireshark.
3. Droits `sudo` sur les VM ; utilisateur ajouté au groupe `wireshark`
   (`dumpcap`) sur les clients pour capturer sans root.
4. Aucun secret ne doit être publié : le guide imprime des mots de passe de
   laboratoire (base MariaDB/Kamailio, comptes SIP `alice`/`bob`, comptes
   PJSIP `1000`/`2000`, PIN de messagerie et de conférence). La fiche les
   remplace par des placeholders dans tous les fichiers texte et ne les
   recopie pas dans les journaux.
5. Les tests `dig` supposent Bind9 actif sur `.30` ; les tests d’appel
   supposent Linphone configuré sur chaque client et les pare-feux UFW
   autorisant ICMP et RTP (`sudo ufw allow proto icmp`,
   `sudo ufw allow proto udp port 10000:20000`).

## Fiche 4 — Architecture et flux

- **TP0 — appels directs** : Linphone sur `.40` et `.41` sans proxy,
  `sip:alice@192.168.50.40` et `sip:bob@192.168.50.41` ; SIP sur 5060, RTP
  dynamique ; Wireshark capture l’INVITE, la réponse SDP et les flux média.
- **TP2 — Kamailio** : les clients s’enregistrent sur `.20` avec
  `alice@rtn.sn` / `bob@rtn.sn` ; REGISTER non authentifié → `401` avec
  `WWW-Authenticate` Digest MD5 → REGISTER avec `Authorization: Digest` →
  `200 OK`. Kamailio stocke les localisations dans MySQL (`usrloc`,
  `db_mode 2`), ajoute `Record-Route` et relaie l’INVITE (`t_relay()`).
- **TP3 — Bind9** : sur `.30`, zones `rtn.sn` (A, SRV SIP, NAPTR),
  `ec2lt.sn` (A, SRV, NAPTR), `e164.arpa` (NAPTR `E2U+sip`) et zone inverse
  `50.168.192.in-addr.arpa` déclarée. Résolution NAPTR → SRV → A.
- **TP6 — Asterisk** : sur `.30`, transports PJSIP UDP/TCP 5060, endpoints
  `1000` (Alice) et `2000` (Bob) dans le contexte `lab-context`,
  `direct_media=no`, `rtp_symmetric=yes`, tronc `kamailio-trunk` vers
  `192.168.50.20:5060`. Dialplan : 1000/2000 avec renvoi voicemail, 9999
  Echo, 8000 ConfBridge, 8500 VoicemailMain, 8600 SayUnixTime, `_1XXXX`
  inter-domaines.
- **TP7–TP8** : `voicemail.conf` (contexte `lab-voicemail`, boîtes 1000/2000,
  spool `/var/spool/asterisk/voicemail/lab-voicemail/<poste>/INBOX/`) et
  `confbridge.conf` (`default_bridge` 10 participants, `recording_bridge` 20,
  salles 8000 publique, 8001 avec PIN, 8002 enregistrée).
- **Média** : RTP UDP, en-tête 12 octets + payload ; RTCP (SR/RR) sur port
  RTP+1 pour les statistiques QoS ; G.711 20 ms ≈ 80 kbps par appel,
  160 kbps en bidirectionnel.
- **Écart de plan de nommage** : `rtn.sn` (Kamailio) et `ec2lt.sn`
  (Asterisk) coexistent ; le tronc et le motif `_1XXXX` sont déclarés, mais
  le guide n’imprime aucun test d’appel Kamailio → Asterisk.
- Schéma : [`../schemas/architecture.svg`](../schemas/architecture.svg) et
  [`../schemas/architecture.png`](../schemas/architecture.png).

```
client1 .40 (alice)                     client2 .41 (bob)
Ubuntu Desktop 24.04 · Linphone         Ubuntu Desktop 24.04 · Linphone
        │ TP0 : appel direct SIP P2P (sans proxy)
        └────────────────┬──────────────────────┘
                         │ SIP 5060 · SDP · RTP/RTCP dynamique
          ┌──────────────┴───────────────┐
          ▼                              ▼
kamailio-server .20             asterisk-server .30
Kamailio + MariaDB              Asterisk 20 LTS (PJSIP) + Bind9
rtn.sn · REGISTER Digest        ec2lt.sn · endpoints 1000/2000
usrloc db_mode 2 · acc          dialplan · voicemail · ConfBridge
          └──── tronc kamailio-trunk → .20:5060 ────┘
```

## Fiche 5 — Réseau VMware, Ubuntu et Netplan

- **Réseau Host-Only** : `192.168.50.0/24`, DHCP désactivé, passerelle
  `192.168.50.1`. Adressage statique : `.20` Kamailio, `.30` Asterisk +
  Bind9, `.40` client1, `.41` client2.
- **Netplan serveurs** ([`../configs/netplan-kamailio-server.yaml`](../configs/netplan-kamailio-server.yaml),
  [`../configs/netplan-asterisk-server.yaml`](../configs/netplan-asterisk-server.yaml)) :
  `renderer: networkd`, `ens33`, `dhcp4: false`, adresse `/24`, DNS
  `192.168.50.30` et `8.8.8.8`, route par défaut via `192.168.50.1` ;
  fichiers cibles `/etc/netplan/00-installer-config.yaml` (`chmod 600`).
- **Netplan clients** ([`../configs/netplan-client1.yaml`](../configs/netplan-client1.yaml)) :
  `renderer: NetworkManager`, `ens33`, `dhcp4: false`, DNS `192.168.50.30`,
  route par défaut via `192.168.50.1` ; cible
  `/etc/netplan/01-network-manager-all.yaml` ; pour `client2`, remplacer
  `192.168.50.40` par `192.168.50.41`.
- **Commandes du guide** : `sudo netplan apply`, `ip a`, `ping` entre VM,
  `nc -zvu 192.168.50.20 5060`, `nslookup kamailio-server.rtn.sn
  192.168.50.30`, `dig @192.168.50.30 rtn.sn SRV _sip._udp.rtn.sn`.
- **Script de reprise** : [`../scripts/01-preparer-reseau.sh`](../scripts/01-preparer-reseau.sh)
  (rôle `kamailio|asterisk|client1|client2`, `install -m 600`, `netplan apply`,
  contrôles IP/route/ping). Extrait :
  [`../logs/01-extrait-theorie-reseau-tp0-tp1.log`](../logs/01-extrait-theorie-reseau-tp0-tp1.log).
- Captures : pages 8 à 10 (`08-environnement-vmware.png` à
  `10-netplan-clients-connectivite.png`).

## Fiche 6 — TP0–TP1 : Linphone, Wireshark, SIP/SDP/RTP/RTCP

- **TP0 — installation et configuration** : paquets `linphone`,
  `wireshark`/`wireshark-qt`, `pulseaudio`, `alsa-utils` ; utilisateur
  ajouté au groupe `wireshark` pour `dumpcap`. Configuration P2P sans proxy :
  `client1` = `sip:alice@192.168.50.40`, `client2` =
  `sip:bob@192.168.50.41`, codecs PCMU, PCMA, GSM, Opus. Extrait
  `linphonerc` publié : [`../configs/linphonerc-client`](../configs/linphonerc-client)
  (`default_proxy=-1`, DTMF RFC 2833, annulation d’écho, codecs listés).
- **Appel direct** : composer `sip:bob@192.168.50.41` depuis `client1`,
  accepter sur `client2` ; capture `tcpdump` sur `ens33`. Filtres Wireshark
  du guide : `sip`, `sip || rtp`, `sip.Method == "INVITE"`,
  `sip.Status-Code 200` (plage 200–299), `rtp`, `ip.addr` entre `.40` et
  `.41`, `udp.port == 5060`, `rtp.ssrc == 0x12345678` ; analyse
  `Telephony → RTP → RTP Streams / RTP Player`.
- **Exemple d’INVITE imprimé (p. 13–14)** : `From: alice@192.168.50.40`,
  `To: bob@192.168.50.41`, SDP `m=audio 49172 RTP/AVP 0 8 3 97` (PCMU,
  PCMA, GSM, Opus). Comparaison des codecs : G.711 ≈ 80 kbps, GSM ≈ 29 kbps,
  Opus ≈ 32–40 kbps ; formule
  `BW = (payload + 40 B) × 8 × (1000 / ptime)`.
- **TP1 — capture et séquence** : commande
  `tcpdump -i ens33 -w /tmp/sip_capture.pcap 'port 5060 or portrange 10000-20000'` ;
  séquence INVITE → 100 Trying → 180 Ringing → 200 OK (SDP answer PCMU) →
  ACK → RTP bidirectionnel → BYE → 200 OK. Le 200 OK porte le To-tag et
  un seul codec PCMU (PT 0), port RTP 49000.
- **Exemples RTP/RTCP imprimés (p. 17)** : flux `.40 → .41`, SSRC
  `0xAB12CD34`, 2543 paquets, 0 perdu, jitter max 1,2 ms ; flux inverse
  SSRC `0xEF56AB78`, 2541 paquets, 0 perdu, jitter max 0,8 ms ; Sender
  Report type 200, SSRC `0xAB12CD34`, 408 paquets, 65 280 octets, fraction
  lost 0/256, jitter 1. **Ces valeurs sont des exemples pédagogiques du
  guide, pas des mesures issues d’une capture publiée.**
- **Scripts et journaux** : [`../scripts/05-verifier-kamailio.sh`](../scripts/05-verifier-kamailio.sh)
  pour les contrôles Kamailio ; extrait
  [`../logs/01-extrait-theorie-reseau-tp0-tp1.log`](../logs/01-extrait-theorie-reseau-tp0-tp1.log).
- Captures : pages 11 à 18 (`11-tp0-terminaux-objectifs.png` à
  `18-tp1-conclusion.png`).

## Fiche 7 — TP2–TP3 : Kamailio/MariaDB et Bind9/ENUM

- **Installation Kamailio (TP2, p. 19–20)** : dépendances `build-essential`,
  `bison`, `flex`, `default-libmysqlclient-dev`, `libssl-dev`,
  `libcurl4-openssl-dev`, `libxml2-dev`, `libpcre3-dev` ; paquets `kamailio`,
  `kamailio-mysql-modules`, `kamailio-tls-modules`,
  `kamailio-utils-modules`, `kamailio-websocket-modules`, `mariadb-server` ;
  base `kamailio` (utf8), utilisateur `kamailio@localhost`.
- **`kamailio.cfg`** ([`../configs/kamailio.cfg`](../configs/kamailio.cfg)) :
  `#!define DBURL` avec placeholder `<MOT_DE_PASSE_DB>`, defines
  `WITH_MYSQL`, `WITH_AUTH`, `WITH_USRLOCDB`, `WITH_ACCDB` ; modules `tm`,
  `tmx`, `rr`, `registrar`, `usrloc`, `auth_db`, `acc`, `dialog`, etc. ;
  paramètres `tm` (failure_reply_mode 3, fr_timeout 30, fr_inv_timeout 120),
  `rr`, `registrar` (max_expires 3600), `usrloc` (`db_mode 2`,
  `use_domain 0`), `auth_db` (`calculate_ha1 yes`, `password_column
  password`), `acc`. Routes : `request_route` (Max-Forwards → 483,
  `sanity_check`, CANCEL, transactions, REGISTER → `REGISTRAR`, dialogues
  `loose_route`/404, INVITE → `record_route()` puis `AUTH`, `lookup`),
  `REGISTRAR` (`www_authorize`/`www_challenge` domaine `rtn.sn`, `check_to`,
  `save("location")`), `AUTH` (`proxy_authorize`/`proxy_challenge`,
  `check_from`, `consume_credentials`), `RELAY` (`t_relay`),
  `TOVOICEMAIL` (route vide `return;` — écart consigné).
- **`kamctlrc`** ([`../configs/kamctlrc`](../configs/kamctlrc)) :
  `DBENGINE=MYSQL`, `DBHOST=localhost`, `DBNAME=kamailio`,
  `DBRWUSER=DBROUSER="kamailio"`, mots de passe remplacés par placeholder,
  `DBPORT=3306`, `SIP_DOMAIN=rtn.sn`, `ALIASES_DB_TABLE=aliases`,
  `USERCOL="username"`.
- **Initialisation et comptes** : `kamdbctl create`, `kamctl add alice` /
  `kamctl add bob` (mots de passe saisis interactivement), `kamctl show`,
  `kamailio -c -f /etc/kamailio/kamailio.cfg`, `systemctl enable --now
  kamailio`, `ss -tulnp | grep 5060`, `journalctl -u kamailio -f`.
  Debug : `kamctl ul show`, `kamctl stats`, `kamctl monitor`,
  `kamailio -DD`, `kamcmd core.info`, `kamcmd ul.dump`,
  `kamcmd stats.get_statistics all`, `sngrep`.
- **Linphone côté Kamailio** : compte `sip:alice@rtn.sn`, proxy
  `192.168.50.20:5060/UDP`, expiration 3600 ; équivalent `bob@rtn.sn`.
- **Bind9 (TP3, p. 27–30)** : paquets `bind9`, `bind9utils`, `bind9-doc`,
  `dnsutils`. [`../configs/bind-named.conf.local`](../configs/bind-named.conf.local)
  déclare `rtn.sn`, `ec2lt.sn`, `e164.arpa` et
  `50.168.192.in-addr.arpa` vers `/etc/bind/db.192.168.50`, fichier **non
  fourni par le guide** (écart consigné). Zones publiées :
  [`../configs/bind-db.rtn.sn`](../configs/bind-db.rtn.sn) (SOA serial
  2024010101, NS `ns1.rtn.sn.`, A `ns1`/`kamailio`/`asterisk`/`client1`/
  `client2`, SRV `_sip._udp` et `_sip._tcp` port 5060 vers
  `kamailio.rtn.sn.`, `_sips._tcp` 5061, NAPTR `SIP+D2U`/`SIP+D2T`/
  `SIPS+D2T`), [`../configs/bind-db.ec2lt.sn`](../configs/bind-db.ec2lt.sn)
  (A `.30`, SRV vers `asterisk.ec2lt.sn.`, NAPTR `SIP+D2U`),
  [`../configs/bind-db.e164.arpa`](../configs/bind-db.e164.arpa) (trois
  NAPTR `E2U+sip` pour `+221338205000` → `alice@rtn.sn`,
  `+221338205001` → `bob@rtn.sn`, `+221338206000` → `1000@ec2lt.sn`).
  Le SOA/NS de `e164.arpa` pointe vers `ns1.rtn.sn.`, hors zone (écart).
- **Vérifications DNS** : `named-checkconf`, `named-checkzone rtn.sn`,
  `named-checkzone ec2lt.sn`, `named-checkzone e164.arpa`, redémarrage
  `bind9`, `dig @192.168.50.30` A/SRV/NAPTR et `dig` sur le nom ENUM inversé.
- **Scripts** : [`../scripts/02-installer-kamailio-mariadb.sh`](../scripts/02-installer-kamailio-mariadb.sh)
  (mot de passe DB saisi interactivement, remplacement du placeholder par
  `python3`, `kamdbctl create`, `kamailio -c`),
  [`../scripts/03-configurer-dns-enum.sh`](../scripts/03-configurer-dns-enum.sh)
  (s’arrête si `/etc/bind/db.192.168.50` est absent),
  [`../scripts/05-verifier-kamailio.sh`](../scripts/05-verifier-kamailio.sh),
  [`../scripts/06-verifier-asterisk-dns.sh`](../scripts/06-verifier-asterisk-dns.sh).
  Extrait : [`../logs/02-extrait-kamailio-dns-rtp.log`](../logs/02-extrait-kamailio-dns-rtp.log).
- Captures : pages 19 à 30 (`19-tp2-kamailio-objectifs.png` à
  `30-tp3-verification-conclusion.png`).

## Fiche 8 — TP4–TP8 : SDP/SIMPLE, QoS, Asterisk, voicemail, ConfBridge et preuves

- **TP4 — SDP approfondi et SIP SIMPLE (p. 31–33)** : offre SDP `v=0`,
  `o=alice`, `s=Appel VoIP Lab`, `c=IN IP4 192.168.50.40`, `t=0 0`,
  `m=audio 49172 RTP/AVP 0 8 3 97`, `b=AS:64`, `rtpmap` PCMU/PCMA/GSM/Opus,
  `fmtp` Opus `useinbandfec=1; stereo=1`, `ptime 20`, `maxptime 40`,
  `sendrecv`, `rtcp 49173` ; media vidéo H264/VP8 optionnel ; codec retenu =
  premier codec commun de l’offre (PCMU). SIP SIMPLE : `MESSAGE`
  (`text/plain`) et présence `SUBSCRIBE`/`NOTIFY` avec corps PIDF XML
  (`application/pidf+xml`, statut `open`, contact `sip:bob@192.168.50.41`,
  note « Au bureau »). Captures 31 à 33.
- **TP5 — RTP/RTCP et QoS (p. 34–36)** : paquet G.711 20 ms = Ethernet 14 +
  IPv4 20 + UDP 8 + RTP 12 + payload 160 = 214 octets ; `PPS = 1000/ptime`,
  `payload = débit × ptime / 8000`, `paquet = payload + 40 B`,
  `BW = paquet × 8 × PPS`. Tableau : G.711 20 ms 80 kbps (160
  bidirectionnel), G.711 30 ms 74 kbps (148), G.729A 24 kbps (48), GSM 29
  (58), Opus 32 (64), G.722 80 (160). Seuils : latence < 150 ms acceptable /
  > 300 ms critique, jitter < 30 ms / > 50 ms, perte < 1 % / > 5 %, MOS 4,4
  pour G.711, inacceptable sous 3,5. Dimensionnement : 50 appels G.711 =
  8 Mbps ; 40 Erlangs, GoS 1 % ≈ 55 circuits ≈ 8,8 Mbps ; G.729A 50 appels
  = 2,4 Mbps (réduction annoncée 70 %). Bloc Wireshark imprimé : flux
  `.40:49172 → .41:49000`, SSRC `0xAB12CD34`, PCMU, Max Delta 22,34 ms,
  Max Jitter 1,23 ms, Mean Jitter 0,45 ms, 2543 paquets, 0 perdu, 0 erreur
  de séquence (exemple illustratif). Captures 34 à 36.
- **TP6 — Asterisk 20 LTS (p. 37–41)** : compilation de
  `asterisk-20-current.tar.gz` (`contrib/scripts/install_prereq install`,
  `./configure --with-jansson-bundled`, `make menuselect` avec
  `CORE-SOUNDS-FR-GSM` et `codec_opus` « si disponible », `make -j`,
  `make install`, `make samples`, `make config`, `ldconfig`), compte système
  `asterisk` dans les groupes `audio`/`dialout`, permissions sur
  `/etc/asterisk` et `/var/{lib,log,spool}/asterisk`.
  [`../configs/asterisk-pjsip.conf`](../configs/asterisk-pjsip.conf) :
  transports UDP/TCP 5060, endpoints `1000`/`2000` (`disallow=all`,
  `allow=ulaw/alaw/gsm/opus`, auth et aor, `direct_media=no`,
  `rtp_symmetric=yes`, `force_rport=yes`, `rewrite_contact=yes`,
  `max_contacts=1`, `remove_existing=yes`, `qualify_frequency=30`), tronc
  `kamailio-trunk` (`context=from-kamailio`, `contact=sip:192.168.50.20:5060`,
  `identify match=192.168.50.20`) ; mots de passe remplacés par
  `<MOT_DE_PASSE_1000>` / `<MOT_DE_PASSE_2000>`.
  [`../configs/asterisk-extensions.conf`](../configs/asterisk-extensions.conf) :
  `lab-context` (1000 et 2000 avec `Dial(PJSIP/...,30,rT)` puis
  `Voicemail(...,@lab-voicemail,u)`, 9999 Echo, 8000 ConfBridge, 8500
  VoicemailMain, 8600 SayUnixTime Europe/Paris, `_1XXXX` via
  `kamailio-trunk`), plus salles TP8 8001 (PIN, placeholder
  `<PIN_CONFERENCE>`) et 8002 (`recording_bridge`). CLI : `asterisk -rvvv`,
  `core show version/channels`, `pjsip show endpoints|endpoint 1000|
  registrations|aors|contacts`, `dialplan show lab-context`,
  `dialplan reload`, `rtp set debug on`, `pjsip set logger on`,
  `module reload res_pjsip`, `core reload`. Test annoncé : comptes
  `1000@ec2lt.sn` et `2000@ec2lt.sn` sur `.30`, appel vers 2000,
  `core show channels` montre 2 canaux. Captures 37 à 41 ; page 42 blanche.
- **TP7 — messagerie vocale (p. 43–44)** :
  [`../configs/asterisk-voicemail.conf`](../configs/asterisk-voicemail.conf)
  (`format=wav49|gsm|wav`, `serveremail=asterisk@ec2lt.sn`, `attach=yes`,
  `maxmsg=100`, `maxsecs=300`, `minsecs=3`, `maxgreet=60`, `skipms=3000`,
  `maxsilence=10`, `silencethreshold=128`, `maxlogins=3`,
  `language=fr`, `tz=Europe/Paris`, boîtes 1000/2000 dans `lab-voicemail`
  avec PIN remplacés par placeholders). Test : appel vers 1000, non-réponse
  30 s, message, raccrocher ; consultation via 8500 et PIN ; contrôle de
  `/var/spool/asterisk/voicemail/lab-voicemail/1000/INBOX/` (`msg0000.wav`,
  `.gsm`, `.txt`). Captures 43 et 44.
- **TP8 — ConfBridge (p. 45–47)** :
  [`../configs/asterisk-confbridge.conf`](../configs/asterisk-confbridge.conf)
  (`default_user` avec `music_on_hold_when_empty=yes`,
  `dsp_drop_silence=yes`, `announce_join_leave=yes`, `announce_user_count=yes` ;
  `moderator_user` `marked=yes`, `end_marked=yes`, `admin=yes` ;
  `default_bridge` `max_members=10`, `record_conference=no`,
  `internal_sample_rate=auto`, `mixing_interval=20`, `language=fr` ;
  `recording_bridge` `max_members=20`, `record_conference=yes`). Dialplan :
  8000 publique, 8001 avec PIN saisi au clavier (`Set`, `Read`, `GotoIf`),
  8002 enregistrée. Analyse imprimée : 3 participants = 6 flux RTP
  (3 entrants + 3 sortants), mixage avec exclusion de soi. CLI : `confbridge
  list`, `confbridge list 8000`, `kick`, `mute`/`unmute`,
  `startrecord`/`stoprecord`. Captures 45 à 47.
- **Dépannage (p. 48–49)** : tableau 401/403/404/408/480/486, pas de son
  one-way ou no audio, Kamailio/Asterisk/Bind9/Linphone ; commandes `ping`,
  `traceroute`, `ss -tulnp | grep 5060`, `tcpdump`, `sngrep`, `kamctl`,
  `journalctl -u kamailio`, `asterisk -rvvv`, `tail -f
  /var/log/asterisk/full`, `dig`, `named-checkconf`. Script :
  [`../scripts/07-diagnostic-global.sh`](../scripts/07-diagnostic-global.sh).
  Captures 48 et 49.
- **Scripts et extraits** : [`../scripts/04-installer-asterisk.sh`](../scripts/04-installer-asterisk.sh),
  [`../scripts/06-verifier-asterisk-dns.sh`](../scripts/06-verifier-asterisk-dns.sh),
  [`../scripts/07-diagnostic-global.sh`](../scripts/07-diagnostic-global.sh) ;
  extraits [`../logs/02-extrait-kamailio-dns-rtp.log`](../logs/02-extrait-kamailio-dns-rtp.log)
  et [`../logs/03-extrait-asterisk-depannage.log`](../logs/03-extrait-asterisk-depannage.log).

**Niveau de preuve** : le guide de 49 pages est un **support de TP**. Il ne
contient aucune capture d’écran ni journal d’exécution horodaté ; `pdfimages
-list` est vide et les 49 captures publiées sont des rendus fidèles des pages
du PDF à 120 dpi (993 × 1404 px). Les trames SIP, statistiques RTP/RTCP et
sorties de commandes imprimées sont des exemples pédagogiques ou des
attendus. Les résultats annoncés (enregistrement Digest, appels,
messagerie, conférences) ne sont donc pas prouvés par des traces réelles
jointes ; les journaux de `logs/` sont des extraits de synthèse rédigés à
partir du guide.

## Fiche 9 — Sécurité, limites et problèmes

- **Sécurité prévue** : réseau Host-Only isolé sans DHCP ; authentification
  SIP Digest MD5 côté Kamailio (`auth_db`, `www_authorize`/`proxy_authorize`)
  et `auth_type=userpass` côté PJSIP ; `direct_media=no` et
  `rtp_symmetric=yes` pour faire traverser le média par Asterisk et limiter
  les effets NAT ; UFW à autoriser pour ICMP et RTP en laboratoire.
- **Limites** : `kamailio-tls-modules` est installé et `_sips._tcp` déclaré,
  mais aucun certificat TLS 5061 ni SRTP n’est configuré ; Digest MD5 protège
  le mot de passe sans chiffrer la signalisation ni le média ; pas de
  politique de mots de passe, de rotation ni de gestion de secrets ; pas de
  test de charge ni de supervision ; un seul serveur par rôle.

| Problème / écart | Détail dans le guide | Précautions |
|---|---|---|
| Aucune preuve d’exécution | Guide de TP sans captures ni journaux horodatés ; exemples SIP/RTP des TP1 et TP5 explicitement illustratifs | Rejouer les TP sur les VM, joindre captures et journaux horodatés avant de conclure à un résultat mesuré |
| Secrets en clair dans le PDF source | Mots de passe MariaDB/Kamailio, comptes SIP `alice`/`bob`, endpoints PJSIP `1000`/`2000` et PIN voicemail/conférence imprimés | Remplacés par des placeholders dans `configs/`, `scripts/` et `logs/` ; changer tous ces secrets si le labo est réutilisé |
| Zone inverse sans fichier | `50.168.192.in-addr.arpa` déclarée dans `named.conf.local` vers `db.192.168.50`, absent du guide | Créer SOA/NS/PTR ou retirer la zone ; `03-configurer-dns-enum.sh` s’arrête si le fichier manque |
| Objectif ENUM côté Asterisk non traité | Le TP3 annonce la configuration d’Asterisk pour la résolution ENUM et des appels inter-domaines, mais ne fournit que Bind9 et des tests `dig` | Ajouter `enum.conf`/résolution DNS et un test d’appel réel avant de valider l’objectif |
| Deux domaines SIP parallèles | `rtn.sn` via Kamailio et `ec2lt.sn` via Asterisk ; tronc et `_1XXXX` déclarés sans test d’appel Kamailio → Asterisk | Unifier le plan de numérotation ou tester le routage avec `sngrep` et le CLI Asterisk |
| `route[TOVOICEMAIL]` vide | `kamailio.cfg` : la route appelée après échec de `lookup("location")` contient seulement `return;` puis renvoie 404/405 | Implémenter le renvoi vers Asterisk/voicemail ou renommer la route |
| « Stateless » contestable | La conclusion TP2 qualifie le routage de « stateless » alors que la configuration charge `tm`, `usrloc` (`db_mode 2`), `registrar`, `auth_db`, `acc` | Décrire Kamailio comme proxy/registrar avec état de transaction et base de localisation |
| SOA/NS de `e164.arpa` hors zone | `db.e164.arpa` pointe vers `ns1.rtn.sn.`, hors de `e164.arpa` | Valider avec `named-checkzone e164.arpa` et adapter les NS pour une zone autonome |
| `record_file` ConfBridge douteux | `${STRFTIME(%Y%m%d%H%M%S,,%Y%m%d%H%M%S)}.wav` à double argument, ligne coupée dans le rendu PDF | Simplifier en un seul `STRFTIME` et tester l’enregistrement |
| Codec Opus non garanti | `codec_opus` demandé « si disponible » lors de `make menuselect` ; codec externe à télécharger | Vérifier `core show codecs` ; sinon retirer `allow=opus` |
| Signalisation et média non chiffrés | Modules TLS installés et `_sips._tcp` déclaré, mais aucun TLS/SRTP configuré | Réserver au réseau Host-Only ; en production activer TLS 5061, SRTP et ACL |
| Page 42 blanche | La page 42 ne contient que l’en-tête et le pied de page | Conservée dans les 49 rendus pour la fidélité de pagination |
| Ancienne fiche | Citait un rapport de 107 pages « Téléphonie sur IP et Services » d’un autre groupe (EC2LT) et des affirmations non sourcées (appels internes « maîtrisés », captures non jointes) | Écarté : la fiche s’appuie uniquement sur le guide de 49 pages fourni pour ce projet ; l’ancien document n’est pas publié dans `document/` |

## Fiche 10 — Traçabilité

- **Document de référence** : `guide_voip_sip.pdf`, 49 pages, 421 995 octets,
  SHA-256 `a479fcd6decc86d044db6ed18e38417bc9218ba2a4153f4e40a2d827c6b19f14`,
  PDF 1.7, A4, créé et modifié le 11 mai 2026 à 20:52:04 WAT avec ONLYOFFICE
  9.3.1.8, auteur « Un-named », aucune image embarquée ; copie publiée dans
  [`../document/guide_voip_sip.pdf`](../document/guide_voip_sip.pdf).
- **Structure du guide** : couverture (p. 1), théorie VoIP/SIP/SDP/RTP/RTCP
  et codecs (p. 2–7), environnement VMware et Netplan (p. 8–10), TP0
  Linphone/Wireshark P2P (p. 11–14), TP1 analyse SIP (p. 15–18), TP2
  Kamailio/MariaDB (p. 19–26), TP3 Bind9/ENUM (p. 27–30), TP4 SDP/SIMPLE
  (p. 31–33), TP5 RTP/QoS (p. 34–36), TP6 Asterisk/PJSIP/dialplan
  (p. 37–41), page blanche (p. 42), TP7 voicemail (p. 43–44), TP8 ConfBridge
  (p. 45–47), guide de dépannage (p. 48–49).
- **Captures** : 49 rendus de pages entières du PDF à 120 dpi (993 × 1404 px)
  dans `screenshots/`, nommés `01-couverture.png` à `49-diagnostic-dns.png`,
  dans l’ordre des pages ; aucune capture d’écran n’étant présente dans la
  source, ces rendus sont la reproduction fidèle du seul document fourni.
- **Configurations** (14 fichiers dans `configs/`) :
  `netplan-kamailio-server.yaml`, `netplan-asterisk-server.yaml`,
  `netplan-client1.yaml`, `linphonerc-client`, `kamailio.cfg`, `kamctlrc`,
  `bind-named.conf.local`, `bind-db.rtn.sn`, `bind-db.ec2lt.sn`,
  `bind-db.e164.arpa`, `asterisk-pjsip.conf`, `asterisk-extensions.conf`,
  `asterisk-voicemail.conf`, `asterisk-confbridge.conf`. Les secrets du guide
  sont remplacés par `<MOT_DE_PASSE_DB>`, `<MOT_DE_PASSE_1000>`,
  `<MOT_DE_PASSE_2000>`, `<PIN_1000>`, `<PIN_2000>`, `<PIN_CONFERENCE>` ;
  la consolidation du dialplan TP6 + TP8 et la normalisation YAML/indentation
  sont signalées en tête des fichiers.
- **Scripts** (7 fichiers dans `scripts/`, syntaxe vérifiée par `bash -n`) :
  `01-preparer-reseau.sh`, `02-installer-kamailio-mariadb.sh`,
  `03-configurer-dns-enum.sh`, `04-installer-asterisk.sh`,
  `05-verifier-kamailio.sh`, `06-verifier-asterisk-dns.sh`,
  `07-diagnostic-global.sh` ; aucun secret ni chemin local.
- **Journaux** (3 fichiers dans `logs/`, 6 à 7 Ko chacun) :
  `01-extrait-theorie-reseau-tp0-tp1.log`,
  `02-extrait-kamailio-dns-rtp.log`,
  `03-extrait-asterisk-depannage.log` ; ce sont des extraits de synthèse
  clairement libellés, pas des journaux d’exécution horodatés. L’ancien
  `logs/00-source.txt` a été supprimé.
- **Schéma** : `schemas/architecture.svg` (écrit pour la fiche) rendu en PNG
  1440 × 1000 via Chromium headless.
- **Autre document repéré** : `Rapport T__l__phonie sur IP et Services.pdf`
  (107 pages, 10 029 488 octets, SHA-256
  `a5cca60b71c3b0455ee0f178e398bf19180a46e5f69c0562f831ba1981a0503b`,
  attribué à EC2LT, auteurs Mamadou Abou Diallo et al., encadrant
  M. Mbaye Samb), cité par l’ancienne fiche comme « complément ». Il n’est
  pas produit par l’auteur du guide de 49 pages, n’est pas joint au dépôt et
  n’est plus invoqué pour soutenir les résultats de cette fiche ; sa mention
  est conservée ici pour mémoire.
- **Ancienne version** : fiche publiée le 22 décembre 2026 avec trois fichiers
  (`README.md`, `rapport/audit.md`, `logs/00-source.txt`), sans captures,
  configurations, scripts ni schéma ; elle contenait des chemins locaux et des
  affirmations non sourcées. Elle est remplacée par la présente fiche,
  publiée dans le dépôt privé avec le PDF source (qui contient des secrets
  de laboratoire en clair, cantonnés aux rendus de pages).
