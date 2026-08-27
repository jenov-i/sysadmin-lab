# 04-gpo-securite.ps1 — stratégies de groupe : audit avancé et durcissement.
$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory, GroupPolicy

$domain      = 'entreprise.lab'
$base        = 'DC=entreprise,DC=lab'
$ouDC        = "OU=Domain Controllers,$base"
$sysvol      = 'C:\Windows\SYSVOL\domain\Policies'

# Ne jamais ecrire dans le flux de sortie a l'interieur de cette fonction :
# le retour serait capture avec les messages et deviendrait un tableau.
function Obtenir-GPO {
    param([string]$Nom, [string]$Commentaire)
    $existant = Get-GPO -Name $Nom -ErrorAction SilentlyContinue
    if (-not $existant) {
        return @{ Gpo = (New-GPO -Name $Nom -Comment $Commentaire); Cree = $true }
    }
    return @{ Gpo = $existant; Cree = $false }
}

function Regler-Registre {
    param([string]$Gpo, [string]$Cle, [string]$NomValeur, [string]$Type, $Valeur)
    Set-GPRegistryValue -Name $Gpo -Key $Cle -ValueName $NomValeur -Type $Type -Value $Valeur | Out-Null
}

# =====================================================================
Write-Output "== 1. GPO d'audit avancé (audit.csv dans SYSVOL) =="
$nomAudit = 'GPO-Audit-Avance'
$resAudit = Obtenir-GPO -Nom $nomAudit -Commentaire 'Politique d''audit avancee (audit.csv)'
$gpoAudit = $resAudit.Gpo
if ($resAudit.Cree) { Write-Output "  + GPO creee : $nomAudit" } else { Write-Output "  = GPO existante : $nomAudit" }
$idAudit = '{' + $gpoAudit.Id.ToString().ToUpper() + '}'

# Sous-categories et GUID releves sur le systeme via auditpol /list /r.
$lignesAudit = @(
    @{ G = '{0CCE9215-69AE-11D9-BED3-505054503030}'; N = 'Logon';                              S = 'Success and Failure'; V = 3 }, # Ouvrir la session
    @{ G = '{0CCE9216-69AE-11D9-BED3-505054503030}'; N = 'Logoff';                             S = 'Success';           V = 1 }, # Fermer la session
    @{ G = '{0CCE9217-69AE-11D9-BED3-505054503030}'; N = 'Account Lockout';                    S = 'Success and Failure'; V = 3 }, # Verrouillage du compte
    @{ G = '{0CCE921B-69AE-11D9-BED3-505054503030}'; N = 'Special Logon';                      S = 'Success and Failure'; V = 3 }, # Ouverture de session speciale
    @{ G = '{0CCE923F-69AE-11D9-BED3-505054503030}'; N = 'Credential Validation';              S = 'Success and Failure'; V = 3 }, # Validation des informations d'identification
    @{ G = '{0CCE9242-69AE-11D9-BED3-505054503030}'; N = 'Kerberos Authentication Service';   S = 'Success and Failure'; V = 3 }, # Service d'authentification Kerberos
    @{ G = '{0CCE9240-69AE-11D9-BED3-505054503030}'; N = 'Kerberos Service Ticket Operations'; S = 'Success and Failure'; V = 3 }, # Operations de ticket du service Kerberos
    @{ G = '{0CCE922B-69AE-11D9-BED3-505054503030}'; N = 'Process Creation';                   S = 'Success';           V = 1 }, # Creation de processus
    @{ G = '{0CCE922F-69AE-11D9-BED3-505054503030}'; N = 'Audit Policy Change';               S = 'Success and Failure'; V = 3 }, # Modification de la strategie d'audit
    @{ G = '{0CCE9230-69AE-11D9-BED3-505054503030}'; N = 'Authentication Policy Change';      S = 'Success and Failure'; V = 3 }, # Modification de la strategie d'authentification
    @{ G = '{0CCE9235-69AE-11D9-BED3-505054503030}'; N = 'User Account Management';           S = 'Success and Failure'; V = 3 }, # Gestion des comptes d'utilisateur
    @{ G = '{0CCE9237-69AE-11D9-BED3-505054503030}'; N = 'Security Group Management';         S = 'Success and Failure'; V = 3 }, # Gestion des groupes de securite
    @{ G = '{0CCE923C-69AE-11D9-BED3-505054503030}'; N = 'Directory Service Changes';         S = 'Success';           V = 1 }, # Modification du service d'annuaire
    @{ G = '{0CCE9210-69AE-11D9-BED3-505054503030}'; N = 'Security State Change';             S = 'Success and Failure'; V = 3 }, # Modification de l'etat de la securite
    @{ G = '{0CCE9211-69AE-11D9-BED3-505054503030}'; N = 'Security System Extension';         S = 'Success and Failure'; V = 3 }, # Extension systeme de securite
    @{ G = '{0CCE9212-69AE-11D9-BED3-505054503030}'; N = 'System Integrity';                  S = 'Success and Failure'; V = 3 }  # Integrite du systeme
)
$entete = 'Machine Name,Policy Target,Subcategory,Subcategory GUID,Inclusion Setting,Exclusion Setting,Setting Value'
$contenu = @($entete)
foreach ($l in $lignesAudit) {
    $contenu += ",System,$($l.N),$($l.G),$($l.S),,$($l.V)"
}
$dossierAudit = Join-Path $sysvol "$idAudit\Machine\Microsoft\Windows NT\Audit"
New-Item -ItemType Directory -Path $dossierAudit -Force | Out-Null
$csv = Join-Path $dossierAudit 'audit.csv'
# audit.csv est un CSV ASCII (noms canoniques anglais, GUID + valeur numerique).
[System.IO.File]::WriteAllLines($csv, $contenu, [System.Text.Encoding]::ASCII)
Write-Output "  audit.csv : $($lignesAudit.Count) sous-categories -> $csv"

