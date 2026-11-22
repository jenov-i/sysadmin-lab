# Points d'accès D-Link DWL-2600AP — SSID (d'après p. 40-41)

| SSID | Index | Sécurité | Rattachement | Usage |
|---|---|---|---|---|
| `WIFI_EMPLOYES` | 1 | Open System (sans clé) | `192.168.10.0/24` (LAN_EMPLOYES) | Redirection vers le portail captif pfSense + authentification RADIUS/LDAP |
| `WIFI_INVITES` | 2 | WPA2-PSK | `192.168.20.0/24` (LAN_INVITES) | Accès Internet direct avec mot de passe partagé |

## Interface d'administration de l'AP
- Adresse par défaut : `10.90.90.91`
- Compte par défaut constructeur : `admin` / `admin` (à changer immédiatement)
- Menu : `Wireless > Basic Settings > SSID Settings`
- La clé WPA2-PSK de `WIFI_INVITES` n'est pas publiée : utiliser une phrase
  longue aléatoire, différente de l'exemple du mémoire.

## Ordre de mise en service
1. Créer les deux SSID et désactiver celui par défaut.
2. Associer `WIFI_EMPLOYES` au réseau `LAN_EMPLOYES` et `WIFI_INVITES` à
   `LAN_INVITES`.
3. Redémarrer l'AP pour appliquer les paramètres.
4. Vérifier qu'un client du SSID employés obtient une IP en `192.168.10.x`
   puis est redirigé vers le portail captif.
5. Vérifier qu'un client du SSID invités obtient une IP en `192.168.20.x`
   puis accède directement à Internet.
