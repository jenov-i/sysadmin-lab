# Installer pfSense en VM avec interfaces WAN, LAN et DMZ

## Objectif

Installer **pfSense CE 2.7.2-RELEASE** dans une machine virtuelle QEMU/KVM
(`pfsense-lab`) reliée à **trois interfaces réseau distinctes** : WAN, LAN et
DMZ. Le livrable est une **maquette de base opérationnelle** : installation
sur disque ZFS depuis la console VGA, affectation des trois NICs virtuelles,
adressage statique de la LAN (`10.10.0.1/24`) et de la DMZ (`10.20.0.1/24`),
WAN en DHCP (`10.0.2.15/24`), accès à l’interface WebGUI et à SSH, puis
vérification réelle du routage, de la traduction d’adresses et des règles de
filtrage par défaut, avec captures de l’interface.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | QEMU/KVM (`-enable-kvm -cpu host`), VM lancée avec 2 vCPU, 2048 Mio de RAM |
| Disque | qcow2 20 Go branché en **SATA/AHCI** (`-device ahci` + `-device ide-hd`), vu comme `ada0` par l’installeur |
| Système installé | pfSense CE 2.7.2-RELEASE (amd64), FreeBSD 14.0-CURRENT, version de configuration `23.3` |
| ISO | `pfSense-CE-2.7.2-RELEASE-amd64.iso` — 874 672 128 octets, SHA-256 `441005f79ea0c155bc4b830a2b4207f8c0804cf7b075d2a6489c0a136cbc5d51` (archive gzip SHA-256 `883fb7bc64fe548442ed007911341dd34e178449f8156ad65f7381a02b7cd9e4`) |
| NIC WAN | `vtnet0`, MAC `52:54:00:15:10:01`, NIC user QEMU `10.0.2.0/24` → DHCP `10.0.2.15/24`, passerelle `10.0.2.2` |
| NIC LAN | `vtnet1`, MAC `52:54:00:15:10:02`, réseau QEMU `10.10.0.0/24` → statique `10.10.0.1/24` |
| NIC DMZ | `vtnet2`, MAC `52:54:00:15:10:03`, réseau QEMU `10.20.0.0/24` → statique `10.20.0.1/24` (interface `opt1`, description « DMZ ») |
| Redirections hôte | `127.0.0.1:8443 → 10.10.0.1:443` (WebGUI HTTPS), `127.0.0.1:8080 → 10.10.0.1:80`, `127.0.0.1:2222 → 10.10.0.1:22` (SSH) |
| Identité | Hôte `pfsense-lab.lab.lan`, fuseau `Europe/Paris`, DNS amont `1.1.1.1` et `9.9.9.9` |
| Console | VGA `std` 720×400, moniteur QEMU HMP (`lab/vms/pfsense-fw/monitor.sock`) |
| Accès | WebGUI `https://127.0.0.1:8443` (nginx, certificat auto-signé) ; SSH `admin@127.0.0.1:2222` (OpenSSH 9.4) |
| Secrets | Mot de passe admin aléatoire généré après installation, stocké hors dépôt (`/tmp/opencode/pfsense-admin.env`, mode 0600) — aucun secret publié |

## Architecture

![Architecture pfSense : VM QEMU/KVM à trois interfaces WAN, LAN et DMZ](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg). Détails des
interfaces et des règles : [`configs/interfaces-et-regles-pfsense.md`](configs/interfaces-et-regles-pfsense.md)
et extrait anonymisé [`configs/config-pfsense-extrait.xml`](configs/config-pfsense-extrait.xml).

```
                    Poste hôte : https://127.0.0.1:8443 · SSH 127.0.0.1:2222
                                        │ hostfwd (netdev user LAN 10.10.0.0/24)
                                        ▼
  WAN 10.0.2.0/24 ── vtnet0 ──┌─────────────────────────────┐── vtnet1 ── LAN 10.10.0.0/24
  NIC user QEMU               │  pfSense CE 2.7.2 (FreeBSD) │   pfSense 10.10.0.1/24
  DHCP 10.0.2.15/24           │  NAT sortant automatique    │   anti-lockout + allow LAN
  gw 10.0.2.2 → Internet      │  filtrage pf (100 règles)   │
                              └─────────────────────────────┘── vtnet2 ── DMZ 10.20.0.0/24
                                     pfSense 10.20.0.1/24 · aucune règle pass (deny)
```

