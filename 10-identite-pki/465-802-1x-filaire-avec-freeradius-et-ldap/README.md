# Mettre en place du 802.1X filaire avec FreeRADIUS et LDAP

## Objectif

Un poste branché sur un port 802.1X n'obtient pas d'accès réseau avant de
s'être authentifié. L'authentificateur (le commutateur) ne laisse passer que
l'EAPOL ; une fois l'identité vérifiée par RADIUS, il autorise le port et le
poste atteint le réseau protégé.

Le laboratoire reproduit cette chaîne de bout en bout avec un pont Linux, deux
espaces de noms réseau, hostapd en mode filaire, FreeRADIUS et un annuaire
OpenLDAP. Trois choses doivent être vraies à la fin :

1. **avant authentification**, le client a une adresse mais le réseau protégé
   est injoignable : 100 % de perte au ping, `curl` en échec, ensemble nftables
   vide ;
2. **après authentification** d'`alice` en EAP-TTLS/PAP, l'annuaire valide le
   mot de passe, RADIUS répond `Access-Accept`, la MAC du client entre dans
   l'ensemble des ports autorisés et le ping comme le HTTP passent ;
3. **un mauvais mot de passe ou un compte absent** donne `EAP-FAILURE` et le
   port reste fermé ; après redémarrage de la VM, la topologie revient, le port
   est de nouveau fermé et une nouvelle authentification le rouvre.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | QEMU/KVM, VM jetable `srv-dot1x` (2 vCPU, 2 Gio) |
| Système | Debian GNU/Linux 13.2 « trixie », noyau 6.12.57+deb13-amd64 |
| Authentificateur | hostapd **2:2.10-24**, `driver=wired` sur le pont `br0` |
| Serveur RADIUS | FreeRADIUS **3.2.7+dfsg-1+deb13u2**, EAP-TTLS avec mot de passe interne (PAP) |
| Annuaire | slapd **2.6.10+dfsg-1**, base `dc=lab,dc=local`, comptes sous `ou=people` |
| Supplicant | wpa_supplicant **2:2.10-24**, dans l'espace de noms `client` |
| Pare-feu | nftables **1.1.3-1**, table `bridge filtre`, ensemble `autorises` |
| Réseau | NAT QEMU `10.0.2.15/24` sur `ens3`, SSH redirigé sur le port `2298` |
| Topologie | pont `br0` ; `client` **10.10.0.2/24** ; `lan` **10.10.0.1/24**, HTTP sur `8080` |
| Comptes | `alice` / `lab2026` — identifiants de laboratoire, sans valeur ailleurs |
| Annuaire (admin) | `cn=admin,dc=lab,dc=local` / `admin-lab` — mot de passe de laboratoire |
| Secret RADIUS | `dot1x-lab-secret`, partagé entre hostapd et FreeRADIUS sur la boucle locale |

Les mots de passe et le secret ci-dessus sont volontairement en clair : ils
n'existent que dans cette VM jetable et sont recréés par les scripts.

## Architecture

![Chaîne 802.1X : supplicant, pont, hostapd, FreeRADIUS, LDAP](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg).

Le commutateur est simulé par un **pont Linux**. Le client et le réseau
protégé sont deux espaces de noms réseau, reliés au pont par des paires
`veth` : `veth-c` côté client, `veth-s` côté serveur protégé, `veth-p` et
`veth-l` côté pont. hostapd écoute sur `br0` et se comporte comme un
authentificateur filaire : il ne vérifie rien lui-même, il relaie l'EAP vers
FreeRADIUS.

FreeRADIUS expose deux serveurs virtuels : `dot1x` sur `127.0.0.1:1812` reçoit
l'EAP de hostapd, et `inner-dot1x` sur `127.0.0.1:18120` reçoit l'identité et
le mot de passe à l'intérieur du tunnel TTLS. Ce second serveur fait un bind
sur l'annuaire avec le couple fourni par le client.

L'autorisation du port est tenue par nftables, dans la famille `bridge` :

```nft
iifname "veth-p" ether type != 0x888e ether saddr != @autorises drop
```

Tout ce qui vient du client et n'est pas de l'EAPOL (éthertype `0x888e`) est
jeté tant que la MAC source n'est pas dans l'ensemble `autorises`. FreeRADIUS
ajoute cette MAC après un `Access-Accept`, via un module `exec` qui appelle
[`ouvrir-port.sh`](configs/ouvrir-port.sh). Le port est donc réellement fermé
au niveau L2, pas seulement filtré par une règle applicative.

## Étapes clés

1. **Préparation** ([`scripts/01-preparer-serveur.sh`](scripts/01-preparer-serveur.sh)) :
   contrôle du système, des outils déjà présents et de l'accès au dépôt Debian.
   Le nom d'hôte est réappliqué par
   [`scripts/01b-nom-hote.sh`](scripts/01b-nom-hote.sh) — le preseed ne
   l'applique pas (voir les incidents).
