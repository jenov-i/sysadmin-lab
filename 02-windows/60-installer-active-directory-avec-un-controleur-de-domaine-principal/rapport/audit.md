# Rapport d'audit — Installer Active Directory avec un contrôleur de domaine principal

Projet `02-60` · parc VMware `lab-win-01` (.21), `lab-win-02` (.22),
`lab-linux-01` à `04` (.11–.14) · 20 décembre 2026

## Fiche 1 — Contexte et besoin

`lab-win-01` disposait du rôle AD DS installé mais n'était encore qu'un serveur
membre d'un groupe de travail (`WORKGROUP`) ; `lab-win-02` était un poste
Windows 10 isolé et les quatre postes Linux géraient uniquement des comptes
locaux. Le besoin est de doter le laboratoire d'une **identité d'entreprise
centralisée** : une forêt Active Directory avec DNS intégré, des OU, groupes,
comptes et politiques de mots de passe, une autorité de certification interne
délivrant ses certificats automatiquement, des GPO de durcissement et d'audit
réellement appliquées, puis la jonction des postes Windows et Linux et la
preuve d'un contrôle d'accès effectif (SSH Linux limité à un groupe AD).

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Contrôleur de domaine | `lab-win-01` — 192.168.99.21, Windows Server 2022 Standard (Core), 1er DC |
| Poste client Windows | `lab-win-02` — 192.168.99.22, Windows 10 Pro 22H2 |
| Postes Linux | `lab-linux-01` .11, `lab-linux-02` .12, `lab-linux-03` .13, `lab-linux-04` .14 — Ubuntu 22.04.5 LTS |
| Administration | 192.168.99.1 : WinRM/NTLM vers Windows, SSH clé `ed25519` compte `test` + `sudo` vers Linux |
| Domaine / forêt | `entreprise.lab`, NetBIOS `ENTREPRISE`, modes `Windows2016Forest` et `Windows2016Domain` |
| Rôles sur le DC | AD DS, DNS Server intégré, AD CS (`Adcs-Cert-Authority`) |
| DNS | Zone directe `entreprise.lab`, zone inverse `99.168.192.in-addr.arpa`, redirecteurs `192.168.99.2`, `1.1.1.1` |
| PKI | CA racine `Entreprise-Lab-Root-CA` (RSA 4096, SHA-256, 10 ans) |
| Intégration Linux | `realmd` 0.17.0, `SSSD` 2.6.3, `adcli` 0.9.1, `krb5-user` 1.19.2, `oddjob` |
| GPO maison | `GPO-PKI-AutoEnrollment`, `GPO-Durcissement-Windows`, `GPO-Audit-Avance` |
| Hors périmètre | Second DC et réplication, Wi-Fi 802.1X/RADIUS, serveur web PKI, SIEM, Azure AD Connect |
| Secrets | Mots de passe AD générés dans `/tmp/opencode/lab-secrets.json` (hors dépôt) ; clé privée CA jamais exportée |

## Fiche 3 — Prérequis vérifiés

Relevés du 20/12/2026 avant promotion :

1. `lab-win-01` est en `WORKGROUP`, résout son propre nom, le rôle AD DS est
   déjà installé (projet 02-51) et WinRM/NTLM répond sur 5985.
2. `lab-win-02` est en `WORKGROUP`, compte local `client1` administrateur avec
   ouverture de session automatique, DNS initial `192.168.99.2`/`1.1.1.1`.
3. Les quatre Linux répondent en SSH par clé depuis `.1`, disposent de `sudo`
   non interactif et utilisent initialement les résolveurs `.2` et `1.1.1.1`.
4. La messagerie réseau `192.168.99.0/24` est opérationnelle entre toutes les
   VM ; les ports du DC (53, 88, 135, 389, 445, 464, 636, 3268, 3269) ne sont
   pas filtrés sur le segment.
5. Les rôles AD CS et les modèles de certificats ne sont pas configurés ;
   aucun certificat d'entreprise n'existe avant l'installation.
6. L'horloge des VM est cohérente (Kerberos tolère 5 minutes d'écart) et le
   temps système des Linux est en UTC, les journaux d'hôte en UTC+1.
7. Les résolveurs existants (Bind9 sur `.11` pour `m1.lab`, dnsmasq sur `.12`
   pour `lab.test`) restent actifs mais ne sont pas autoritaires pour
   `entreprise.lab`.

## Fiche 4 — Architecture et flux

