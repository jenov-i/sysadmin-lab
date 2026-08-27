# 02-structure-ad.ps1 — structure d'annuaire, comptes, politiques, DNS de l'entreprise.
$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory, DnsServer

$domain = 'entreprise.lab'
$base   = 'DC=entreprise,DC=lab'

# Get-ADOrganizationalUnit -Identity leve une exception non supprimable par
# -ErrorAction SilentlyContinue (objet introuvable) : on teste via try/catch.
function Existe-ADObjet {
    param([string]$Dn)
    try { Get-ADObject -Identity $Dn -ErrorAction Stop | Out-Null; return $true }
    catch { return $false }
}

Write-Output "== 1. Client DNS du DC et redirecteur =="
$carte = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name
Set-DnsClientServerAddress -InterfaceAlias $carte -ServerAddresses 192.168.99.21
if (-not ((Get-DnsServerForwarder).IPAddress -contains '1.1.1.1')) {
    Add-DnsServerForwarder -IPAddress 1.1.1.1 | Out-Null
}
Clear-DnsClientCache
Write-Output "carte $carte : DNS = $((Get-DnsClientServerAddress -InterfaceAlias $carte -AddressFamily IPv4).ServerAddresses -join ', ')"
Write-Output "redirecteur : $((Get-DnsServerForwarder).IPAddress -join ', ')"

Write-Output ""
Write-Output "== 2. Corbeille Active Directory =="
if (-not (Get-ADOptionalFeature -Filter "Name -eq 'Recycle Bin Feature'" | Where-Object { $_.EnabledScopes })) {
    Enable-ADOptionalFeature -Identity 'Recycle Bin Feature' -Scope ForestOrConfigurationSet -Target $domain -Confirm:$false
}
$corbeille = Get-ADOptionalFeature -Filter "Name -eq 'Recycle Bin Feature'"
Write-Output "Recycle Bin : $($corbeille.EnabledScopes -join ', ')"

Write-Output ""
Write-Output "== 3. Unités d'organisation =="
$ous = @(
    @{ Name = 'Entreprise';   Path = $base },
    @{ Name = 'Direction';    Path = "OU=Entreprise,$base" },
    @{ Name = 'Informatique'; Path = "OU=Entreprise,$base" },
    @{ Name = 'Admins';       Path = "OU=Informatique,OU=Entreprise,$base" },
    @{ Name = 'Services';     Path = "OU=Informatique,OU=Entreprise,$base" },
    @{ Name = 'Finance';      Path = "OU=Entreprise,$base" },
    @{ Name = 'Postes';       Path = "OU=Entreprise,$base" },
    @{ Name = 'Windows';      Path = "OU=Postes,OU=Entreprise,$base" },
    @{ Name = 'Linux';        Path = "OU=Postes,OU=Entreprise,$base" },
    @{ Name = 'Serveurs';     Path = "OU=Entreprise,$base" },
    @{ Name = 'Groupes';      Path = "OU=Entreprise,$base" }
)
foreach ($ou in $ous) {
    $dn = "OU=$($ou.Name),$($ou.Path)"
    if (-not (Existe-ADObjet $dn)) {
        New-ADOrganizationalUnit -Name $ou.Name -Path $ou.Path -ProtectedFromAccidentalDeletion $true
        Write-Output "  + $dn"
    } else {
        Write-Output "  = $dn (deja presente)"
    }
}