2. **Paquets** ([`scripts/02-installer-paquets.sh`](scripts/02-installer-paquets.sh)) :
   `hostapd`, `freeradius`, `freeradius-ldap`, `slapd`, `ldap-utils`,
   `wpasupplicant`, `nftables`. slapd est préconfiguré par debconf (domaine
   `lab.local`, base MDB, administrateur `cn=admin,dc=lab,dc=local`).
3. **Annuaire** ([`configs/ldap-base.ldif`](configs/ldap-base.ldif),
   [`scripts/03-annuaire-ldap.sh`](scripts/03-annuaire-ldap.sh)) : création de
   `ou=people` et du compte `uid=alice,ou=people,dc=lab,dc=local`, puis deux
   binds de contrôle — le bon mot de passe réussit, le mauvais est refusé
   (`Invalid credentials (49)`).
4. **FreeRADIUS** ([`configs/freeradius/dot1x`](configs/freeradius/dot1x),
   [`configs/freeradius/inner-dot1x`](configs/freeradius/inner-dot1x),
   [`configs/freeradius/ldap`](configs/freeradius/ldap),
   [`scripts/04-configurer-radius.sh`](scripts/04-configurer-radius.sh)) :
   serveur extérieur `dot1x`, module `eap` réglé sur TTLS/PAP avec
   `virtual_server = inner-dot1x`, serveur intérieur qui cherche le compte et
   pose `Auth-Type := LDAP`. Les sites par défaut sont retirés pour qu'un seul
   serveur écoute sur `1812`. Le client `localhost` reçoit le secret partagé
   `dot1x-lab-secret` ; le service obtient `CAP_NET_ADMIN` et `CAP_NET_RAW` par
   une unité dérivée, pour que le compte `freerad` puisse modifier nftables.
5. **Topologie et hostapd** ([`configs/dot1x-topologie.sh`](configs/dot1x-topologie.sh),
   [`configs/hostapd.conf`](configs/hostapd.conf),
   [`configs/filtre.nft`](configs/filtre.nft),
   [`scripts/05-topologie.sh`](scripts/05-topologie.sh)) : pont, espaces de
   noms, adresses, serveur HTTP du réseau protégé, règle nftables, puis
   démarrage de hostapd. Le masque `group_fwd_mask=8` est indispensable pour
   que le pont remonte les EAPOL vers la pile locale.
6. **Port fermé** ([`scripts/06-port-ferme.sh`](scripts/06-port-ferme.sh)) :
   sans supplicant, le client ne joint ni `10.10.0.1` ni le port `8080`, et
   l'ensemble `autorises` est vide.
7. **Authentification** ([`scripts/07-authentifier.sh`](scripts/07-authentifier.sh)) :
   wpa_supplicant démarre dans `client` avec
   [`configs/wpa_supplicant-alice.conf`](configs/wpa_supplicant-alice.conf).
   Le journal montre `EAP-SUCCESS`, hostapd enregistre
   `authenticated - EAP type: 21 (TTLS)`, FreeRADIUS journalise
   `Login OK: [alice]`, la MAC entre dans l'ensemble, puis ping et HTTP 200.
8. **Refus** ([`scripts/08-refus.sh`](scripts/08-refus.sh)) : mot de passe faux
   avec l'identité `alice`, puis identité `mallory` absente de l'annuaire.
   Les deux essais donnent `EAP-FAILURE` et le port reste fermé. hostapd est
   redémarré entre les deux essais, car son pilote filaire garde l'état du
   port pour une MAC donnée.