```
                         192.168.99.0/24 (vmnet8)
   ┌──────────────────────────┐        ┌───────────────────────────────┐
   │ lab-win-01  .21          │        │ lab-win-02  .22               │
   │ DC principal             │        │ Windows 10 Pro 22H2           │
   │ Windows Server 2022 Core │        │ OU=Windows,OU=Postes          │
   │                          │        │                               │
   │ AD DS · DNS · AD CS      │◄──53───┤ DNS client = .21              │
   │ Entreprise-Lab-Root-CA   │◄──88───┤ Kerberos (TGT/TGS)            │
   │                          │◄─389/636┤ LDAP / LDAPS                  │
   │ SYSVOL / GPO  ───────────┼──445──►│ 4 GPO appliquées              │
   │ CA : Machine auto-enroll ┼───────►│ certificat ordinateur émis    │
   └────────────▲─────────────┘        └───────────────────────────────┘
                │ 53 / 88 / 389 / 636
                │ (SYSVOL/GPO, Kerberos, LDAPS)
   ┌────────────┴─────────────────────────────────────────────────────┐
   │ lab-linux-01..04  .11 .12 .13 .14 — Ubuntu 22.04.5               │
   │ realmd + SSSD + adcli · keytab LAB-LINUX-0x$ · CA dans le magasin│
   │ LDAPS 636 vérifié (Verify return code: 0) · SSH = GG_LINUX_SSH   │
   └──────────────────────────────────────────────────────────────────┘
```

- Le DC est l'unique source d'identité ; son DNS intégré localise le DC via
  les SRV `_ldap._tcp.dc._msdcs.entreprise.lab` et résout les six machines.
- Les clients Windows tirent GPO et certificats automatiquement (SMB/SYSVOL,
  RPC, service de certificats) et s'authentifient en Kerberos/LDAP.
- Les Linux utilisent Kerberos pour l'obtention de TGT (`kinit`), LDAP/LDAPS
  via SSSD pour les identités, et une règle PAM `simple` pour n'admettre que
  les membres de `GG_LINUX_SSH@entreprise.lab`.
- Le trafic d'administration reste hors du domaine : WinRM/NTLM sur `.21`/`.22`
  et SSH par clé `test` sur les Linux.

## Fiche 5 — Annuaire, DNS et politiques

**Arborescence** : 12 OU listées par la vérification finale, dont
`OU=Entreprise,DC=entreprise,DC=lab` et `OU=Domain Controllers` ; sous
`Entreprise` : `Direction`, `Finance`, `Groupes`, `Informatique` (avec
`Admins`), `Postes` (`Windows`, `Linux`), `Serveurs`, `Services`. La corbeille
AD est activée.

**Groupes et comptes** :

| Groupe | Membres | Rôle |
|---|---|---|
| `GG_ADMINS_IT` | `alice.martin` | Administration IT, cible de `PSO-Admins` |
| `GG_FINANCE` | `bruno.kone` | Métier Finance |
| `GG_LINUX_SSH` | `chloe.diallo` | Seul groupe autorisé à ouvrir une session SSH Linux |
| `GG_UTILISATEURS` | `bruno.kone`, `chloe.diallo` | Groupe utilisateurs standard |

Comptes nommés : `alice.martin` (`OU=Admins`, membre de `GG_ADMINS_IT` et
`Admins du domaine`), `chloe.diallo` (`OU=Informatique`), `bruno.kone`
(`OU=Finance`), `svc-sauvegarde` (`OU=Services`). S'y ajoutent les comptes par
défaut du domaine (`Administrateur`, `Invité`, `krbtgt`, `jenos`).

**Politiques de mots de passe** :

- Domaine : 12 caractères minimum, historique 10, verrouillage après 5 essais
  pendant 15 minutes.
- `PSO-Admins` : 16 caractères minimum, historique 24, verrouillage 5 essais /
  30 minutes, précédence 10, appliquée à `GG_ADMINS_IT`.

**DNS** : zone directe `entreprise.lab` (SOA + NS, A/PTR pour `.11` à `.14`,
`.21`, `.22`, alias `dc01`, SRV Kerberos/LDAP), zone inverse
`99.168.192.in-addr.arpa`. Les redirecteurs sont `192.168.99.2` et `1.1.1.1`.
Les quatre Linux basculent leur `netplan` vers `192.168.99.21` avec
`search: [entreprise.lab]` (sauvegarde `01-lab.yaml.avant-ad`).

## Fiche 6 — PKI d'entreprise et LDAPS

- Rôle `Adcs-Cert-Authority` installé le 20/12/2026 ; service `CertSvc`
  `Running` / `Automatic`.
