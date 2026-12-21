# Rapport d’audit — Installer pfSense en VM avec interfaces WAN, LAN et DMZ

Projet `04-151` · VM QEMU/KVM `pfsense-lab` · 21 décembre 2026

## Fiche 1 — Contexte et besoin

Le laboratoire doit disposer d’une **maquette de pare-feu pfSense réelle** :
pfSense CE 2.7.2 installé dans une VM QEMU/KVM avec trois interfaces réseau
séparées — WAN (sortie Internet), LAN (administration) et DMZ (zone isolée).
Le livrable attendu est une **maquette de base et des captures de l’interface** :
installation sur disque ZFS, affectation des NICs, adressage de chaque zone,
accès au WebGUI en HTTPS et à SSH, preuve du routage, du NAT et des règles de
filtrage par défaut, sans publier aucun secret.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Hyperviseur | QEMU/KVM (`-enable-kvm -cpu host`), VM lancée par `scripts/01-demarrer-vm-pfsense.sh` |
| VM | 2 vCPU, 2048 Mio de RAM, disque qcow2 20 Go en SATA/AHCI (`ada0`) |
| Système | pfSense CE 2.7.2-RELEASE (amd64), FreeBSD 14.0-CURRENT, configuration `23.3` |
| Interfaces | `vtnet0` WAN (NIC user `10.0.2.0/24`), `vtnet1` LAN (`10.10.0.0/24`), `vtnet2` OPT1/DMZ (`10.20.0.0/24`) |
| MACs | `52:54:00:15:10:01` (WAN), `52:54:00:15:10:02` (LAN), `52:54:00:15:10:03` (DMZ) |
| Adressage | WAN DHCP `10.0.2.15/24` (gw `10.0.2.2`, DNS `10.0.2.3`) ; LAN `10.10.0.1/24` ; DMZ `10.20.0.1/24` |
| Identité | `pfsense-lab.lab.lan`, fuseau `Europe/Paris`, DNS amont `1.1.1.1` et `9.9.9.9` |
| Accès | WebGUI `https://127.0.0.1:8443` (hostfwd vers `10.10.0.1:443`) ; SSH `admin@127.0.0.1:2222` ; HTTP `8080→80` |
| Livrables | `scripts/01` à `04`, `configs/config-pfsense-extrait.xml` + synthèse, `logs/00` à `04`, 14 captures PNG, schéma SVG/PNG, `README.md`, `audit.md` |
| Hors périmètre | Règles de publication de services, VPN (IPsec/OpenVPN/WireGuard), HA CARP, DHCP/DNS résolveur LAN, cluster, montée de version |
| Secrets | Mot de passe admin généré aléatoirement, conservé hors dépôt en mode 0600 ; certificats et clés absents de la configuration publiée |

## Fiche 3 — Prérequis vérifiés

1. Hôte disposant de KVM (`-enable-kvm`), de `qemu-system-x86_64` et de
   `qemu-img`, avec accès réseau pour le téléchargement de l’ISO.
2. ISO officielle pfSense CE 2.7.2 récupérée depuis le miroir
   `https://ftp.fagskolen.gjovik.no/pub/pfSense/` en 12 fragments parallèles :
   archive `574 277 009` octets, `gzip OK`, SHA-256
   `883fb7bc64fe548442ed007911341dd34e178449f8156ad65f7381a02b7cd9e4`
   conforme, puis ISO décompressée de `874 672 128` octets (ISO 9660 bootable
   `PFSENSE`, SHA-256
   `441005f79ea0c155bc4b830a2b4207f8c0804cf7b075d2a6489c0a136cbc5d51`).
3. Disque `lab/vms/pfsense-fw/disk.qcow2` créé en qcow2 20 Go et branché sur
   un contrôleur SATA/AHCI, l’installation ZFS ne détectant pas un disque
   `virtio-blk`.
4. Trois NICs `virtio-net-pci` avec des MACs fixes ; trois réseaux QEMU de
   type `user` : WAN `10.0.2.0/24`, LAN `10.10.0.0/24` (avec redirections
   `8443`, `8080`, `2222`) et DMZ `10.20.0.0/24`.
5. Console VGA `std` (720×400) pilotée par le moniteur HMP
   (`-monitor unix:…,server=on,wait=off`) pour l’installation et
   l’affectation des interfaces.
6. `agent-browser` (Chromium) pour la configuration de l’assistant WebGUI, les
   captures réelles et la vérification de l’interface ; `ssh` et `curl` sur
   l’hôte pour les vérifications.
7. Aucune donnée personnelle réelle n’est traitée ; aucun secret n’est publié.

## Fiche 4 — Architecture et flux

- **Une VM pfSense unique** concentre le filtrage et le routage entre trois
  segments. Chaque NIC virtuelle correspond à une interface pfSense nommée :
  `vtnet0` = WAN, `vtnet1` = LAN, `vtnet2` = OPT1 (description « DMZ »).
