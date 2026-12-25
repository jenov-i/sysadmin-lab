# pfSense — serveur d'authentification et portail captif
# D'après les figures 22 à 25 et le texte p. 43-45 du mémoire.

## 1. Serveur d'authentification (System > User Manager > Authentication Servers)

| Paramètre | Valeur |
|---|---|
| Descriptive name | `FreeRADIUS-LDAP` |
| Type | `RADIUS` |
| Hostname or IP | `192.168.10.20` |
| Authentication port | `1812` |
| Accounting port | `1813` |
| RADIUS protocol | `PAP` |
| Shared secret | `${RADIUS_CLIENT_SECRET}` (identique à `clients.conf`, jamais publié) |

## 2. Zone du portail captif (Services > Captive Portal)

| Paramètre | Valeur |
|---|---|
| Zone | `WIFI_EMPLOYES` |
| Interfaces | `LAN_EMPLOYES` |
| Méthode d'authentification | `Use an authentication backend` |
| Serveur lié | `FreeRADIUS-LDAP` |
| Authentication | `Use RADIUS Authentication` (coché) |
| Accounting | Optionnel (suivi des connexions) |
| Description | `LAN_EMPLOYES` |

## 3. Vérification côté pfSense
Diagnostics > Authentication : sélectionner `FreeRADIUS-LDAP`, tester un
compte LDAP valide et vérifier la réponse `Authentication Successful`.
Un compte invalide doit être rejeté.