- CA racine : `CN=Entreprise-Lab-Root-CA, DC=entreprise, DC=lab`, clé RSA 4096,
  signature SHA-256, validité 10 ans (20/12/2026 → 20/12/2036), auto-signée.
  Empreinte AD (SHA-1) `171EB38F60F40F2369DEEA9B899F297ABEB86922` ; empreinte
  SHA-256 `AE:6A:5B:E9:A9:1D:CF:A9:1B:E7:1B:4D:6D:EB:76:70:72:8F:D6:7D:97:EB:EB:54:C2:3C:58:6E:5A:44:EC:69`.
  La racine est publiée dans AD (NTAuth/AIA), dans le magasin `Root` du DC et
  dans le magasin système des quatre Linux.
- Export public uniquement : `configs/entreprise-lab-root-ca.cer` (DER,
  1411 octets) et `configs/entreprise-lab-root-ca.crt` (PEM, 1968 octets) ; la
  clé privée reste sur `lab-win-01` (`C:\Windows\System32\CertSrv\CertEnroll`).
- Modèle `Machine` publié par la CA ; ACE `AutoEnroll`
  (`a05b8cc2-17bc-4802-a710-e7c15ab866a2`) accordée au groupe `Ordinateurs du
  domaine` (SID `S-1-5-21-95183928-2891628920-929137176-515`). La GPO
  `GPO-PKI-AutoEnrollment` active `AutoEnrollment` (`AEPolicy=7`).
- Certificats ordinateur émis (EKU client + serveur, 1 an) :

| Machine | Sujet | Empreinte SHA-1 | Validité |
|---|---|---|---|
| `lab-win-01` | `CN=lab-win-01.entreprise.lab` | `70B96A96E5BA453E15FC40F3120FB63B6CD34AA2` | 20/12/2026 → 20/12/2027 |
| `lab-win-02` | `CN=lab-win-02.entreprise.lab` | `3DBE79AA2239DFC63F683F6F158979981ED59AEF` | 20/12/2026 → 20/12/2027 |
| `lab-win-02` | `CN=lab-win-02.entreprise.lab` | `216E878B1A0722D010F44186E246435E29D4F599` | 20/12/2026 → 20/12/2027 |

Le client a déclenché l'enrôlement deux fois (deux certificats successifs aux
empreintes différentes, même sujet et même EKU) ; ce doublon est sans effet
fonctionnel et documenté comme résidu de test.

- LDAPS : le DC écoute sur 636 (et 3269 pour le catalogue global). Depuis
  chaque Linux, `openssl s_client -connect 192.168.99.21:636` valide la chaîne
  avec le magasin système : `subject=CN=lab-win-01.entreprise.lab`,
  `issuer=CN=Entreprise-Lab-Root-CA`, TLS 1.2
  (`ECDHE-RSA-AES256-GCM-SHA384`), `Verify return code: 0 (ok)`.

## Fiche 7 — GPO : durcissement et audit

| GPO | Liens | Version | Contenu principal |
|---|---|---|---|
| `GPO-PKI-AutoEnrollment` | domaine | 2.2 | `AutoEnrollment` : `Enabled=1`, `AEPolicy=7` |
| `GPO-Durcissement-Windows` | domaine | 84.84 | ScriptBlock Logging 4104, Module Logging, Defender temps réel + PUA, pare-feu domaine, LLMNR off, verrouillage 900 s, RDP NLA |
| `GPO-Audit-Avance` | domaine + `OU=Domain Controllers` | 7.7 | 16 sous-catégories d'audit avancé via `audit.csv` (1546 octets) et CSE Audit |

- `GPO-Audit-Avance` : `gPCMachineExtensionNames` contient
  `[{35378EAC-683F-11D2-A89A-00C04FBBCFA2}{D02B1F72-3407-48AE-BA88-E8213C6761F1}][{F3CCC681-B74C-4060-9F26-CD84525DCA2A}{0F3F3735-573D-9804-99E4-AB2A69BA5FD4}]`
  et `versionNumber=7` ; `audit.csv` est présent dans SYSVOL et copié dans
  `C:\Windows\security\audit\audit.csv`.
- Les 16 sous-catégories effectives (`auditpol /get /category:*`) sont :
  Extension système de sécurité, Intégrité du système, Modification de l'état
  de la sécurité, Ouvrir la session, Fermer la session, Verrouillage du
  compte, Ouverture de session spéciale, Création du processus, Modification
  de la stratégie d'audit, Modification de la stratégie d'authentification,
  Gestion des groupes de sécurité, Gestion des comptes d'utilisateur,
  Modification du service d'annuaire, Opérations de ticket du service
  Kerberos, Service d'authentification Kerberos, Validation des informations
  d'identification.