- **WAN (`vtnet0`)** : interface QEMU de type `user` (`10.0.2.0/24`), adresse
  obtenue en DHCP (`10.0.2.15/24`), route par défaut vers `10.0.2.2`. Le
  pare-feu applique les règles par défaut de pfSense : blocage des réseaux
  privés (RFC 1918) et des bogons, aucune règle `pass` entrante utilisateur.
- **LAN (`vtnet1`)** : réseau `10.10.0.0/24`, adresse statique `10.10.0.1/24`.
  Le client QEMU (poste hôte) apparaît comme `10.10.0.2`. Règles : anti-lockout
  sur les ports 443, 80 et 22 vers l’adresse LAN, et « Default allow LAN to
  any rule » en IPv4 et IPv6.
- **DMZ (`vtnet2`, `opt1`)** : réseau `10.20.0.0/24`, adresse statique
  `10.20.0.1/24`, description renommée « DMZ ». Aucune règle `pass` n’y est
  définie : tout trafic initié depuis la DMZ est refusé par la règle de rejet
  par défaut.
- **NAT sortant** : mode automatique sur `vtnet0` (`10.0.2.15`) pour
  `10.10.0.0/24` et `10.20.0.0/24` (et `127.0.0.0/8`).

## Étapes clés

1. **Téléchargement et vérification de l’ISO** — `pfSense-CE-2.7.2-RELEASE-amd64.iso.gz`
   récupérée depuis `https://ftp.fagskolen.gjovik.no/pub/pfSense/` en
   12 fragments, assemblage, contrôle `gzip OK` et SHA-256 identiques à la
   valeur attendue ([`logs/00-telechargement-iso-pfsense.log`](logs/00-telechargement-iso-pfsense.log)).
2. **Préparation de la VM** — disque qcow2 de 20 Go créé, VM QEMU/KVM à
   3 NICs `virtio-net-pci` et disque SATA/AHCI lancée par
   [`scripts/01-demarrer-vm-pfsense.sh`](scripts/01-demarrer-vm-pfsense.sh)
   en mode `iso`.
3. **Installation console** — installeur pfSense en mode texte : Welcome →
   Install → Auto (ZFS) sur `ada0` → installation → éjection du CD →
   redémarrage ([`screenshots/01-installeur-bienvenue.png`](screenshots/01-installeur-bienvenue.png),
   [`02-installation-zfs.png`](screenshots/02-installation-zfs.png),
   [`03-installation-terminee.png`](screenshots/03-installation-terminee.png)).
4. **Affectation des interfaces** — au premier démarrage, `vtnet0` affectée à
   WAN, `vtnet1` à LAN et `vtnet2` à OPT1
   ([`screenshots/04-affectation-interfaces.png`](screenshots/04-affectation-interfaces.png)).
5. **Adressage console** — option 2 : LAN `10.10.0.1/24` et OPT1 `10.20.0.1/24`
   sans VLAN ; WAN conservée en DHCP
   ([`screenshots/06-configuration-opt1-dmz.png`](screenshots/06-configuration-opt1-dmz.png),
   [`07-interfaces-console.png`](screenshots/07-interfaces-console.png)).
6. **Assistant WebGUI** — connexion sur `https://127.0.0.1:8443`, nom
   `pfsense-lab`, domaine `lab.lan`, DNS `1.1.1.1`/`9.9.9.9`, fuseau
   `Europe/Paris`, WAN en DHCP, LAN `10.10.0.1/24`, remplacement du mot de
   passe admin par un secret aléatoire conservé hors dépôt, rechargement
   ([`screenshots/08-login-pfsense.png`](screenshots/08-login-pfsense.png),
   [`09-tableau-de-bord.png`](screenshots/09-tableau-de-bord.png)).
7. **Renommage OPT1 en DMZ** — modification de la description de l’interface
   `opt1` dans Interfaces, puis captures des pages d’assignation, d’état et
   des règles WAN/LAN/DMZ
   ([`10-affectation-interfaces-web.png`](screenshots/10-affectation-interfaces-web.png),
   [`11-statut-interfaces.png`](screenshots/11-statut-interfaces.png),
   [`12-regles-wan.png`](screenshots/12-regles-wan.png),
   [`13-regles-lan.png`](screenshots/13-regles-lan.png),
   [`14-regles-dmz.png`](screenshots/14-regles-dmz.png)).
8. **Durcissement et reprise d’accès** — SSH LAN activé, compte admin durci.
   Après redémarrage de l’hôte de lab (dossier temporaire vidé), le compte
   admin a été réinitialisé par la console (option 3) puis un nouveau secret
   aléatoire a été défini dans User Manager et conservé hors dépôt
   ([`logs/04-reprise-acces-admin.log`](logs/04-reprise-acces-admin.log)).
