# pfSense 04-151 — maquette d'interfaces WAN, LAN et DMZ

Extrait de [`config-pfsense-extrait.xml`](config-pfsense-extrait.xml) et de la
session réelle (voir `logs/` et `screenshots/`).

## VM QEMU/KVM

| Élément | Valeur |
|---|---|
| Système | pfSense CE 2.7.2-RELEASE (amd64), FreeBSD 14.0-CURRENT, version de config 23.3 |
| Ressources | 2 vCPU (`-enable-kvm -cpu host`), 2048 Mio de RAM, disque qcow2 20 Go |
| Disque | SATA/AHCI (`-device ahci` + `-device ide-hd,drive=disk0,bus=ahci.0`), vu comme `ada0` |
| Console | VGA std 720×400, moniteur HMP Unix `lab/vms/pfsense-fw/monitor.sock` |
| Identité | `pfsense-lab.lab.lan`, fuseau `Europe/Paris`, DNS amont `1.1.1.1` et `9.9.9.9` |

## NICs et adressage

| Interface pfSense | Périphérique | MAC | Réseau QEMU | Adresse configurée | Rôle |
|---|---|---|---|---|---|
| WAN | `vtnet0` | `52:54:00:15:10:01` | `user` — `10.0.2.0/24` | DHCP → `10.0.2.15/24`, passerelle `10.0.2.2`, DNS `10.0.2.3` | Sortie Internet (NIC user QEMU) |
| LAN | `vtnet1` | `52:54:00:15:10:02` | `user` — `10.10.0.0/24` | Statique `10.10.0.1/24` | Administration (WebGUI + SSH) |
| OPT1 / DMZ | `vtnet2` | `52:54:00:15:10:03` | `user` — `10.20.0.0/24` | Statique `10.20.0.1/24` | Zone démilitarisée isolée |

Redirections `hostfwd` côté hôte : `127.0.0.1:8443 → 10.10.0.1:443`,
`127.0.0.1:8080 → 10.10.0.1:80`, `127.0.0.1:2222 → 10.10.0.1:22`.
Le client QEMU côté LAN apparaît dans pfSense comme `10.10.0.2`.

## Filtrage et NAT (état par défaut après assistant)

| Interface | Règles actives | Effet |
|---|---|---|
| WAN (`vtnet0`) | Aucune règle `pass` utilisateur ; blocage des réseaux privés (RFC 1918) et des bogons ; autorisation DHCP/DHCPv6 entrante et sortante | Tout le trafic entrant non demandé est bloqué par la règle de rejet par défaut |
| LAN (`vtnet1`) | Anti-lockout (HTTPS 443, HTTP 80, SSH 22 vers l'adresse LAN) + « Default allow LAN to any rule » IPv4 et IPv6 | Le LAN administre le pare-feu et sort librement |
| DMZ (`opt1`, `vtnet2`) | Aucune règle `pass` | Toute initiation depuis la DMZ est refusée par défaut (isolement) |

NAT sortant : mode automatique sur `vtnet0` (`10.0.2.15`) pour `10.10.0.0/24`
et `10.20.0.0/24` (plus `127.0.0.0/8`). Routage : passerelle par défaut
`10.0.2.2` via `vtnet0`, routes connectées pour `10.10.0.0/24` et `10.20.0.0/24`.