- Paramètres de registre appliqués (relevés sur le DC et le client) :
  `EnableScriptBlockLogging=1`, `EnableModuleLogging=1`,
  `DisableRealtimeMonitoring=0`, `DisableBehaviorMonitoring=0`,
  `DisableScriptScanning=0`, `DisableAntiSpyware=0`, `PUAProtection=1`,
  `EnableFirewall=1` avec `DefaultInboundAction=1` sur les profils domaine,
  privé et public, `EnableMulticast=0` (LLMNR), `InactivityTimeoutSecs=900`,
  `fDenyTSConnections=0`, `UserAuthentication=1` (NLA).
- RSoP DC : `Default Domain Controllers Policy`, `Default Domain Policy`,
  `GPO-PKI-AutoEnrollment`, `GPO-Durcissement-Windows`, `GPO-Audit-Avance`.
  RSoP client : `Default Domain Policy`, `GPO-PKI-AutoEnrollment`,
  `GPO-Audit-Avance`, `GPO-Durcissement-Windows`.

## Fiche 8 — Intégration des postes et tests

**`lab-win-02` (Windows 10 Pro)** — DNS basculé sur `192.168.99.21`,
résolution `lab-win-01.entreprise.lab = 192.168.99.21` et SRV
`_ldap._tcp.dc._msdcs.entreprise.lab → lab-win-01:389`, jonction dans
`OU=Windows,OU=Postes,OU=Entreprise,DC=entreprise,DC=lab`, redémarrage.
Le profil réseau passe à `DomainAuthenticated` ; les règles `LAB-WinRM-5985`
et `LAB-RDP-3389` (tous profils, entrée autorisée) rétablissent
l'administration WinRM et le RDP (NLA). Vérifications : `PartOfDomain=True`,
canal sécurisé `True`, 4 GPO reçues, 16 sous-catégories d'audit actives,
racine CA dans `Root`, deux certificats ordinateur auto-enrôlés, événements
4104 (ScriptBlock) et 4624 (ouvertures de session) présents. L'authentification
WinRM avec le compte du domaine `ENTREPRISE\alice.martin` réussit.

**Linux (`lab-linux-01` à `04`)** — bascule DNS, paquets d'intégration, CA
racine dans `/usr/local/share/ca-certificates/entreprise-lab-root-ca.crt` puis
`update-ca-certificates`, validation LDAPS, `realm join --computer-ou=...`
avec compte AD, keytab machine `LAB-LINUX-0x$` (KVNO 2, AES256/AES128/RC4,
principal `host/LAB-LINUX-0x@ENTREPRISE.LAB`), `realm deny --all`, puis
`realm permit --groups GG_LINUX_SSH@entreprise.lab`. `sssd.conf` contient
`access_provider = simple`, `simple_allow_groups = GG_LINUX_SSH@entreprise.lab`,
`use_fully_qualified_names = True`. `sssctl domain-status entreprise.lab`
retourne `Online status: Online`, DC et GC `lab-win-01.entreprise.lab`.
`kinit chloe.diallo@ENTREPRISE.LAB` renvoie un TGT d'une durée de 10 h.

| Test | Attendu | Observé | Preuve |
|---|---|---|---|
| `dcdiag /q` | aucun échec actif | seuls les événements historiques DFSR/DHCP (00:30–00:35) | journal 08, fiche 9 |
| Objets AD | 6 ordinateurs joints, 4 groupes, 4 comptes | ✅ conforme | journal 08, capture 01 |
| PKI / LDAPS | CA active, 636 valide depuis Linux | ✅ CertSvc Running, `Verify return code: 0 (ok)` | captures 02/04, journaux 03/06/08 |
| GPO + audit | 16 sous-catégories effectives | ✅ 16/16 sur DC et client | capture 03, journaux 06c/08 |
| Journalisation | événements 4624/4688/4768/4769 | ✅ 3713 événements en 60 min (859/250/122/137) | journal 08 |
| SSH `chloe.diallo` (dans `GG_LINUX_SSH`) | autorisé | ✅ 4/4 VM (`pam_sss` succès, `Accepted password`) | captures 05/06, journaux 07 |
| SSH `bruno.kone` (hors groupe) | refusé | ✅ 4/4 VM (`Access denied for user bruno.kone`) | captures 05/06, journaux 07 |
| SSH local `test` par clé | toujours autorisé | ✅ 4/4 VM | journaux 07 |
| `kinit chloe.diallo` | TGT Kerberos | ✅ TGT `krbtgt/ENTREPRISE.LAB` | captures 06, journaux 07 |

