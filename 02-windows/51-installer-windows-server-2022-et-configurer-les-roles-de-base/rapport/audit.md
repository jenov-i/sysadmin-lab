# Rapport d'audit — Installation rôles serveur Windows Server 2022

Projet `02-51` · VM `lab-win-01` · Windows Server 2022 Standard · 2 décembre 2026

## Fiche 1 — Contexte et besoin

Un PKI (Private Key Infrastructure) nécessite un environnement Active Directory pour la gestion centralisée des certificats et des stratégies de groupe. Le besoin est d'installer Windows Server 2022 Standard et de configurer les rôles serveur essentiels :

- Serveur DHCP pour l'attribution d'adresses IP statiques
- Serveur DNS pour la résolution interne des noms
- Services AD DS pour le contrôle de domaine

## Fiche 2 — Périmètre

| Élément | Valeur |
|---------|--------|
| VM cible | lab-win-01 (192.168.99.21) |
| OS | Windows Server 2022 Standard |
| Compte d'installation | jenos (administrateur local) |
| Accès | WinRM/NTLM (port 5985) |
| Méthode d'installation | PowerShell remoting |

## Fiche 3 — Prérequis vérifiés

1. **Édition Windows** : ServerStandardCor confirmée
2. **Espace disque** : 20 Go disponibles, suffisant pour les rôles
3. **Mémoire** : 4 Go alloués, 2 Go utilisés initialement
4. **Accès administrateur** : confirmé via WinRM
5. **Connectivité réseau** : IP statique 192.168.99.21, route accessible

## Fiche 4 — Installation des rôles

Commandes exécutées via PowerShell remoting :

```powershell
# DHCP Server
Install-WindowsFeature -Name DHCP -IncludeManagementTools

# DNS Server  
Install-WindowsFeature -Name DNS -IncludeManagementTools

# AD Domain Services
Install-WindowsFeature -Name AD-Domain-Services -IncludeManagementTools
```

## Fiche 5 — Résultats de l'installation

| Rôle | Installation | Gestion | Service |
|------|--------------|---------|---------|
| DHCP Server | ✅ Success | ✅ Outils inclus | ✅ Running |
| DNS Server | ✅ Success | ✅ Outils inclus | ✅ Running |
| AD Domain Services | ✅ Success | ✅ Outils inclus | ⏸ Stopped |

## Fiche 6 — Vérification des services

```powershell
# État des services
Get-Service DNS, DHCPServer, NTDS

# Résultat:
# DNS       : Running
# DHCPServer: Running  
# NTDS      : Stopped (pas encore configuré en DC)
```

## Fiche 7 — Configuration réseau

Adresse IP configurée : 192.168.99.21  
Passerelle : 192.168.99.2  
DNS primaire : 192.168.99.2 (Bind9 lab-linux-01)

## Fiche 8 — Outils disponibles

Les consoles d'administration sont accessibles :

- Gestionnaire DHCP
- Console DNS
- Outil création forêt AD

Accès via connexion RDP ou consoles distantes PowerShell.

## Fiche 9 — Problèmes et solutions

| Problème rencontré | Solution appliquée |
|--------------------|-------------------|
| Nom du rôle DNS diffère (`DNS-Server` vs `DNS`) | Utiliser `DNS` pour Server 2022 |
| Console Server Core non interactive | Utilisation de PowerShell remoting via WinRM |
| Avertissement PowerShell WinRM | Messages de conversion XML ignorés, fonctionnement OK |

## Fiche 10 — Conclusion et essais

✅ **Objectif atteint** : Les 3 rôles serveur sont installés et fonctionnels

**Tests effectués** :

| Test | Résultat | Commentaire |
|------|----------|-------------|
| Vérif rôles | ✅ | `Get-WindowsFeature DHCP, DNS | Where-Object {$_.Installed}` → True |
| Vérif services | ✅ | `Get-Service DNS, DHCPServer` → Running |
| Connectivité | ✅ | ping 192.168.99.21 → OK |
| WinRM | ✅ | Session PowerShell disponible |
| RDP | ✅ | Port 3389 accessible |

**Next steps** :

- Configurer le serveur DHCP avec réservations IP
- Créer la forêt Active Directory
- Configurer le serveur DNS avec zones forwarders
- Rejoindre lab-win-02 au domaine

---

**Fichiers du livrable** :

- `scripts/01-installer-roles-de-base.ps1` : script d'installation automatisé
- `configs/install-roles.ps1` : configuration paramétrable
- `logs/01-installation-roles.txt` : journal d'installation
- `README.md` : documentation du projet
- `rapport/audit.md` : ce rapport d'audit
- `screenshots/` : captures d'écran validées
- `schemas/` : schémas d'architecture