# Liaison au domaine + a l'OU des controleurs de domaine (ordre 1 pour passer
# avant la Default Domain Controllers Policy).
$liens = (Get-GPInheritance -Target $base).GpoLinks | Where-Object { $_.DisplayName -eq $nomAudit }
if (-not $liens) {
    New-GPLink -Name $nomAudit -Target $base -LinkEnabled Yes | Out-Null
    Write-Output "  + GPO liee a $base"
}
$lienDC = (Get-GPInheritance -Target $ouDC).GpoLinks | Where-Object { $_.DisplayName -eq $nomAudit }
if (-not $lienDC) {
    New-GPLink -Name $nomAudit -Target $ouDC -LinkEnabled Yes -Order 1 | Out-Null
    Write-Output "  + GPO liee a $ouDC (ordre 1)"
} else {
    Set-GPLink -Name $nomAudit -Target $ouDC -Order 1 | Out-Null
}
# Marqueur de registre (prouve aussi l'extension Registre) : incremente la version.
Regler-Registre -Gpo $nomAudit -Cle 'HKLM\Software\Entreprise\Lab' -NomValeur 'AuditGpoVersion' -Type String -Valeur '2026-12-20'

# L'extension d'audit (CSE {F3CCC681-...}) doit etre declaree dans l'objet AD
# gPCMachineExtensionNames ET dans gpt.ini, puis la version GPO doit etre
# incrementee de facon coherente dans les deux (sinon audit.csv est ignore).
$cseAudit = '[{F3CCC681-B74C-4060-9F26-CD84525DCA2A}{0F3F3735-573D-9804-99E4-AB2A69BA5FD4}]'
$gpc = Get-ADObject -Identity $gpoAudit.Path -Properties gPCMachineExtensionNames, versionNumber
$ext = [string]$gpc.gPCMachineExtensionNames
if ($ext -notmatch 'F3CCC681-B74C-4060-9F26-CD84525DCA2A') { $ext = "$ext$cseAudit" }
$version = [int]$gpc.versionNumber
$nouvelleVersion = ($version -band 0xFFFF0000) -bor ((($version -band 0xFFFF) + 1) -band 0xFFFF)
Set-ADObject -Identity $gpoAudit.Path -Replace @{ gPCMachineExtensionNames = $ext; versionNumber = $nouvelleVersion }
$cheminGpt = Join-Path $sysvol "$idAudit\gpt.ini"
$ini = @(
    '[General]'
    "Version=$nouvelleVersion"
    'displayName=GPO-Audit-Avance'
    "gPCMachineExtensionNames=$ext"
)
[System.IO.File]::WriteAllLines($cheminGpt, $ini, [System.Text.Encoding]::ASCII)
Write-Output "  Extension Audit declaree (CSE F3CCC681...) ; version GPO = $nouvelleVersion (AD + gpt.ini)"

# =====================================================================
Write-Output ""
Write-Output "== 2. GPO de durcissement Windows =="
$nomDur = 'GPO-Durcissement-Windows'
$resDur = Obtenir-GPO -Nom $nomDur -Commentaire 'Durcissement : PowerShell, Defender, pare-feu, verrouillage, LLMNR, RDP NLA'
$gpoDur = $resDur.Gpo
if ($resDur.Cree) { Write-Output "  + GPO creee : $nomDur" } else { Write-Output "  = GPO existante : $nomDur" }

# Journalisation PowerShell (evenements 4104)
Regler-Registre $nomDur 'HKLM\Software\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging' 'EnableScriptBlockLogging' 'DWord' 1
Regler-Registre $nomDur 'HKLM\Software\Policies\Microsoft\Windows\PowerShell\ModuleLogging' 'EnableModuleLogging' 'DWord' 1
Regler-Registre $nomDur 'HKLM\Software\Policies\Microsoft\Windows\PowerShell\ModuleLogging\ModuleNames' '*' 'String' '*'

