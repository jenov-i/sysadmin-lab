# pfSense — interfaces, adressage et DHCP (d'après les chapitres 1.2.4 et 1.3.4)

| Interface virtuelle | Rôle pfSense | Réseau | Adresse pfSense | DHCP |
|---|---|---|---|---|
| `em0` | WAN (bridged) | Internet / box | DHCP | — |
| `em1` | LAN_EMPLOYES | `192.168.10.0/24` | `192.168.10.1/24` | `192.168.10.100` – `192.168.10.200` |
| `em2` | LAN_INVITES | `192.168.20.0/24` | `192.168.20.1/24` | `192.168.20.100` – `192.168.20.200` |

## Écart relevé dans le mémoire
Le tableau 5 (p. 29) indique `192.168.20.2/24` pour `LAN_INVITES`, tandis que
la configuration console (p. 30) et le reste du texte utilisent `192.168.20.1`.
La valeur retenue dans cette fiche est `192.168.20.1/24` ; l'écart est documenté
dans le README et le rapport d'audit.

## Serveurs du réseau LAN_EMPLOYES
- `ldap-srv` (OpenLDAP) : `192.168.10.10/24`
- `radius-srv` (FreeRADIUS) : `192.168.10.20/24`
- Passerelle/DNS : `192.168.10.1` (pfSense), résolveur `8.8.8.8` / `8.8.4.4`