9. **Vérification** — [`scripts/02-verifier-pfsense.sh`](scripts/02-verifier-pfsense.sh)
   interroge la VM en SSH (`uname`, `ifconfig`, `netstat -rn`, `pfctl -sr`,
   `pfctl -sn`, `pfctl -si`, `ping`) et [`scripts/03-verifier-acces-web.sh`](scripts/03-verifier-acces-web.sh)
   contrôle les redirections, la bannière SSH et le code HTTP du WebGUI.
   L’extrait de configuration est produit sans secret par
   [`scripts/04-anonymiser-config-pfsense.py`](scripts/04-anonymiser-config-pfsense.py).

## Résultat prouvé

| Capture | Ce qu’elle montre |
|---|---|
| ![installeur](screenshots/01-installeur-bienvenue.png) | Écran de bienvenue de l’installeur pfSense CE 2.7.2 (menu Install / Rescue) |
| ![affectation console](screenshots/04-affectation-interfaces.png) | Affectation console : `vtnet0 → WAN`, `vtnet1 → LAN`, `vtnet2 → OPT1` |
| ![configuration DMZ](screenshots/06-configuration-opt1-dmz.png) | Configuration console de l’interface OPT1/DMZ en `10.20.0.1/24` |
| ![menu console](screenshots/07-interfaces-console.png) | Menu console pfSense : WAN `10.0.2.15/24` (DHCP), LAN `10.10.0.1/24`, DMZ `10.20.0.1/24` |
| ![connexion](screenshots/08-login-pfsense.png) | Page de connexion WebGUI servie en HTTPS sur `127.0.0.1:8443` |
| ![tableau de bord](screenshots/09-tableau-de-bord.png) | Tableau de bord pfSense 2.7.2 : interfaces WAN `10.0.2.15`, LAN `10.10.0.1`, DMZ `10.20.0.1`, version FreeBSD 14.0-CURRENT, 2 CPU |
| ![assignation web](screenshots/10-affectation-interfaces-web.png) | Interfaces › Interface Assignments : WAN `vtnet0`, LAN `vtnet1`, DMZ `vtnet2` |
| ![statut interfaces](screenshots/11-statut-interfaces.png) | Status › Interfaces : trois interfaces `up`, adresses, MAC et compteurs (capture 1440×1300) |
| ![règles WAN](screenshots/12-regles-wan.png) | Firewall › Rules › WAN : blocage réseaux privés et bogons, aucune règle pass entrante |
| ![règles LAN](screenshots/13-regles-lan.png) | Firewall › Rules › LAN : anti-lockout 443/80/22 et « Default allow LAN to any » IPv4/IPv6 |
| ![règles DMZ](screenshots/14-regles-dmz.png) | Firewall › Rules › DMZ : aucune règle pass (« All incoming connections on this interface will be blocked ») |

Valeurs mesurées ([`logs/02-verification-interfaces-pfctl.log`](logs/02-verification-interfaces-pfctl.log),
[`logs/03-verification-acces-web.log`](logs/03-verification-acces-web.log)) :

| Élément | Valeur mesurée |
|---|---|
| Système | pfSense CE 2.7.2-RELEASE (amd64), FreeBSD 14.0-CURRENT, hôte `pfsense-lab.lab.lan` |
| `vtnet0` (WAN) | `UP`, `10.0.2.15/24`, MAC `52:54:00:15:10:01`, description `WAN` |
| `vtnet1` (LAN) | `UP`, `10.10.0.1/24`, MAC `52:54:00:15:10:02`, description `LAN` |
| `vtnet2` (DMZ) | `UP`, `10.20.0.1/24`, MAC `52:54:00:15:10:03`, description `DMZ` |
| Routage | `default → 10.0.2.2` via `vtnet0` (UGS) ; `10.10.0.0/24` et `10.20.0.0/24` connectées |
| Filtrage | 100 règles chargées ; `Default deny` IPv4/IPv6 ; WAN bloque RFC 1918 et bogons ; LAN allow IPv4/IPv6 + anti-lockout ; DMZ sans règle `pass` |
| NAT | mode automatique sur `vtnet0` : `10.10.0.0/24 → 10.0.2.15` et `10.20.0.0/24 → 10.0.2.15` |
| Connectivité WAN | `ping 10.0.2.2` : 2/2, 0 % de perte ; `ping 1.1.1.1` : 3/3, 0 % de perte |
| WebGUI | `https://127.0.0.1:8443` → HTTP 200, titre `pfSense - Login`, serveur `nginx` |
| SSH | `127.0.0.1:2222` → bannière `SSH-2.0-OpenSSH_9.4`, shell root vérifié |
| Redirections | `127.0.0.1:8080`, `8443`, `2222` en écoute (hostfwd QEMU vers `10.10.0.1`) |

