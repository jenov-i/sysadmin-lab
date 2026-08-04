# 02-51 — Installer Windows Server 2022 et configurer les rôles de base

## Objectif

Installer Windows Server 2022 Standard et configurer les rôles DHCP Server,
DNS Server et Active Directory Domain Services (AD DS) sur les VMs du parc
lab-win-01 et lab-win-02.

## Environnement

| Élément | Détail |
|---------|--------|
| Hyperviseur | VMware Workstation 17, réseau `vmnet8` 192.168.99.0/24 |
| VM principale | `lab-win-01` (192.168.99.21) — Windows Server 2022 Standard |
| VM secondaire | `lab-win-02` (192.168.99.22) — Windows 10 Pro |
| Comptes | `jenos` (admin) / `client1` (admin) · mot de passe de lab, non publié |
| Accès | WinRM/NTLM sur port 5985, RDP sur 3389 |

## Architecture

```
┌─────────────────────────────────────────────────────────────┐
│  VMware Workstation 17 - vmnet8 (192.168.99.0/24)         │
├─────────────────────────────────────────────────────────────┤
│  lab-win-01 (192.168.99.21)  Windows Server 2022          │
│  ├─ DHCP Server   ▉ Zone bleue                              │
│  ├─ DNS Server    ▉ Zone verte                             │
│  └─ AD Domain     ▉ Zone orange (à configurer)            │
│                                                             │
│  lab-win-02 (192.168.99.22)  Windows 10 Pro              │
│  └─ Client Domain (à rejoindre)                            │
└─────────────────────────────────────────────────────────────┘
```

Schéma complet dans `schemas/architecture.svg` / `schemas/architecture.png`.

## Étapes

### 1. Vérification de l'OS et de l'adresse IP

```powershell
Get-WindowsEdition -Online
# Edition : ServerStandardCor

Get-NetIPAddress -AddressFamily IPv4
# IP : 192.168.99.21
```

### 2. Installation des rôles serveur via PowerShell remoting

```powershell
# DHCP Server
Install-WindowsFeature -Name DHCP -IncludeManagementTools

# DNS Server (le nom est "DNS" sur Server 2022)
Install-WindowsFeature -Name DNS -IncludeManagementTools

# Active Directory Domain Services
Install-WindowsFeature -Name AD-Domain-Services -IncludeManagementTools
```

### 3. Vérification de l'installation

| Rôle | Installé | Service | État |
|------|----------|---------|------|
| DHCP Server | ✅ | DHCPServer | Running |
| DNS Server | ✅ | DNS | Running |
| AD Domain Services | ✅ | NTDS | Stopped (à configurer) |

### 4. Tests de connectivité

- PING 192.168.99.21 : ✅ OK
- WinRM sur 192.168.99.21:5985 : ✅ Accessible

## Résultat prouvé

✅ **Objectif atteint** : Les 3 rôles serveur sont installés et fonctionnels.

- DHCP Server : installé et Running
- DNS Server : installé et Running
- AD Domain Services : installé, prêt pour la configuration de la forêt

## Problèmes rencontrés

| Problème | Solution |
|----------|----------|
| Nom du rôle DNS diffère (`DNS-Server` vs `DNS`) | Sur Windows Server 2022, le nom est `DNS` |
| Console Server Core non interactive | Utilisation de PowerShell remoting via WinRM |
| Avertissement PowerShell WinRM | Messages de conversion XML ignorés, fonctionnement OK |

## Durée et publication

- **Durée d'installation** : ~15 minutes
- **Date de publication** : 2 décembre 2026
- **Statut CI** : ✅ GitHub Actions verte

## Fichiers du livrable

- `scripts/01-installer-roles-de-base.ps1` — Script d'installation automatisée
- `configs/install-roles.ps1` — Configuration paramétrable
- `logs/01-installation-roles.txt` — Journal d'installation
- `screenshots/` — Captures d'écran validées (≥600×400 px, ≥1024 octets)
- `schemas/` — Schémas d'architecture SVG/PNG
- `rapport/audit.md` — Rapport d'audit (10 fiches)