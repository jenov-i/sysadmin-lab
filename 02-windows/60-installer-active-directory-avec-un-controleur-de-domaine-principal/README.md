# Installer Active Directory avec un contrôleur de domaine principal

## Objectif

Installer Active Directory Domain Services sur `lab-win-01` et en faire le
contrôleur de domaine principal de la forêt `entreprise.lab`, puis transformer
cette base en **plateforme d'identité d'entreprise** réellement exploitable :

- domaine `entreprise.lab` (NetBIOS `ENTREPRISE`, niveau fonctionnel Windows
  Server 2016), DNS intégré à Active Directory, arborescence d'OU, groupes,
  comptes, politiques de mots de passe et PSO ;
- autorité de certification d'entreprise (`Entreprise-Lab-Root-CA`), modèle
  `Machine` auto-enrôlable, certificats ordinateur et LDAPS sur le port 636 ;
- trois GPO maison : auto-enrôlement PKI, durcissement Windows et audit avancé
  réellement effectif sur le DC et le client ;
- jonction de `lab-win-02` (Windows 10 Pro) au domaine et des quatre postes
  Linux (`lab-linux-01` à `lab-linux-04`) via `realmd`/`SSSD`/Kerberos ;
- accès SSH Linux restreint au groupe `GG_LINUX_SSH` : `chloe.diallo` est
  autorisée, `bruno.kone` est refusée, l'accès local par clé reste opérationnel.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | VMware Workstation 17, réseau `vmnet8` 192.168.99.0/24 |
| Contrôleur de domaine | `lab-win-01` — 192.168.99.21, Windows Server 2022 Standard, 1er DC de la forêt |
| Poste client Windows | `lab-win-02` — 192.168.99.22, Windows 10 Pro 22H2, joint à `OU=Windows` |
| Postes Linux | `lab-linux-01` à `lab-linux-04` — 192.168.99.11 à .14, Ubuntu 22.04.5 LTS |
| Poste d'administration | 192.168.99.1 — accès SSH `test` par clé `ed25519`, sudo sans mot de passe |
| Domaine | `entreprise.lab` (NetBIOS `ENTREPRISE`), forêt et domaine `Windows2016*` |
| DNS | Intégré à AD sur `192.168.99.21` (zones directe `entreprise.lab` et inverse `99.168.192.in-addr.arpa`) |
| Autorité de certification | `Entreprise-Lab-Root-CA` — racine d'entreprise RSA 4096, SHA-256, 10 ans |
| PKI publique | [`configs/entreprise-lab-root-ca.cer`](configs/entreprise-lab-root-ca.cer) (DER 1411 o) et [`.crt`](configs/entreprise-lab-root-ca.crt) (PEM) — clé privée jamais exportée |
| Intégration Linux | `realmd` 0.17, `SSSD` 2.6.3, `adcli` 0.9.1, `krb5-user` 1.19.2 |
| Accès Windows | WinRM/NTLM (5985) ; `exec-win.py` pour déposer et exécuter les scripts PowerShell |
| Secrets | Mots de passe et secrets AD générés dans `/tmp/opencode/lab-secrets.json`, **hors dépôt** |
| Date | 20 décembre 2026 |

Les résolveurs locaux antérieurs restent en place : Bind9 sur `lab-linux-01`
(zone `m1.lab`) et dnsmasq sur `lab-linux-02` (`lab.test`). Les quatre postes
Linux utilisent désormais le DNS du DC (`192.168.99.21`) avec le domaine de
recherche `entreprise.lab`.

## Architecture

![Architecture Active Directory entreprise.lab](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg).

`lab-win-01` concentre les rôles AD DS, DNS intégré et AD CS. Le DNS du domaine
publie les enregistrements A/PTR des six machines et les enregistrements SRV
`_ldap._tcp.dc._msdcs` qui permettent aux clients de localiser le DC. Les GPO
de domaine (`GPO-PKI-AutoEnrollment`, `GPO-Durcissement-Windows`,
`GPO-Audit-Avance`) sont distribuées par SMB/SYSVOL ; `GPO-Audit-Avance` est
également liée à `OU=Domain Controllers`.

`lab-win-02` rejoint `OU=Windows,OU=Postes,OU=Entreprise`. Il reçoit les GPO,
s'ancre dans le canal sécurisé du domaine et obtient automatiquement ses
certificats ordinateur auprès de la CA. Les quatre postes Linux rejoignent
`OU=Linux,OU=Postes,OU=Entreprise` : ils font confiance à la CA racine,
valident LDAPS sur `192.168.99.21:636`, obtiennent un keytab machine et
n'autorisent les ouvertures de session du domaine qu'au groupe `GG_LINUX_SSH`.