Journaux bruts (horodatés, publiés tels quels) :

- [`logs/00-telechargement-iso-pfsense.log`](logs/00-telechargement-iso-pfsense.log)
  — téléchargement, assemblage, `gzip OK`, SHA-256 de l’ISO.
- [`logs/01-installation-et-configuration-pfsense.log`](logs/01-installation-et-configuration-pfsense.log)
  — déroulé complet de l’installation ZFS, de l’affectation des interfaces et de l’assistant WebGUI.
- [`logs/02-verification-interfaces-pfctl.log`](logs/02-verification-interfaces-pfctl.log)
  — sorties SSH : système, `ifconfig`, routes, `pfctl -sr`, `pfctl -sn`, `pfctl -si`, pings WAN.
- [`logs/03-verification-acces-web.log`](logs/03-verification-acces-web.log)
  — ports en écoute, bannière SSH, WebGUI HTTPS et redirection HTTP.
- [`logs/04-reprise-acces-admin.log`](logs/04-reprise-acces-admin.log)
  — redémarrage de la VM, réinitialisation console du compte admin et nouveau secret hors dépôt.

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| L’installeur ZFS affichait « 0 disks » avec `-drive if=virtio` | Le contrôleur virtio-blk n’exposait pas le disque à l’installeur pfSense | Disque branché en SATA/AHCI (`-device ahci` + `-device ide-hd`), vu comme `ada0` |
| Téléchargement de l’installateur Netgate v1.2-RELEASE abandonné (VM disparue, débit très lent) | Image trop lente à récupérer et instable | ISO complète pfSense CE 2.7.2 récupérée en 12 fragments parallèles, `gzip OK` et SHA-256 vérifiés |
| `bin/lab.py start` refusait de démarrer la VM (`Parameter 'server' expects 'on' or 'off'`) | Moniteur QEMU écrit `server,nowait`, syntaxe refusée, socket obsolète laissé sur disque | Lancement manuel avec `server=on,wait=off` et suppression du socket avant démarrage, consigné dans `scripts/01-demarrer-vm-pfsense.sh` |
| `pkill -f "name pfsense-fw"` tuait le shell de commande lui-même | Le motif correspondait aussi à la ligne de commande du shell | Arrêt par PID via `lab/vms/pfsense-fw/qemu.pid` |
| Le nom d’interface OPT1 restait « OPT1 » dans l’interface web | La description n’avait pas été modifiée après l’assistant | Description de `opt1` passée à « DMZ » dans Interfaces, puis vérifiée sur le tableau de bord et la page des règles |
| Captures console limitées au mode texte VGA 80×25 (720×400) | Résolution native de la console VGA | Captures console conservées telles quelles ; l’interface web est capturée en 1440×900 ou 1440×1300 |
| Après redémarrage de l’hôte de lab, `/tmp/opencode` vidé et mot de passe admin perdu | Le fichier de secret était dans un dossier temporaire | Réinitialisation du compte par la console (option 3), connexion WebGUI, nouveau secret aléatoire dans User Manager et stockage hors dépôt en mode 0600 |
| La redirection HTTP `127.0.0.1:8080` renvoie une redirection HTTPS | Comportement normal du WebGUI pfSense | Vérifié (`HTTP 301`), l’administration se fait sur `https://127.0.0.1:8443` |

## Durée et publication

- Déroulé : téléchargement et vérification de l’ISO, préparation de la VM et
  du disque SATA, installation ZFS sur la console, affectation et adressage des
  interfaces WAN/LAN/DMZ, assistant WebGUI, renommage OPT1 en DMZ, durcissement
  du compte admin, vérifications SSH/pfctl/ping/WebGUI, captures, schéma,
  configuration anonymisée, README et audit.
- Date de publication : 14 septembre 2026.
- Auteur : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- Suite possible : créer une machine de test en DMZ et une règle de
  publication de service (NAT + règle WAN), ajouter des règles de filtrage
  inter-zones, activer le DHCP/DNS résolveur sur la LAN, puis déployer des
  règles pfSense reproductibles (Ansible/pfSense API) et envisager une paire
  HA CARP.