- **WAN** : réseau QEMU `user` `10.0.2.0/24`, adresse DHCP `10.0.2.15/24`,
  passerelle `10.0.2.2` (hôte QEMU), DNS `10.0.2.3`. Le trafic sortant de la
  VM et des réseaux LAN/DMZ est traduit (NAT automatique) vers `10.0.2.15`.
- **LAN** : réseau QEMU `10.10.0.0/24`, passerelle pfSense `10.10.0.1/24`.
  Les redirections `hostfwd` exposent le WebGUI HTTPS (`127.0.0.1:8443`) et
  SSH (`127.0.0.1:2222`) sur la LAN. Le client QEMU côté hôte apparaît comme
  `10.10.0.2`.
- **DMZ** : réseau QEMU `10.20.0.0/24`, passerelle pfSense `10.20.0.1/24`.
  Aucune règle `pass` n’est configurée sur cette interface : tout trafic
  initié depuis la DMZ est bloqué par la règle de rejet par défaut.
- **Filtrage** : pfSense applique ses règles intégrées (blocage IPv4/IPv6 par
  défaut, blocage des réseaux privés et bogons sur le WAN, anti-lockout sur la
  LAN) et la règle par défaut « Default allow LAN to any » en IPv4 et IPv6.
- **Administration** : WebGUI HTTPS servi par nginx (certificat auto-signé),
  SSH OpenSSH 9.4 sur la LAN, console VGA accessible via le moniteur QEMU.

## Fiche 5 — Téléchargement et préparation de l’ISO

- Téléchargement de `pfSense-CE-2.7.2-RELEASE-amd64.iso.gz` en 12 fragments
  parallèles (journal [`logs/00-telechargement-iso-pfsense.log`](../logs/00-telechargement-iso-pfsense.log)).
- Assemblage des fragments, contrôle d’intégrité gzip (`gzip OK`) et SHA-256
  de l’archive comparé à la valeur attendue : identiques.
- Décompression en `/home/jenos/Documents/ISO/pfSense-CE-2.7.2-RELEASE-amd64.iso`
  (874 672 128 octets), contrôle `file` : ISO 9660 bootable `PFSENSE`.
- Création du disque qcow2 20 Go puis lancement de la VM avec
  `scripts/01-demarrer-vm-pfsense.sh iso` (disque SATA/AHCI, 3 NICs, ISO en
  lecteur CD, console VGA et moniteur HMP).
- L’option `-drive if=virtio` a été écartée après un premier essai où
  l’installeur ZFS ne voyait aucun disque ; le disque SATA/AHCI est
  immédiatement détecté comme `ada0`.

## Fiche 6 — Installation de pfSense en VM

- Dans l’installeur (captures `01-installeur-bienvenue.png` à
  `03-installation-terminee.png`) : écran de bienvenue, choix Install,
  sélection du système de fichiers **Auto (ZFS)** sur `ada0`, confirmation de
  l’installation, puis éjection du CD par le moniteur QEMU
  (`eject -f ide0-cd0`) et redémarrage sur le disque.
- Le premier démarrage affiche le menu console pfSense 2.7.2-RELEASE ; la VM
  est opérationnelle et propose les options classiques (affectation,
  adressage, réinitialisation, shell, redémarrage, etc.).
- Disque et configuration persistent dans `lab/vms/pfsense-fw/disk.qcow2` ;
  la VM redémarre correctement sur ce disque sans ISO (journal
  `logs/04-reprise-acces-admin.log`).
- Les captures console sont authentiques (résolution VGA texte 720×400) ; les
  captures WebGUI sont prises en 1440×900 (ou 1440×1300 pour la page d’état
  des interfaces).

## Fiche 7 — Configuration des interfaces WAN, LAN et DMZ

- **Affectation console** : `vtnet0` → WAN, `vtnet1` → LAN, `vtnet2` → OPT1
  (capture `04-affectation-interfaces.png`).
- **Adressage console (option 2)** : LAN `10.10.0.1/24`, OPT1 `10.20.0.1/24`,
  aucun VLAN ; WAN conservée en DHCP (capture `06-configuration-opt1-dmz.png`).
  Le menu principal confirme WAN `10.0.2.15/24`, LAN `10.10.0.1/24`, DMZ
  `10.20.0.1/24` (capture `07-interfaces-console.png`).
- **Assistant WebGUI** : connexion sur `https://127.0.0.1:8443`, nom
  `pfsense-lab`, domaine `lab.lan`, DNS `1.1.1.1` et `9.9.9.9`, fuseau
  `Europe/Paris`, WAN en DHCP, LAN `10.10.0.1/24`, remplacement du mot de
  passe admin par un secret aléatoire, rechargement de la configuration.
- **Renommage** : la description de l’interface `opt1` est passée à « DMZ »
  dans Interfaces › OPT1 ; les descriptions WAN et LAN sont restées `WAN` et
  `LAN` (captures `10-affectation-interfaces-web.png` et
  `11-statut-interfaces.png`).