# Microsoft Defender : protection en temps reel et protection PUA
Regler-Registre $nomDur 'HKLM\Software\Policies\Microsoft\Windows Defender' 'DisableAntiSpyware' 'DWord' 0
Regler-Registre $nomDur 'HKLM\Software\Policies\Microsoft\Windows Defender' 'PUAProtection' 'DWord' 1
Regler-Registre $nomDur 'HKLM\Software\Policies\Microsoft\Windows Defender\Real-Time Protection' 'DisableRealtimeMonitoring' 'DWord' 0
Regler-Registre $nomDur 'HKLM\Software\Policies\Microsoft\Windows Defender\Real-Time Protection' 'DisableBehaviorMonitoring' 'DWord' 0
Regler-Registre $nomDur 'HKLM\Software\Policies\Microsoft\Windows Defender\Real-Time Protection' 'DisableScriptScanning' 'DWord' 0

# Pare-feu Windows : actif sur les trois profils, trafic entrant bloque par defaut
foreach ($profil in 'DomainProfile','PrivateProfile','PublicProfile') {
    Regler-Registre $nomDur "HKLM\Software\Policies\Microsoft\WindowsFirewall\$profil" 'EnableFirewall' 'DWord' 1
    Regler-Registre $nomDur "HKLM\Software\Policies\Microsoft\WindowsFirewall\$profil" 'DefaultInboundAction' 'DWord' 1
    Regler-Registre $nomDur "HKLM\Software\Policies\Microsoft\WindowsFirewall\$profil" 'DefaultOutboundAction' 'DWord' 0
}

# Verrouillage de session : limite d'inactivite machine de 15 minutes
Regler-Registre $nomDur 'HKLM\Software\Microsoft\Windows\CurrentVersion\Policies\System' 'InactivityTimeoutSecs' 'DWord' 900

# LLMNR desactive (empoisonnement de resolution de noms)
Regler-Registre $nomDur 'HKLM\Software\Policies\Microsoft\Windows NT\DNSClient' 'EnableMulticast' 'DWord' 0

# Bureau a distance : NLA obligatoire, RDP autorise
Regler-Registre $nomDur 'HKLM\Software\Policies\Microsoft\Windows NT\Terminal Services' 'fDenyTSConnections' 'DWord' 0
Regler-Registre $nomDur 'HKLM\Software\Policies\Microsoft\Windows NT\Terminal Services' 'UserAuthentication' 'DWord' 1

$lienDur = (Get-GPInheritance -Target $base).GpoLinks | Where-Object { $_.DisplayName -eq $nomDur }
if (-not $lienDur) {
    New-GPLink -Name $nomDur -Target $base -LinkEnabled Yes | Out-Null
    Write-Output "  + GPO liee a $base"
} else {
    Write-Output "  = GPO deja liee a $base"
}

Write-Output ""
Write-Output "== 3. Liens et versions des GPO =="
Get-GPO -All | ForEach-Object { "{0,-34} {1}  modifie {2}" -f $_.DisplayName, $_.Id, $_.ModificationTime }
Get-GPInheritance -Target $base | Select-Object -ExpandProperty GpoLinks |
    Select-Object DisplayName, Enabled, Order | Format-Table -AutoSize | Out-String | Write-Output

Write-Output ""
Write-Output "== 4. Application des stratégies sur le DC =="
gpupdate /force 2>&1 | Select-Object -Last 8 | Out-String | Write-Output
Start-Sleep -Seconds 3

Write-Output "== 4a. Stratégie d'audit effective (auditpol) =="
auditpol /get /category:'Ouverture/Fermeture de session','Connexion de compte','Suivi détaillé','Changement de stratégie','Gestion des comptes' /r 2>&1 | Out-String | Write-Output

Write-Output "== 4b. Paramètres de registre appliqués =="
$verif = @(
    'HKLM:\Software\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging',
    'HKLM:\Software\Policies\Microsoft\Windows\PowerShell\ModuleLogging',
    'HKLM:\Software\Policies\Microsoft\Windows Defender\Real-Time Protection',
    'HKLM:\Software\Policies\Microsoft\WindowsFirewall\DomainProfile',
    'HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\System',
    'HKLM:\Software\Policies\Microsoft\Windows NT\DNSClient',
    'HKLM:\Software\Policies\Microsoft\Windows NT\Terminal Services'
)
foreach ($k in $verif) {
    if (Test-Path $k) {
        $p = Get-ItemProperty $k
        $noms = $p.PSObject.Properties | Where-Object { $_.Name -notmatch '^PS' } | ForEach-Object { "$($_.Name)=$($_.Value)" }
        Write-Output "$k : $($noms -join ', ')"
    } else {
        Write-Output "$k : ABSENT"
    }
}

Write-Output "== 4c. RSoP (gpresult) =="
gpresult /r /scope:computer 2>&1 | Select-String -Pattern 'Stratégies|GPO|GPOs|Groupe de stratégies|objet de stratégie|GPO Name|GPOs appliqués|Applied' | Select-Object -First 20 | Out-String | Write-Output
gpresult /h 'C:\Windows\Temp\gpresult-dc.html' /f 2>&1 | Out-Null
if (Test-Path 'C:\Windows\Temp\gpresult-dc.html') {
    Write-Output "Rapport RSoP HTML genere : C:\Windows\Temp\gpresult-dc.html ($((Get-Item 'C:\Windows\Temp\gpresult-dc.html').Length) octets)"
}