## Étapes clés

1. **Promotion du contrôleur de domaine** — `Install-ADDSForest` crée la
   nouvelle forêt `entreprise.lab` (NetBIOS `ENTREPRISE`) avec DNS intégré et
   un mot de passe DSRM aléatoire de 28 caractères jamais journalisé
   ([`scripts/01-promouvoir-dc.ps1`](scripts/01-promouvoir-dc.ps1),
   [journal 01](logs/01-promotion-dc.log)). Le premier essai avec
   `-ForestMode Win2016` est refusé par l'énumération PowerShell ; le second
   essai avec `WinThreshold` réussit et redémarre la VM.
2. **Structure AD, comptes et DNS** — corbeille AD activée, 12 OU
   (notamment `Entreprise`, `Direction`, `Informatique/Admins`, `Finance`,
   `Groupes`, `Services`, `Postes/Windows`, `Postes/Linux`, `Serveurs`,
   `Domain Controllers`), 4 groupes métier (`GG_ADMINS_IT`, `GG_FINANCE`,
   `GG_LINUX_SSH`, `GG_UTILISATEURS`), 4 comptes nommés
   (`alice.martin`, `chloe.diallo`, `bruno.kone`, `svc-sauvegarde`), politique
   de domaine (12 caractères, historique 10, verrouillage 5 essais/15 min) et
   `PSO-Admins` appliquée à `GG_ADMINS_IT` (16 caractères, historique 24,
   verrouillage 5 essais/30 min). Zone inverse `99.168.192.in-addr.arpa`,
   enregistrements A/PTR des six machines, alias `dc01`, redirecteurs
   `192.168.99.2` et `1.1.1.1`
   ([`scripts/02-structure-ad.ps1`](scripts/02-structure-ad.ps1),
   [journal 02](logs/02-structure-ad.log)).
3. **PKI d'entreprise (AD CS)** — rôle `Adcs-Cert-Authority` installé, CA
   racine `Entreprise-Lab-Root-CA` (RSA 4096, SHA-256, 10 ans, clé privée
   contenue sur le DC), racine publiée dans AD (`NTAuth`/AIA) et dans le
   magasin `Root`, certificat public exporté dans `configs/`. La GPO
   `GPO-PKI-AutoEnrollment` active `AutoEnrollment` (`AEPolicy=7`), le modèle
   `Machine` est publié et le droit `AutoEnroll` (`a05b8cc2-…`) est accordé au
   groupe `Ordinateurs du domaine` (SID `…-515`). Le DC obtient le certificat
   `CN=lab-win-01.entreprise.lab` (empreinte `70B96A96…4AA2`, 1 an, EKU client
   + serveur) ; LDAPS écoute sur 636
   ([`scripts/03-pki-adcs.ps1`](scripts/03-pki-adcs.ps1),
   [journal 03](logs/03-pki-adcs.log)).
4. **GPO d'audit avancé et de durcissement** — `GPO-Audit-Avance` est liée au
   domaine et à `OU=Domain Controllers`. Son `audit.csv` (1546 octets, 16
   sous-catégories) est copié dans SYSVOL et appliqué localement ; le CSE
   Audit `{F3CCC681-B74C-4060-9F26-CD84525DCA2A}{0F3F3735-573D-9804-99E4-AB2A69BA5FD4}`
   est déclaré dans `gPCMachineExtensionNames` et la version de la GPO est
   incrémentée (`versionNumber=7`) pour forcer l'application.
   `GPO-Durcissement-Windows` active ScriptBlock Logging (4104), Module Logging,
   Defender temps réel + protection PUA, pare-feu de domaine, désactivation de
   LLMNR (`EnableMulticast=0`), verrouillage de session à 900 s et RDP avec NLA
   ([`scripts/04-gpo-securite.ps1`](scripts/04-gpo-securite.ps1),
   [journal 04](logs/04-gpo-securite.log),
   [gpresult DC](logs/04-gpresult-dc.txt)).
5. **Jonction de `lab-win-02`** — DNS client basculé sur `192.168.99.21`,
   résolution A et SRV vérifiée, jonction dans
   `OU=Windows,OU=Postes,OU=Entreprise,DC=entreprise,DC=lab`, redémarrage. Le
   profil réseau passe en `DomainAuthenticated` ; les règles de pare-feu
   `LAB-WinRM-5985` et `LAB-RDP-3389` rétablissent l'administration et le RDP
   sur tous les profils
   ([`scripts/05-joindre-client-windows.ps1`](scripts/05-joindre-client-windows.ps1),
   [journal 05](logs/05-jonction-client-windows.log),
   [`scripts/05b-flux-admin-windows.ps1`](scripts/05b-flux-admin-windows.ps1),
   [journal 05b](logs/05b-flux-admin-windows.log)).