- **Extrait publiable** : `scripts/04-anonymiser-config-pfsense.py` lit
  `/conf/config.xml` et n’en conserve que le système (identité, DNS, fuseau,
  SSH), les trois interfaces, le NAT sortant et les règles de filtrage ;
  aucun utilisateur, hash, certificat ni clé n’est recopié
  (`configs/config-pfsense-extrait.xml`).

## Fiche 8 — Vérifications et résultats

| Contrôle | Résultat mesuré |
|---|---|
| Système | `pfSense CE 2.7.2-RELEASE (amd64)`, FreeBSD 14.0-CURRENT, `pfsense-lab.lab.lan` |
| `ifconfig vtnet0` | `UP`, `10.0.2.15/24`, MAC `52:54:00:15:10:01`, description `WAN`, status `active` |
| `ifconfig vtnet1` | `UP`, `10.10.0.1/24`, MAC `52:54:00:15:10:02`, description `LAN`, status `active` |
| `ifconfig vtnet2` | `UP`, `10.20.0.1/24`, MAC `52:54:00:15:10:03`, description `DMZ`, status `active` |
| `netstat -rn -f inet` | `default → 10.0.2.2` via `vtnet0` (UGS) ; `10.10.0.0/24` et `10.20.0.0/24` connectées |
| `pfctl -sr` | 100 lignes de règles ; `Default deny` IPv4/IPv6 ; WAN : blocage RFC 1918 + bogons ; LAN : anti-lockout 443/80/22 + allow any IPv4/IPv6 ; aucune règle pass sur `vtnet2` |
| `pfctl -sn` | NAT automatique sur `vtnet0` : `10.10.0.0/24` et `10.20.0.0/24` → `10.0.2.15` |
| `ping 10.0.2.2` | 2 paquets envoyés, 2 reçus, 0 % de perte |
| `ping 1.1.1.1` | 3 paquets envoyés, 3 reçus, 0 % de perte |
| WebGUI | `https://127.0.0.1:8443` → HTTP 200, titre `pfSense - Login`, serveur `nginx` |
| SSH | `127.0.0.1:2222` → `SSH-2.0-OpenSSH_9.4`, shell root opérationnel |
| Redirections | ports `8080`, `8443`, `2222` en écoute sur `127.0.0.1` |

Captures correspondantes : `08-login-pfsense.png`, `09-tableau-de-bord.png`,
`10-affectation-interfaces-web.png`, `11-statut-interfaces.png`,
`12-regles-wan.png`, `13-regles-lan.png`, `14-regles-dmz.png`.
Journaux : `logs/02-verification-interfaces-pfctl.log` et
`logs/03-verification-acces-web.log`.

## Fiche 9 — Problèmes et correctifs

| Problème | Correctif |
|---|---|
| Disque `virtio-blk` invisible dans l’installeur ZFS (« 0 disks ») | Passage en SATA/AHCI (`-device ahci` + `-device ide-hd`) détecté comme `ada0` |
| Téléchargement de l’installateur Netgate v1.2-RELEASE trop lent et VM disparue | Téléchargement de l’ISO complète CE 2.7.2 en 12 fragments parallèles avec contrôle `gzip` et SHA-256 |
| `bin/lab.py start` refusait `-monitor … server,nowait` et laissait un socket obsolète | Démarrage QEMU manuel avec `server=on,wait=off` et suppression du socket dans le script 01 |
| `pkill -f "name pfsense-fw"` tuait le shell émetteur | Arrêt par PID via `lab/vms/pfsense-fw/qemu.pid` |
| Description OPT1 non renommée après l’assistant | Passage de la description à « DMZ » dans l’interface web puis vérification sur les captures |
| Captures console en 720×400 (mode texte VGA) | Conservées telles quelles ; l’interface web est capturée en 1440×900/1300 |
| `/tmp/opencode` vidé au redémarrage de l’hôte de lab, secret admin perdu | Réinitialisation du compte par la console (option 3), nouveau secret aléatoire dans User Manager, stocké hors dépôt en mode 0600 |
| Redirection HTTP `8080` vers HTTPS | Comportement attendu, vérifié (HTTP 301) ; l’administration utilise `https://127.0.0.1:8443` |

## Fiche 10 — Conclusion et suite

La maquette de base est **opérationnelle et prouvée** : pfSense CE 2.7.2 est
installé sur disque ZFS dans une VM QEMU/KVM, les trois interfaces WAN, LAN et
DMZ sont affectées et adressées, le WebGUI et SSH répondent via les
redirections de la LAN, le routage par défaut et le NAT sortant fonctionnent,
et les règles de filtrage par défaut sont vérifiées par `pfctl` et par les
captures de l’interface. Aucun secret n’est publié ; la configuration XML est
fournie sous forme d’extrait anonymisé.

Suite proposée : créer une VM de service dans la DMZ et une règle de
publication (NAT + règle WAN) pour valider une exposition contrôlée, ajouter
des règles inter-zones (DMZ → LAN interdite, LAN → DMZ autorisée), activer le
DHCP et le résolveur DNS sur la LAN, puis automatiser la configuration par
l’API pfSense ou Ansible et envisager une haute disponibilité CARP.