## Fiche 9 — Problèmes et correctifs

| Problème | Diagnostic | Correctif |
|---|---|---|
| `-ForestMode Win2016` / `-DomainMode Win2016` refusé | L'énumération .NET accepte `WinThreshold`, pas `Win2016` | Passage à `WinThreshold` ; le journal 01 conserve l'échec et le succès |
| `La ligne de commande est trop longue` | Gros scripts encodés en un seul appel WinRM | Dépôt fragmenté base64 + exécution `-File` dans `exec-win.py` |
| ADWS « serveur par défaut » introuvable après promotion | SYSVOL/DFSR et ADWS pas encore prêts | Attente/relance ; les événements DFSR 0x423 et DHCP 0x416 de 00:30–00:35 restent dans `dcdiag /q` mais aucun échec actuel |
| `Le fichier de certificat est introuvable` (1er passage AD CS) | Service `CertSvc` en démarrage / racine pas encore générée | Relance du script 03, export DER/PEM |
| Modèle `Computer` introuvable | Nom d'affichage localisé du modèle | Utilisation du nom technique `Machine`, publication et ACE `AutoEnroll` |
| `audit.csv` ignoré | CSE Audit absent de `gPCMachineExtensionNames`, version GPO inchangée | Ajout du CSE Audit, `versionNumber=7`, `gpt.ini` synchronisé, `gpupdate` |
| `Get-Certificate` en session utilisateur | Contexte `SYSTEM` requis pour l'enrôlement machine | Déclenchement par tâche planifiée `SYSTEM` / `CertUtil -pulse` |
| Verrou `apt`/`dpkg` sur `lab-linux-03` | Mises à jour automatiques en cours | `-o DPkg::Lock::Timeout=300` |
| `kinit --password-file` non supporté | Kerberos 1.19 sur Ubuntu 22.04 | Saisie du secret via pty, fichier temporaire `0600` supprimé |
| ExecutionPolicy `Restricted` sur `lab-win-02` | Politique par défaut du client | `Set-ExecutionPolicy -Scope Process Bypass -Force` dans `exec-win.py` |
| WinRM/RDP coupés après jonction | Profil `DomainAuthenticated` + pare-feu | Règles `LAB-WinRM-5985` et `LAB-RDP-3389` tous profils, vérifiées par WinRM |
| Captures Windows impossibles (session verrouillée, jeton UAC filtré) | Auto-logon après 15 min verrouillé, jeton `client1` non élevé | Redémarrage pour session console neuve ; tâche planifiée `/it /rl HIGHEST` |

## Fiche 10 — Conclusion et suite

L'objectif est atteint : la forêt `entreprise.lab` est opérationnelle avec un
DC principal porté par `lab-win-01`, DNS intégré, une structure d'annuaire et
des politiques de mots de passe vérifiées, une PKI d'entreprise délivrant des
certificats par auto-enrôlement, trois GPO de sécurité réellement appliquées
(16/16 sous-catégories d'audit actives, durcissement visible dans le registre
et 3713 événements Security en 60 minutes), `lab-win-02` joint avec canal
sécurisé et les quatre postes Linux membres du domaine avec LDAPS validé et
accès SSH limité au groupe `GG_LINUX_SSH`.

Limites assumées :

- **Point unique de défaillance** : un seul DC, pas de second DC ni de
  réplication, pas de sauvegarde/restauration testée de l'annuaire ;
- pas de CRL/AIA publiés en HTTP ni de modèle Web/Utilisateur pour des usages
  applicatifs ;
- l'authentification SSH des comptes AD se fait par mot de passe (PAM/SSSD),
  pas encore par ticket Kerberos/GSSAPI, et aucune règle `sudo` AD n'est
  déléguée ;
- l'administration WinRM reste en NTLM (`exec-win.py`) et non en Kerberos ;
- les mots de passe sont stockés hors dépôt dans `/tmp/opencode/lab-secrets.json`
  et les règles de mots de passe restent adaptées à un laboratoire ;
- aucun transfert des journaux Security vers le SIEM ou Zeek (projet 11-515).

Suite recommandée : ajouter un second DC dans un site ou une VM distincte et
tester la réplication, publier CRL/AIA en HTTP, créer des modèles de certificats
Web/Utilisateur, mettre en place RADIUS/NPS pour 802.1X, déléguer `sudo` par
groupes AD et activer GSSAPI sur OpenSSH, déployer LAPS/gMSA, puis expédier
les événements Security vers le SIEM et les corréler avec les détections Zeek.