6. **Vérification du client Windows** — `PartOfDomain=True`, canal sécurisé
   `True`, 4 GPO reçues, 16 sous-catégories d'audit actives, durcissement
   présent dans le registre, racine CA dans `Root`, deux certificats
   `CN=lab-win-02.entreprise.lab` auto-enrôlés (empreintes `3DBE79AA…59AEF` et
   `216E878B…F599`), événements 4104 et 4624 présents. L'authentification
   WinRM avec `ENTREPRISE\alice.martin` (compte du domaine, membre de
   `GG_ADMINS_IT` et `Admins du domaine`) est également prouvée
   ([`scripts/06-verifier-client-windows.ps1`](scripts/06-verifier-client-windows.ps1),
   [journal 06](logs/06-verification-client-windows.log),
   [journal 06b](logs/06b-authentification-alice-client.log),
   [journal 06c](logs/06c-auditpol-client.log)).
7. **Jonction des quatre Linux** — DNS basculé vers `192.168.99.21` avec
   `search: [entreprise.lab]` (sauvegarde `01-lab.yaml.avant-ad`), installation
   de `realmd`, `sssd`, `adcli`, `krb5-user`, `oddjob`, installation de la CA
   racine dans `/usr/local/share/ca-certificates`, validation TLS de LDAPS
   (`Verify return code: 0 (ok)`), `realm join`, keytab machine
   `LAB-LINUX-0x$`, puis restriction
   `simple_allow_groups = GG_LINUX_SSH@entreprise.lab` dans `sssd.conf`.
   `kinit chloe.diallo` obtient un TGT ; les tests SSH depuis l'hôte donnent
   `chloe.diallo` autorisée sur les 4 VM, `bruno.kone` refusée sur les 4 VM et
   l'accès local `test` par clé toujours fonctionnel
   ([`scripts/07-joindre-linux.sh`](scripts/07-joindre-linux.sh),
   [`scripts/07-lancer-jonction-linux.py`](scripts/07-lancer-jonction-linux.py),
   journaux 07 : [lab-linux-01](logs/07-jonction-linux-lab-linux-01.log),
   [02](logs/07-jonction-linux-lab-linux-02.log),
   [03](logs/07-jonction-linux-lab-linux-03.log),
   [04](logs/07-jonction-linux-lab-linux-04.log)).
8. **Vérification finale consolidée du DC** — inventaire AD (6 ordinateurs
   joints, groupes, comptes, PSO), santé du DC (`dcdiag /q`), CA et certificats,
   ACE `AutoEnroll`, GPO/liens/version/CSE, `auditpol` (16 sous-catégories),
   registre de durcissement, RSoP, écouteurs réseau TCP (53, 88, 135, 389,
   445, 464, 636, 3268, 3269, 3389, 5985), événements Security (3713 événements
   en 60 min dont 859 × 4624, 250 × 4688, 122 × 4768, 137 × 4769) et zones DNS
   ([`scripts/08-verification-finale-dc.ps1`](scripts/08-verification-finale-dc.ps1),
   [journal 08](logs/08-verification-finale-dc.log)).
