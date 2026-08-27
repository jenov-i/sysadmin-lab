# 03-pki-adcs.ps1 — autorité de certification racine d'entreprise (AD CS)
# + publication de la racine + GPO d'auto-enrôlement + certificat du DC (LDAPS).
$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory, GroupPolicy

$domain = 'entreprise.lab'
$base   = 'DC=entreprise,DC=lab'
$nomCA  = 'Entreprise-Lab-Root-CA'
$cerRacine = 'C:\Windows\Temp\entreprise-lab-root-ca.cer'

Write-Output "== 1. Installation du rôle Adcs-Cert-Authority =="
$avant = (Get-WindowsFeature -Name Adcs-Cert-Authority).InstallState
if ($avant -ne 'Installed') {
    Install-WindowsFeature -Name Adcs-Cert-Authority -IncludeManagementTools | Out-Null
}
Write-Output "Adcs-Cert-Authority : $((Get-WindowsFeature Adcs-Cert-Authority).InstallState)"

Write-Output ""
Write-Output "== 2. Autorité de certification racine d'entreprise =="
# Install-WindowsFeature cree le service CertSvc (arrêté) : c'est la presence de
# la configuration de l'autorite dans le registre qui prouve que la CA est installee.
$configuree = Test-Path "HKLM:\SYSTEM\CurrentControlSet\Services\CertSvc\Configuration\$nomCA"
if (-not $configuree) {
    Install-AdcsCertificationAuthority `
        -CAType EnterpriseRootCA `
        -CACommonName $nomCA `
        -CryptoProviderName 'RSA#Microsoft Software Key Storage Provider' `
        -HashAlgorithmName SHA256 `
        -KeyLength 4096 `
        -ValidityPeriod Years `
        -ValidityPeriodUnits 10 `
        -Force | Out-Null
    Write-Output "  + CA '$nomCA' installee (RSA 4096, SHA-256, 10 ans)"
} else {
    Write-Output "  = CA '$nomCA' deja configuree"
}
Start-Service CertSvc -ErrorAction Stop
Start-Sleep -Seconds 3
Get-Service CertSvc | Select-Object Name, Status, StartType | Format-Table -AutoSize | Out-String | Write-Output

Write-Output ""
Write-Output "== 3. Certificat racine : magasin local, AD et export =="
$rootCa = Get-ChildItem Cert:\LocalMachine\Root | Where-Object { $_.Subject -match $nomCA } | Select-Object -First 1
if (-not $rootCa) {
    certutil -ca.cert $cerRacine | Out-Null
    $rootCa = Import-Certificate -FilePath $cerRacine -CertStoreLocation Cert:\LocalMachine\Root
}
Export-Certificate -Cert $rootCa -FilePath $cerRacine -Type CERT | Out-Null
$rootCa | Select-Object Subject, Thumbprint, NotAfter | Format-List | Out-String | Write-Output
# Publication dans la configuration AD (RootCA) : indispensable pour la confiance
# automatique des postes joints au domaine.
certutil -dspublish -f $cerRacine RootCA | Out-Null
$publiee = Get-ADObject -SearchBase "CN=Certification Authorities,CN=Public Key Services,CN=Services,CN=Configuration,$base" `
    -LDAPFilter "(cn=$nomCA)" -ErrorAction SilentlyContinue
Write-Output "Racine publiee dans AD : $([bool]$publiee)"
$aia = Get-ADObject -SearchBase "CN=AIA,CN=Public Key Services,CN=Services,CN=Configuration,$base" `
    -LDAPFilter "(cn=$nomCA)" -ErrorAction SilentlyContinue
Write-Output "Racine publiee dans AIA : $([bool]$aia)"

Write-Output ""
Write-Output "== 4. GPO d'auto-enrôlement des certificats =="
$nomGpo = 'GPO-PKI-AutoEnrollment'
$gpo = Get-GPO -Name $nomGpo -ErrorAction SilentlyContinue
if (-not $gpo) {
    $gpo = New-GPO -Name $nomGpo -Comment 'Auto-enrolement des certificats (AD CS)'
    Write-Output "  + GPO creee : $nomGpo"
} else {
    Write-Output "  = GPO existante : $nomGpo"
}
$cle = 'HKLM\Software\Policies\Microsoft\Windows\CertificateServicesClient\AutoEnrollment'
Set-GPRegistryValue -Name $nomGpo -Key $cle -ValueName 'Enabled' -Type DWord -Value 1 | Out-Null
Set-GPRegistryValue -Name $nomGpo -Key $cle -ValueName 'AEPolicy' -Type DWord -Value 7 | Out-Null
$cleUtilisateur = 'HKCU\Software\Policies\Microsoft\Windows\CertificateServicesClient\AutoEnrollment'
Set-GPRegistryValue -Name $nomGpo -Key $cleUtilisateur -ValueName 'Enabled' -Type DWord -Value 1 | Out-Null
Set-GPRegistryValue -Name $nomGpo -Key $cleUtilisateur -ValueName 'AEPolicy' -Type DWord -Value 7 | Out-Null
$lien = (Get-GPInheritance -Target $base).GpoLinks | Where-Object { $_.DisplayName -eq $nomGpo }
if (-not $lien) {
    New-GPLink -Name $nomGpo -Target $base -LinkEnabled Yes | Out-Null
    Write-Output "  + GPO liee a $base"
} else {
    Write-Output "  = GPO deja liee a $base"
}
Get-GPRegistryValue -Name $nomGpo -Key $cle | Select-Object ValueName, Value | Format-Table -AutoSize | Out-String | Write-Output

