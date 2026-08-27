# 06-verifier-client-windows.ps1 — constats post-jonction sur lab-win-02 :
# appartenance au domaine, GPO appliquées, audit, durcissement, PKI.
$ProgressPreference = 'SilentlyContinue'

Write-Output "== 1. Appartenance au domaine et canal sécurisé =="
$cs = Get-CimInstance Win32_ComputerSystem
Write-Output "hôte          : $env:COMPUTERNAME"
Write-Output "domaine       : $($cs.Domain) (PartOfDomain=$($cs.PartOfDomain))"
Write-Output "identité      : $(whoami)"
Write-Output "DNS client    : $((Get-DnsClientServerAddress -InterfaceAlias (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name -AddressFamily IPv4).ServerAddresses -join ', ')"
$canal = Test-ComputerSecureChannel -Verbose 4>&1
Write-Output "canal sécurisé: $canal"
nltest /sc_verify:entreprise.lab 2>&1 | Select-Object -First 5 | Out-String | Write-Output

Write-Output ""
Write-Output "== 2. Application des stratégies de groupe =="
gpupdate /force 2>&1 | Select-Object -Last 6 | Out-String | Write-Output
Start-Sleep -Seconds 4
gpresult /r /scope:computer 2>&1 | Select-String -Pattern 'Objets Stratégie|GPO-|Default Domain|Nom du domaine|Type de domaine|Heure de la dernière|Stratégie de groupe appliquée' | Out-String | Write-Output
gpresult /h 'C:\Windows\Temp\gpresult-win02.html' /f 2>&1 | Out-Null
if (Test-Path 'C:\Windows\Temp\gpresult-win02.html') {
    Write-Output "Rapport RSoP HTML : C:\Windows\Temp\gpresult-win02.html ($((Get-Item 'C:\Windows\Temp\gpresult-win02.html').Length) octets)"
}

Write-Output ""
Write-Output "== 3. Stratégie d'audit reçue par le poste =="
auditpol /get /category:'Ouverture/Fermeture de session','Connexion de compte','Suivi détaillé','Changement de stratégie','Gestion des comptes' /r 2>&1 |
    Select-String -Pattern 'Ouvrir la session|Fermer la session|Verrouillage du compte|Ouverture de session spéciale|Création du processus|Validation des informations|Service d.authentification|Opérations de ticket|Modification de la stratégie d.audit|Modification de la stratégie d.authentification|Gestion des comptes d.utilisateur|Gestion des groupes de sécurité' |
    Out-String | Write-Output

Write-Output ""
Write-Output "== 4. Durcissement : registre appliqué =="
$verif = @(
    'HKLM:\Software\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging',
    'HKLM:\Software\Policies\Microsoft\Windows\PowerShell\ModuleLogging',
    'HKLM:\Software\Policies\Microsoft\Windows Defender\Real-Time Protection',
    'HKLM:\Software\Policies\Microsoft\Windows Defender',
    'HKLM:\Software\Policies\Microsoft\WindowsFirewall\DomainProfile',
    'HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\System',
    'HKLM:\Software\Policies\Microsoft\Windows NT\DNSClient',
    'HKLM:\Software\Policies\Microsoft\Windows NT\Terminal Services',
    'HKLM:\Software\Policies\Microsoft\Windows\CertificateServicesClient\AutoEnrollment'
)
foreach ($k in $verif) {
    if (Test-Path $k) {
        $p = Get-ItemProperty $k
        $noms = $p.PSObject.Properties |
            Where-Object { $_.Name -notmatch '^PS' -and $_.Name -in 'EnableScriptBlockLogging','EnableModuleLogging','DisableRealtimeMonitoring','DisableBehaviorMonitoring','DisableScriptScanning','PUAProtection','DisableAntiSpyware','EnableFirewall','DefaultInboundAction','DefaultOutboundAction','InactivityTimeoutSecs','EnableMulticast','fDenyTSConnections','UserAuthentication','Enabled','AEPolicy' } |
            ForEach-Object { "$($_.Name)=$($_.Value)" }
        Write-Output "$k : $($noms -join ', ')"
    } else {
        Write-Output "$k : ABSENT"
    }
}

