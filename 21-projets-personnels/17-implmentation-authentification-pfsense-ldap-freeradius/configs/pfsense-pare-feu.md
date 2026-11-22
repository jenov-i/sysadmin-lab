# pfSense — règles de pare-feu (d'après figure 21 et texte p. 42-43)

## Interface LAN_EMPLOYES (192.168.10.0/24)

| # | Action | Protocole | Source | Port source | Destination | Port destination | Description |
|---|---|---|---|---|---|---|---|
| 1 | Pass | IPv4 UDP | LAN_EMPLOYES net | * | 192.168.10.20 | 1812 | FreeRADIUS (authentification) |
| 2 | Pass | IPv4 UDP | LAN_EMPLOYES net | * | 192.168.10.20 | 1813 | FreeRADIUS (accounting) |
| 3 | Pass | IPv4 TCP | LAN_EMPLOYES net | * | 192.168.10.20 | 1812 | FreeRADIUS (secours TCP) |
| 4 | Pass | IPv4 TCP | LAN_EMPLOYES net | * | 192.168.10.20 | 1813 | FreeRADIUS (secours TCP) |
| 5 | Pass | IPv4 | LAN_EMPLOYES net | * | * | * | Défaut LAN — accès géré par le Captive Portal |

La capture 15 (figure 21 du mémoire) montre deux règles `Pass IPv4 UDP` vers
`192.168.10.20` ports `1812 - 1813`, une règle de blocage/refus d'IPv6 et une
règle par défaut `Default allow LAN to any rule`. Le portail captif gère la
redirection HTTP vers la page de connexion avant d'autoriser l'accès Internet.

## Interface LAN_INVITES (192.168.20.0/24)

| # | Action | Protocole | Source | Destination | Port | Description |
|---|---|---|---|---|---|---|
| 1 | Pass | IPv4 | LAN_INVITES net | * | * | Allow Internet (accès direct, sans portail captif) |

## NAT et DNS
- NAT sortant : `Automatic outbound NAT rule generation` (mode par défaut).
- Résolveur DNS : `DNS Resolver` par défaut, ou `DNS Forwarder` vers `8.8.8.8`.