9. **Captures réelles** — consoles Windows capturées par VMware
   (`vmrun captureScreen`) avec le script
   [`scripts/09-captures-windows.py`](scripts/09-captures-windows.py) et
   (outil local `bin/vmshot.py`, hors dépôt) pour les consoles Linux ; schéma
   d'architecture produit en SVG et rendu PNG 1200×940.

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![DC, forêt et DNS](screenshots/01-dc-domaine-dns.png) | Console `lab-win-01` : forêt et domaine `entreprise.lab` (Windows2016), PDC Emulator, zones DNS et enregistrements A, SRV `_ldap._tcp.dc._msdcs`, 4 groupes, 4 comptes nommés, 6 ordinateurs joints, politiques de mots de passe |
| ![PKI et LDAPS](screenshots/02-pki-adcs-ldaps.png) | Console `lab-linux-01` : racine `Entreprise-Lab-Root-CA` dans le magasin système, LDAPS 636 (`subject=CN=lab-win-01.entreprise.lab`, TLS 1.2, `Verify return code: 0 (ok)`), résolution DNS A et SRV par le DC |
| ![GPO audit et durcissement](screenshots/03-gpo-audit-durcissement.png) | Console `lab-win-01` : 5 GPO et versions, liens domaine et OU DC, 16 sous-catégories d'audit effectives, CSE Audit et `audit.csv`, paramètres de durcissement |
| ![Client Windows joint](screenshots/04-client-windows-joint.png) | Console `lab-win-02` : `PartOfDomain=True`, domaine `entreprise.lab`, DNS `192.168.99.21`, canal sécurisé `True`, 4 GPO reçues, audit effectif, racine CA de confiance, certificat ordinateur auto-enrôlé, événements 4104 et 4624 |
| ![Realm et SSSD Linux](screenshots/05-linux-realm-sssd.png) | Console `lab-linux-02` : `realm list` (`kerberos-member`, `allow-permitted-logins`), `sssd.conf` limité à `GG_LINUX_SSH@entreprise.lab`, identités `chloe.diallo` (groupe `gg_linux_ssh`) et `bruno.kone` (`gg_finance`), domaine `Online` sur `lab-win-01` |
| ![Accès SSH Linux](screenshots/06-linux-acces-ssh.png) | Console `lab-linux-03` : politique SSH, `Accepted password for chloe.diallo@entreprise.lab`, refus PAM pour `bruno.kone@entreprise.lab`, keytab machine `LAB-LINUX-03$`, `kinit chloe.diallo` OK avec TGT `krbtgt/ENTREPRISE.LAB` |

**Mesures relevées (vérifications du 20/12/2026, 00:28 → 01:50)**

| Contrôle | Résultat observé |
|---|---|
| Forêt / domaine | `entreprise.lab` — `Windows2016Forest` / `Windows2016Domain`, PDC `lab-win-01.entreprise.lab` |
| Objets AD | 12 OU listées, 4 groupes métier, 4 comptes nommés (+ comptes par défaut), corbeille AD active |
| Politiques de mots de passe | Domaine : 12 car., historique 10, verrouillage 5/15 min · PSO-Admins : 16 car., historique 24, verrouillage 5/30 min, appliquée à `GG_ADMINS_IT` |
| Ordinateurs joints | 6 : `LAB-WIN-01` (DC), `LAB-WIN-02` (`OU=Windows`), `LAB-LINUX-01` à `04` (`OU=Linux`) |
| CA et PKI | `CertSvc Running/Automatic` · CA RSA 4096 SHA-256 10 ans · racine dans `Root` · modèle `Machine` publié + `AutoEnroll` sur SID `…-515` |
| Certificats ordinateur | 3 émis : 1 DC (`70B96A96…4AA2`) et 2 client `lab-win-02` (`3DBE79AA…59AEF`, `216E878B…F599`), EKU client + serveur, validité 1 an |
| LDAPS | Port 636 en écoute sur le DC, chaîne validée depuis les 4 Linux (`Verify return code: 0 (ok)`), chiffrement TLS 1.2 |
| GPO | 3 GPO maison actives ; `GPO-Audit-Avance` : `versionNumber=7`, CSE Audit déclaré, `audit.csv` 1546 o dans SYSVOL |
| Audit effectif | 16 / 16 sous-catégories actives sur le DC et sur le client ; journal Security DC : 3713 événements en 60 min (4624 : 859, 4688 : 250, 4768 : 122, 4769 : 137) |
| Durcissement | ScriptBlock 4104, Module Logging, Defender temps réel + PUA, pare-feu domaine, LLMNR désactivé, verrouillage 900 s, RDP NLA |
| Accès Linux | `chloe.diallo` SSH autorisée 4/4, `bruno.kone` refusée 4/4, `test` par clé OK 4/4 ; `kinit` OK et keytab AES128/AES256/RC4 |
| DNS du domaine | Zones `entreprise.lab` et `99.168.192.in-addr.arpa`, A/PTR `.11 .12 .13 .14 .21 .22`, SRV `_ldap._tcp.dc._msdcs` |

Preuves détaillées :