Write-Output ""
Write-Output "== 4. Groupes de sécurité =="
$cheminGroupes = "OU=Groupes,OU=Entreprise,$base"
$groupes = @(
    @{ Nom = 'GG_ADMINS_IT';   Desc = 'Administrateurs infrastructure Windows et Linux' },
    @{ Nom = 'GG_LINUX_SSH';   Desc = 'Comptes autorises en SSH sur les serveurs Linux joints' },
    @{ Nom = 'GG_FINANCE';     Desc = 'Equipe finance' },
    @{ Nom = 'GG_UTILISATEURS'; Desc = 'Utilisateurs standards du domaine' }
)
foreach ($g in $groupes) {
    if (-not (Get-ADGroup -Filter "Name -eq '$($g.Nom)'" -ErrorAction SilentlyContinue)) {
        New-ADGroup -Name $g.Nom -SamAccountName $g.Nom -GroupScope Global -GroupCategory Security `
            -Path $cheminGroupes -Description $g.Desc
        Write-Output "  + $($g.Nom)"
    }
}

Write-Output ""
Write-Output "== 5. Comptes utilisateurs et de service =="
function Nouveau-CompteAD {
    param($Sam, $Prenom, $Nom, $Chemin, $Pwd, $Groupes, $Desc, [switch]$Service)
    $sec = ConvertTo-SecureString $Pwd -AsPlainText -Force
    $existe = Get-ADUser -Filter "SamAccountName -eq '$Sam'" -ErrorAction SilentlyContinue
    if ($existe) {
        Set-ADAccountPassword -Identity $Sam -Reset -NewPassword $sec
        Set-ADUser -Identity $Sam -Enabled $true -ChangePasswordAtLogon $false
        if ($Service) { Set-ADUser -Identity $Sam -PasswordNeverExpires $true }
    } else {
        $params = @{
            Name = "$Prenom $Nom"; SamAccountName = $Sam; UserPrincipalName = "$Sam@$domain"
            GivenName = $Prenom; Surname = $Nom; DisplayName = "$Prenom $Nom"
            Path = $Chemin; AccountPassword = $sec; Enabled = $true
            ChangePasswordAtLogon = $false; Description = $Desc
        }
        if ($Service) { $params['PasswordNeverExpires'] = $true }
        New-ADUser @params
    }
    foreach ($grp in $Groupes) {
        Add-ADGroupMember -Identity $grp -Members $Sam -ErrorAction SilentlyContinue
    }
    Write-Output "  + $Sam ($Prenom $Nom) dans $Chemin"
}

Nouveau-CompteAD -Sam 'alice.martin' -Prenom 'Alice' -Nom 'Martin' `
    -Chemin "OU=Admins,OU=Informatique,OU=Entreprise,$base" -Pwd '{{ALICE_PWD}}' `
    -Groupes @('GG_ADMINS_IT', 'Admins du domaine') -Desc 'Administratrice infrastructure'
Nouveau-CompteAD -Sam 'chloe.diallo' -Prenom 'Chloe' -Nom 'Diallo' `
    -Chemin "OU=Informatique,OU=Entreprise,$base" -Pwd '{{CHLOE_PWD}}' `
    -Groupes @('GG_LINUX_SSH', 'GG_UTILISATEURS') -Desc 'Ingenieure systemes Linux'
Nouveau-CompteAD -Sam 'bruno.kone' -Prenom 'Bruno' -Nom 'Kone' `
    -Chemin "OU=Finance,OU=Entreprise,$base" -Pwd '{{BRUNO_PWD}}' `
    -Groupes @('GG_FINANCE', 'GG_UTILISATEURS') -Desc 'Controleur financier'
Nouveau-CompteAD -Sam 'svc-sauvegarde' -Prenom 'Service' -Nom 'Sauvegarde' `
    -Chemin "OU=Services,OU=Informatique,OU=Entreprise,$base" -Pwd '{{SVC_PWD}}' `
    -Groupes @() -Desc 'Compte de service sauvegarde (non privilegie)' -Service

Write-Output ""
Write-Output "== 6. Politiques de mots de passe =="
Set-ADDefaultDomainPasswordPolicy -Identity $domain `
    -MinPasswordLength 12 -PasswordHistoryCount 10 -ComplexityEnabled $true `
    -LockoutThreshold 5 -LockoutObservationWindow (New-TimeSpan -Minutes 15) `
    -LockoutDuration (New-TimeSpan -Minutes 15) -MaxPasswordAge (New-TimeSpan -Days 90) `
    -MinPasswordAge (New-TimeSpan -Days 1) -ReversibleEncryptionEnabled $false
Write-Output "Politique de domaine : 12 caracteres, historique 10, verrouillage 5 essais / 15 min"

if (-not (Get-ADFineGrainedPasswordPolicy -Filter "Name -eq 'PSO-Admins'" -ErrorAction SilentlyContinue)) {
    New-ADFineGrainedPasswordPolicy -Name 'PSO-Admins' -Precedence 10 -MinPasswordLength 16 `
        -PasswordHistoryCount 24 -ComplexityEnabled $true -LockoutThreshold 5 `
        -LockoutObservationWindow (New-TimeSpan -Minutes 15) -LockoutDuration (New-TimeSpan -Minutes 30) `
        -MinPasswordAge (New-TimeSpan -Days 1) -MaxPasswordAge (New-TimeSpan -Days 60) `
        -ReversibleEncryptionEnabled $false `
        -Description 'Politique renforcee pour les administrateurs (GG_ADMINS_IT)' | Out-Null
}
Add-ADFineGrainedPasswordPolicySubject -Identity 'PSO-Admins' -Subjects 'GG_ADMINS_IT' -ErrorAction SilentlyContinue
$pso = Get-ADFineGrainedPasswordPolicy -Filter "Name -eq 'PSO-Admins'"
Write-Output "PSO-Admins : $($pso.MinPasswordLength) caracteres, historique $($pso.PasswordHistoryCount), precedence $($pso.Precedence)"
Write-Output "PSO appliquee a : $((Get-ADFineGrainedPasswordPolicySubject -Identity 'PSO-Admins').Name -join ', ')"

Write-Output ""
Write-Output "== 7. Zone inverse et enregistrements DNS =="
if (-not (Get-DnsServerZone -Name '99.168.192.in-addr.arpa' -ErrorAction SilentlyContinue)) {
    Add-DnsServerPrimaryZone -NetworkID '192.168.99.0/24' -ReplicationScope 'Domain' | Out-Null
    Write-Output "  + zone inverse 99.168.192.in-addr.arpa"
}
$enregistrements = @(
    @{ Nom = 'dc01';         IP = '192.168.99.21'; PTR = $true  },
    @{ Nom = 'lab-win-01';   IP = '192.168.99.21'; PTR = $false },
    @{ Nom = 'lab-linux-01'; IP = '192.168.99.11'; PTR = $true  },
    @{ Nom = 'lab-linux-02'; IP = '192.168.99.12'; PTR = $true  },
    @{ Nom = 'lab-linux-03'; IP = '192.168.99.13'; PTR = $true  },
    @{ Nom = 'lab-linux-04'; IP = '192.168.99.14'; PTR = $true  },
    @{ Nom = 'lab-win-02';   IP = '192.168.99.22'; PTR = $true  }
)
foreach ($r in $enregistrements) {
    $existant = Get-DnsServerResourceRecord -ZoneName $domain -Name $r.Nom -RRType A -ErrorAction SilentlyContinue
    if (-not $existant) {
        if ($r.PTR) {
            try {
                Add-DnsServerResourceRecordA -ZoneName $domain -Name $r.Nom -IPv4Address $r.IP -CreatePtr -ErrorAction Stop | Out-Null
            } catch {
                Add-DnsServerResourceRecordA -ZoneName $domain -Name $r.Nom -IPv4Address $r.IP | Out-Null
            }
        } else {
            Add-DnsServerResourceRecordA -ZoneName $domain -Name $r.Nom -IPv4Address $r.IP | Out-Null
        }
        Write-Output "  + $($r.Nom) A $($r.IP)"
    } else {
        Write-Output "  = $($r.Nom) deja present"
    }
}
# PTR du DC vers son alias dc01 (le PTR existant pointe sur lab-win-01)
$ptr21 = Get-DnsServerResourceRecord -ZoneName '99.168.192.in-addr.arpa' -Name '21' -RRType Ptr -ErrorAction SilentlyContinue
if (-not ($ptr21 | Where-Object { $_.RecordData.PtrDomainName -match '^dc01\.' })) {
    try {
        Add-DnsServerResourceRecordPtr -ZoneName '99.168.192.in-addr.arpa' -Name '21' `
            -PtrDomainName 'dc01.entreprise.lab.' -ErrorAction Stop | Out-Null
        Write-Output "  + PTR 192.168.99.21 -> dc01.entreprise.lab"
    } catch {
        Write-Output "  ! PTR dc01 deja existant"
    }
}

Write-Output ""
Write-Output "== 8. Contrôles rapides =="
Resolve-DnsName dc01.entreprise.lab -Type A -ErrorAction SilentlyContinue |
    Select-Object Name, Type, IPAddress | Format-Table -AutoSize | Out-String | Write-Output
Resolve-DnsName lab-linux-01.entreprise.lab -Type A -ErrorAction SilentlyContinue |
    Select-Object Name, Type, IPAddress | Format-Table -AutoSize | Out-String | Write-Output
Write-Output "OU totales    : $((Get-ADOrganizationalUnit -Filter * | Measure-Object).Count)"
Write-Output "Groupes total : $((Get-ADGroup -Filter * | Measure-Object).Count)"
Write-Output "Comptes total : $((Get-ADUser -Filter * | Measure-Object).Count)"