Write-Output ""
Write-Output "== 5. Modèles de certificats auto-enrôlables =="
# Le DC a besoin d'un certificat d'authentification serveur (LDAPS) et les postes
# d'un certificat Computer : on verifie les droits d'enrolement/auto-enrolement.
$templates = @('KerberosAuthentication', 'Computer')
foreach ($t in $templates) {
    $obj = Get-ADObject -SearchBase "CN=Certificate Templates,CN=Public Key Services,CN=Services,CN=Configuration,$base" `
        -LDAPFilter "(cn=$t)" -Properties displayName, flags -ErrorAction SilentlyContinue
    if (-not $obj) { Write-Output "  ! modele $t introuvable"; continue }
    $droits = (Get-ADObject -Identity $obj.DistinguishedName -Properties nTSecurityDescriptor).nTSecurityDescriptor.Access |
        Where-Object { $_.ObjectType -eq [guid]'00000000-0000-0000-0000-000000000000' -and $_.AccessControlType -eq 'Allow' } |
        ForEach-Object {
            $id = try { $_.IdentityReference.Translate([System.Security.Principal.NTAccount]).Value } catch { $_.IdentityReference.Value }
            "$id=$($_.ActiveDirectoryRights)"
        }
    Write-Output "  $t ($($obj.displayName)) : $($droits -join ' | ')"
}

# Droit AutoEnroll (a05b8cc2-...) du groupe Ordinateurs du domaine sur le modele
# Machine : sans lui, l'auto-enrolement GPO n'emet pas de certificat aux postes.
$sidPostes = [System.Security.Principal.SecurityIdentifier]::new(((Get-ADDomain).DomainSID.Value) + '-515')
$dnMachine = "CN=Machine,CN=Certificate Templates,CN=Public Key Services,CN=Services,CN=Configuration,$base"
$guidAutoEnroll = [guid]'a05b8cc2-17bc-4802-a710-e7c15ab866a2'
$modeleMachine = Get-ADObject -Identity $dnMachine -Properties nTSecurityDescriptor -ErrorAction SilentlyContinue
if ($modeleMachine) {
    $acl = $modeleMachine.nTSecurityDescriptor
    $deja = $acl.Access | Where-Object {
        $_.IdentityReference -match 'S-1-5-21-.*-515$' -or
        ($_.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value -eq $sidPostes.Value -and $_.ObjectType -eq $guidAutoEnroll)
    }
    $autoDeja = $acl.Access | Where-Object {
        $_.ObjectType -eq $guidAutoEnroll -and $_.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value -eq $sidPostes.Value
    }
    if (-not $autoDeja) {
        $regle = New-Object System.DirectoryServices.ActiveDirectoryAccessRule(
            $sidPostes,
            [System.DirectoryServices.ActiveDirectoryRights]::ExtendedRight,
            [System.Security.AccessControl.AccessControlType]::Allow,
            $guidAutoEnroll)
        $acl.AddAccessRule($regle)
        Set-Acl -Path "AD:$dnMachine" -AclObject $acl
        Write-Output "  + droit AutoEnroll accorde a Ordinateurs du domaine sur le modele Machine"
    } else {
        Write-Output "  = droit AutoEnroll deja present sur le modele Machine"
    }
} else {
    Write-Output "  ! modele cn=Machine introuvable"
}

Write-Output ""
Write-Output "== 6. Application des stratégies et enrôlement du DC =="
gpupdate /force /target:computer 2>&1 | Select-Object -Last 4 | Out-String | Write-Output
certutil -pulse 2>&1 | Select-Object -Last 3 | Out-String | Write-Output
Start-Sleep -Seconds 8
$certDc = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.EnhancedKeyUsageList.ObjectId -contains '1.3.6.1.5.5.7.3.1' }
if (-not $certDc) {
    Write-Output "  Aucun certificat serveur auto-enrole, demande explicite du modele KerberosAuthentication..."
    try {
        Get-Certificate -Template KerberosAuthentication -CertStoreLocation Cert:\LocalMachine\My -ErrorAction Stop | Out-Null
    } catch {
        Write-Output "  ! Get-Certificate : $($_.Exception.Message)"
    }
    $certDc = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.EnhancedKeyUsageList.ObjectId -contains '1.3.6.1.5.5.7.3.1' }
}
$certDc | Select-Object Subject, Issuer, NotAfter, Thumbprint, @{n='EKU';e={($_.EnhancedKeyUsageList.FriendlyName) -join ', '}} |
    Format-List | Out-String | Write-Output

Write-Output "== 7. Contrôles LDAPS =="
try {
    $tcp = New-Object System.Net.Sockets.TcpClient('127.0.0.1', 636)
    Write-Output "  port 636 (LDAPS) joignable : $($tcp.Connected)"
    $tcp.Close()
} catch {
    Write-Output "  ! port 636 : $($_.Exception.Message)"
}
$caInfo = certutil -cainfo 2>&1 | Select-String -Pattern 'Nom|Name|Entreprise|Autorité|Authority' | Select-Object -First 5
$caInfo | Out-String | Write-Output