- [Promotion du DC](logs/01-promotion-dc.log) — [structure AD/DNS](logs/02-structure-ad.log) — [PKI AD CS](logs/03-pki-adcs.log)
- [GPO audit et durcissement](logs/04-gpo-securite.log) — [RSoP DC](logs/04-gpresult-dc.txt)
- [Jonction lab-win-02](logs/05-jonction-client-windows.log) — [pare-feu post-jonction](logs/05b-flux-admin-windows.log)
- [Vérification client Windows](logs/06-verification-client-windows.log) — [authentification `alice.martin`](logs/06b-authentification-alice-client.log) — [auditpol client](logs/06c-auditpol-client.log)
- [Jonction Linux 01](logs/07-jonction-linux-lab-linux-01.log) — [02](logs/07-jonction-linux-lab-linux-02.log) — [03](logs/07-jonction-linux-lab-linux-03.log) — [04](logs/07-jonction-linux-lab-linux-04.log)
- [Vérification finale DC](logs/08-verification-finale-dc.log)
- Rapport d'audit : [`rapport/audit.md`](rapport/audit.md) (10 fiches).

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| `-ForestMode Win2016` refusé à la promotion | L'énumération PowerShell attend `WinThreshold` (et non `Win2016`) | Second passage avec `-ForestMode WinThreshold -DomainMode WinThreshold` ; les deux passages restent dans le journal 01 |
| `La ligne de commande est trop longue` sur les gros scripts | Script encodé dans une seule commande WinRM | Dépôt par fragments base64 dans `C:\Windows\Temp` puis exécution par `-File` (`exec-win.py`) |
| `Impossible de trouver un serveur par défaut avec les services Web Active Directory` | ADWS/SYSVOL pas encore prêts juste après la promotion | Attente et relance du script 02 ; `dcdiag /q` ne remonte plus que les événements historiques DFSR/DHCP de 00:30–00:35, aucun échec actuel |
| `Le fichier de certificat est introuvable` au premier lancement AD CS | Certificat racine pas encore généré / service `CertSvc` démarrage en cours | Relance du script 03 après démarrage de `CertSvc` ; export DER + PEM du certificat public |
| Modèle `Computer` introuvable | Le nom d'affichage du modèle est localisé | Recherche par nom technique `Machine` dans la configuration AD, publication par la CA et ACE `AutoEnroll` sur le SID `…-515` |
| `audit.csv` ignoré malgré sa présence dans SYSVOL | Le CSE Audit n'était pas déclaré dans `gPCMachineExtensionNames` et la version GPO n'avait pas changé | Ajout du CSE Audit, incrément de `versionNumber`/`gpt.ini` à 7, `gpupdate` ; `auditpol` montre 16/16 sous-catégories |
| `Get-Certificate` échoue en session utilisateur | L'enrôlement automatique machine demande le contexte `SYSTEM` | Enrôlement déclenché par tâche planifiée `SYSTEM` / politique de certificat ; certificats visibles dans `LocalMachine\My` |
| `kinit --password-file` non reconnu | Kerberos 1.19 (Ubuntu 22.04) ne fournit pas cette option | Saisie du mot de passe via pseudo-terminal (`pty.fork`) dans le script 07, fichier temporaire `0600` supprimé aussitôt |
| Verrou `apt`/`dpkg` transitoire sur `lab-linux-03` | Mise à jour automatique en cours sur la VM | `-o DPkg::Lock::Timeout=300` dans le script de jonction |
| ExecutionPolicy `Restricted` sur `lab-win-02` | Politique PowerShell par défaut du client | `exec-win.py` ajoute `Set-ExecutionPolicy -Scope Process Bypass -Force` avant l'exécution |
| WinRM/RDP coupés après la jonction | Le profil réseau passe en `DomainAuthenticated` et le pare-feu filtre l'entrée | Création des règles `LAB-WinRM-5985` et `LAB-RDP-3389` sur tous les profils (script 05b), puis vérifications 06 et 06b réussies |
| Captures Windows : écran verrouillé et jeton filtré par l'UAC | Le jeton interactif de `client1` n'est pas élevé et la console se verrouille après 15 min | Redémarrage pour retrouver une session console neuve ; exécution de la vue client par tâche planifiée `/it /rl HIGHEST` dans `scripts/09-captures-windows.py` |

## Durée et publication

- Durée : environ 1 h 15 (00:28 → 01:40 le 20 décembre 2026) : promotion,
  structure AD/DNS, PKI, GPO, jonction Windows et Linux, vérifications,
  captures et schéma.
- Date de publication : 20 décembre 2026.
- Auteur : [Jenovi Dandou](https://www.linkedin.com/in/jenovi-dandou).
- Statut CI : workflow GitHub Actions à vérifier après le push (le contrôle
  local `tools/check_projects.py` doit être vert avant publication).
- Suite possible : second contrôleur de domaine et réplication, modèles de
  certificats Web/Utilisateur et publication CRL/AIA HTTP, RADIUS/NPS pour
  802.1X, délégation `sudo` par groupes AD, LAPS/gMSA, transfert des
  événements Security vers le SIEM et corrélation avec Zeek (projet 11-515).