9. **Persistance** ([`scripts/09-redemarrer.sh`](scripts/09-redemarrer.sh),
   [`scripts/10-persistance.sh`](scripts/10-persistance.sh)) : après
   redémarrage, les cinq services sont `enabled / active`, la topologie est
   recréée, le port est fermé, puis une nouvelle authentification le rouvre.

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![topologie](screenshots/01-topologie-et-filtre.png) | `srv-dot1x`, Debian 13.2 ; `slapd`, `freeradius`, `hostapd`, `dot1x-topologie`, `dot1x-serveur` **active** ; pont `br0` et les deux espaces de noms (`10.10.0.2/24`, `10.10.0.1/24`) ; la règle qui jette les non-EAPOL ; ensemble `autorises` **vide** |
| ![port fermé](screenshots/02-port-ferme.png) | MAC du client `fe:02:0c:4f:92:d3` ; ping vers `10.10.0.1` : **100 % de perte** ; `curl` : *Could not connect to server* ; supplicant **arrêté** ; ensemble toujours vide |
| ![authentification](screenshots/03-authentification-eap.png) | `EAP-STARTED` puis `EAP-SUCCESS` ; hostapd : `STA fe:02:0c:4f:92:d3 IEEE 802.1X: authenticated - EAP type: 21 (TTLS)` ; FreeRADIUS : `Login OK: [alice]` ; la chaîne EAPOL → EAP → TTLS → bind LDAP → `Access-Accept` |
| ![port ouvert](screenshots/04-port-ouvert.png) | `elements = { fe:02:0c:4f:92:d3 }` dans l'ensemble nftables ; le journal des ouvertures ; ping **0 % de perte** ; HTTP **200** sur le réseau protégé |
| ![refus](screenshots/05-refus.png) | Mauvais mot de passe : `EAP-FAILURE`, port fermé, RADIUS `Login incorrect (ldap: Bind credentials incorrect)` ; `mallory` : `EAP-FAILURE`, port fermé, `No Auth-Type found` ; ensemble vide et ping à 100 % de perte |
| ![redémarrage](screenshots/06-apres-redemarrage.png) | Après redémarrage : cinq services `enabled / active`, ensemble vide, ping injoignable ; puis `EAP-SUCCESS`, port rouvert pour la nouvelle MAC, HTTP 200 |

La MAC du client est tirée au hasard à chaque recréation de la topologie :
les captures du 26 novembre montrent `fe:02:0c:4f:92:d3`, les journaux finaux
`02:5b:1c:d4:31:da`. C'est la même procédure, rejouée après redémarrage.

Journaux :

- [`logs/01-preparation.txt`](logs/01-preparation.txt) et
  [`logs/01b-nom-hote.txt`](logs/01b-nom-hote.txt) — système, outils, réseau,
  correction du nom d'hôte.
- [`logs/02-paquets.txt`](logs/02-paquets.txt) — versions installées et état
  des services.
- [`logs/03-ldap.txt`](logs/03-ldap.txt) — création de l'OU et d'Alice, bind
  réussi, bind refusé avec un mauvais mot de passe.
- [`logs/04-radius.txt`](logs/04-radius.txt) — configuration TTLS/PAP, contrôle
  `freeradius -XC`, écoute sur `1812` et `18120`.
- [`logs/05-topologie.txt`](logs/05-topologie.txt) — pont, espaces de noms,
  serveur protégé, ensemble vide.
- [`logs/06-port-ferme.txt`](logs/06-port-ferme.txt) — ping et HTTP en échec
  avant authentification.
- [`logs/07-authentification.txt`](logs/07-authentification.txt) — `EAP-SUCCESS`,
  `Login OK`, MAC autorisée, ping et HTTP 200.
- [`logs/08-refus.txt`](logs/08-refus.txt) — les deux refus et le port fermé.
- [`logs/09-redemarrage.txt`](logs/09-redemarrage.txt) et
  [`logs/10-persistance.txt`](logs/10-persistance.txt) — redémarrage, services,
  port refermé puis rouvert après authentification.

## Ce que le laboratoire ne reproduit pas

- **Pas de commutateur physique.** L'autorisation du port est émulée par
  nftables sur un pont Linux. Un vrai commutateur applique le contrôle au
  niveau du port (PAE), connaît les notions de guest VLAN, VLAN dynamique,
  MAB et Change of Authorization (CoA) : rien de tout cela n'est présent ici.
- **Pas de retrait automatique.** Le laboratoire ajoute la MAC à l'ensemble
  après un `Access-Accept` ; il ne la retire pas sur `EAPOL-Logoff`, sur une
  déconnexion ou après un délai. Sur un vrai port, l'authentificateur referme
  l'accès. Ici, le jeu est vidé au redémarrage de la topologie.
- **TTLS/PAP, pas EAP-TLS.** L'identité est un mot de passe dans un tunnel
  TLS ; il n'y a ni certificat client ni validation du certificat serveur
  (le supplicant n'a pas de `ca_cert`, FreeRADIUS utilise son certificat
  auto-signé). Le tunnel chiffre l'échange, mais le client ne prouve pas
  l'identité du serveur RADIUS.
- **Tout est sur la même machine.** Le supplicant, l'authentificateur, RADIUS
  et l'annuaire tournent dans la même VM. L'EAPOL circule réellement sur
  `veth`/`br0`, mais il n'y a ni pilote réseau physique ni latence de commutation.
- **Pas de comptabilité ni de politique de session.** Aucun accounting RADIUS,
  pas de `Session-Timeout`, pas de réauthentification périodique, pas de VLAN
  attribué dynamiquement.
- **LDAP en clair sur la boucle locale.** Le bind vers l'annuaire n'est pas
  chiffré ; il faudrait LDAPS ou StartTLS hors de ce laboratoire.