Write-Output ""
Write-Output "== 5. PKI : racine de confiance et certificat ordinateur =="
$racine = Get-ChildItem Cert:\LocalMachine\Root | Where-Object { $_.Subject -match 'Entreprise-Lab-Root-CA' }
if ($racine) {
    $racine | Select-Object Subject, Thumbprint, NotAfter | Format-List | Out-String | Write-Output
} else {
    Write-Output "Racine Entreprise-Lab-Root-CA ABSENTE du magasin Root"
}
certutil -pulse 2>&1 | Select-Object -Last 2 | Out-String | Write-Output
Start-Sleep -Seconds 8
$certs = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Issuer -match 'Entreprise-Lab-Root-CA' }
if (-not $certs) {
    Write-Output "Aucun certificat émis par la CA dans le magasin My : demande via tâche SYSTEM (Get-Certificate exige le contexte ordinateur)."
    $inner = @'
$ProgressPreference="SilentlyContinue"
try { Get-Certificate -Template Machine -CertStoreLocation Cert:\LocalMachine\My -ErrorAction Stop | Out-Null; "enrôlement OK" } catch { "ERREUR: $($_.Exception.Message)" }
'@
    Set-Content -Path 'C:\Windows\Temp\cert-syst.ps1' -Value $inner -Encoding UTF8
    $cmd = "@echo off`r`npowershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Windows\Temp\cert-syst.ps1 > C:\Windows\Temp\cert-syst.log 2>&1`r`n"
    Set-Content -Path 'C:\Windows\Temp\cert-syst.cmd' -Value $cmd -Encoding ASCII
    schtasks /create /tn 'LABCertEnroll' /tr 'C:\Windows\Temp\cert-syst.cmd' /sc ONCE /st 23:59 /ru SYSTEM /rl HIGHEST /f 2>&1 | Out-Null
    schtasks /run /tn 'LABCertEnroll' 2>&1 | Out-Null
    Start-Sleep -Seconds 15
    Get-Content 'C:\Windows\Temp\cert-syst.log' -ErrorAction SilentlyContinue | Write-Output
    schtasks /delete /tn 'LABCertEnroll' /f 2>&1 | Out-Null
    $certs = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Issuer -match 'Entreprise-Lab-Root-CA' }
}
if ($certs) {
    $certs | Select-Object Subject, Issuer, NotAfter, Thumbprint, @{n='EKU';e={($_.EnhancedKeyUsageList.FriendlyName) -join ', '}} | Format-List | Out-String | Write-Output
} else {
    Write-Output "Aucun certificat ordinateur émis par la CA"
}

Write-Output ""
Write-Output "== 6. Journalisation PowerShell : événements 4104 =="
$evt = Get-WinEvent -LogName 'Microsoft-Windows-PowerShell/Operational' -MaxEvents 20 -ErrorAction SilentlyContinue |
    Where-Object { $_.Id -eq 4104 } | Select-Object -First 3
Write-Output "Événements ScriptBlock (4104) trouvés : $([bool]$evt)"
if ($evt) { $evt | Select-Object TimeCreated, Id, @{n='Extrait';e={$_.Message.Substring(0,[Math]::Min(90,$_.Message.Length))}} | Format-Table -AutoSize | Out-String | Write-Output }

Write-Output ""
Write-Output "== 7. Événements d'ouverture de session audités (4624) =="
$logon = Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 4624 } -MaxEvents 3 -ErrorAction SilentlyContinue
Write-Output "Événements 4624 (session réussie) présents : $([bool]$logon)"
if ($logon) { $logon | Select-Object TimeCreated, Id, @{n='Extrait';e={($_.Message -split "`n" | Select-Object -First 4) -join ' '}} | Format-Table -AutoSize -Wrap | Out-String | Write-Output }