- **Identifiants de laboratoire.** `alice` / `lab2026`, l'administrateur
  `admin-lab` et le secret `dot1x-lab-secret` sont publics et volontairement
  faibles. Ils ne doivent pas être réutilisés.

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| hostapd ne démarrait pas après l'installation | Le paquet masque l'unité tant que `DAEMON_CONF` n'est pas défini | `DAEMON_CONF` renseigné puis `systemctl unmask hostapd` dans [`scripts/05-topologie.sh`](scripts/05-topologie.sh) |
| hostapd ne voyait jamais le supplicant, aucun EAPOL | Un pont Linux ne remonte pas les trames de groupe `01:80:c2:00:00:03` vers la pile locale | `echo 8 > /sys/class/net/br0/bridge/group_fwd_mask`, dans [`configs/dot1x-topologie.sh`](configs/dot1x-topologie.sh) |
| RADIUS rejetait hostapd sans explication claire | Le client `localhost` livré par le paquet utilise le secret `testing123`, différent de celui de hostapd | Le secret est réécrit en `dot1x-lab-secret` des deux côtés par [`scripts/04-configurer-radius.sh`](scripts/04-configurer-radius.sh) |
| Le serveur intérieur refusait Alice avec `No Auth-Type found` | Le bloc `authenticate` du serveur intérieur ne définissait aucun `Auth-Type` ; le mot de passe PAP n'était traité par personne | Blocs `Auth-Type PAP`, `CHAP`, `MS-CHAP` et `LDAP` ajoutés dans [`configs/freeradius/inner-dot1x`](configs/freeradius/inner-dot1x) |
| Le bind LDAP échouait sur un compte pourtant présent | Filtre de recherche trop large, et mot de passe non transmis au module | Filtre `(uid=%{User-Name})` sous `ou=people`, et `control:Password-With-Header += 'userPassword'` dans [`configs/freeradius/ldap`](configs/freeradius/ldap) |
| `nft: Operation not permitted` depuis FreeRADIUS | L'unité livrée pose `NoNewPrivileges=true` : les capacités de fichier sur `nft` sont neutralisées | Unité dérivée avec `AmbientCapabilities=CAP_NET_ADMIN CAP_NET_RAW` (voir [`scripts/04-configurer-radius.sh`](scripts/04-configurer-radius.sh)) |
| La MAC n'était jamais ajoutée à l'ensemble | hostapd transmet `02-5B-1C-...` (tirets, majuscules), nftables attend `02:5b:1c:...` | Normalisation par `tr 'A-F' 'a-f' \| tr '-' ':'` dans [`configs/ouvrir-port.sh`](configs/ouvrir-port.sh) |
| Le port restait ouvert après un échec, ou l'état d'un essai précédent persistait | Le pilote `wired` de hostapd garde l'état du port par MAC ; le second essai ne repartait pas de zéro | `systemctl restart hostapd` entre deux tentatives, dans [`scripts/08-refus.sh`](scripts/08-refus.sh) |
| Le script d'ouverture ne se déclenchait pas sur un `Access-Accept` | FreeRADIUS ne pose `Post-Auth-Type` que pour `Challenge` et `Reject` ; lire `&control:Post-Auth-Type` sur un accept provoque une erreur | Le garde teste `if (&reply:MS-MPPE-Recv-Key)`, présent seulement sur l'accept final ([`configs/freeradius/dot1x`](configs/freeradius/dot1x)) |
| Le second lancement de la topologie échouait | Les interfaces et espaces de noms du lancement précédent existaient encore | Suppression idempotente de `br0`, des `veth` et des espaces de noms au début de [`configs/dot1x-topologie.sh`](configs/dot1x-topologie.sh) |
| Le supplicant refusait de démarrer après un arrêt brutal | Le socket de contrôle `/run/wpa_supplicant/veth-c` restait en place | Suppression du socket avant chaque lancement, et arrêt des processus par les PID de l'espace de noms (`ip netns pids client`), jamais par `pkill wpa_supplicant` qui tuerait aussi le démon système |
| La VM s'appelait `debian`, le preseed demandait `srv-dot1x` | Le fichier de preseed est lu après `netcfg` : `netcfg/get_hostname` arrive trop tard | [`scripts/01b-nom-hote.sh`](scripts/01b-nom-hote.sh) (`hostnamectl` et `/etc/hosts`) |
| La capture sur le terminal virtuel restait vide ou dans une autre police | Un terminal virtuel occupé par un processus restait « in use », et `setfont` sur un VT inactif ne s'applique pas | Capture sur un VT libre, police appliquée au VT cible juste avant l'exécution du script d'affichage |

## Durée et publication

- Durée : environ 6 h de travail effectif, réparties sur les soirées du 24 au
  26 novembre 2026 (installation, annuaire, RADIUS, topologie, captures), avec
  une reprise des journaux finaux le 27.
- Post LinkedIn : à venir.
