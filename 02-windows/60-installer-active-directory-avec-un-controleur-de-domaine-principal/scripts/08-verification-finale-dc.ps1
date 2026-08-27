# 08-verification-finale-dc.ps1 — état final consolidé du contrôleur de domaine
# lab-win-01 : AD DS, PKI, GPO (audit + durcissement + PKI), écouteurs, preuves
# d'audit effectif et inventaire des objets du domaine.
$ProgressPreference = 'SilentlyContinue'
Import-Module ActiveDirectory, GroupPolicy, DnsServer -ErrorAction SilentlyContinue

Write-Output "===== VÉRIFICATION FINALE lab-win-01.entreprise.lab ($(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')) ====="

Write-Output ""
Write-Output "== 1. Forêt et domaine =="
$dom = Get-ADDomain
$foret = Get-ADForest
Write-Output "Forêt              : $($foret.Name) (niveau $($foret.ForestMode), racine $($foret.RootDomain))"
Write-Output "Domaine            : $($dom.DNSRoot) / NetBIOS $($dom.NetBIOSName) / niveau $($dom.DomainMode)"
Write-Output "PDC Emulator       : $($dom.PDCEmulator)"
Write-Output "DNS intégré        : zone $($dom.DNSRoot) ; enregistrement SOA $(($dom.DistinguishedName -replace 'DC=entreprise,DC=lab','entreprise.lab'))"
Write-Output "Corbeille AD       : $((Get-ADOptionalFeature -Filter { Name -like 'Recycle Bin*' }).EnabledScopes.Count -gt 0)"
nltest /dsgetdc:entreprise.lab 2>&1 | Select-Object -First 5 | Out-String | Write-Output

Write-Output ""
Write-Output "== 2. Santé du contrôleur de domaine =="
$diag = dcdiag /q 2>&1 | Out-String
$lignesDiag = ($diag -split "`r?`n") | Where-Object { $_.Trim() -ne '' }
Write-Output "dcdiag /q : $($lignesDiag.Count) ligne(s) (0 = aucun échec ; sinon événements historiques)"
$lignesDiag | Select-Object -First 12 | ForEach-Object { Write-Output "  $_" }

Write-Output ""
Write-Output "== 3. Inventaire des objets AD =="
Write-Output "OU enfants directs de DC=entreprise,DC=lab : $((Get-ADOrganizationalUnit -Filter * -SearchBase 'DC=entreprise,DC=lab' -SearchScope OneLevel | Measure-Object).Count) (Domain Controllers + Entreprise ; 12 OU au total sous Entreprise)"
Get-ADOrganizationalUnit -Filter * -SearchBase 'DC=entreprise,DC=lab' | Sort-Object DistinguishedName | ForEach-Object { $_.DistinguishedName -replace 'DC=entreprise,DC=lab','' }
Write-Output "-- Groupes de sécurité --"
Get-ADGroup -Filter { GroupCategory -eq 'Security' } -Properties Members | Sort-Object Name | ForEach-Object {
    Write-Output ("  {0,-18} membres : {1}" -f $_.Name, (($_.Members | ForEach-Object { (Get-ADObject $_ -Properties SamAccountName).SamAccountName }) -join ', '))
}
Write-Output "-- Comptes utilisateurs --"
Get-ADUser -Filter * -Properties LastLogonDate, PasswordNeverExpires, MemberOf | Sort-Object SamAccountName | ForEach-Object {
    Write-Output ("  {0,-16} OU={1,-40} groupes={2}" -f $_.SamAccountName, ($_.DistinguishedName -replace '^CN=[^,]+,',''), (($_.MemberOf | ForEach-Object { (Get-ADObject $_ -Properties SamAccountName).SamAccountName }) -join ','))
}
Write-Output "-- Ordinateurs joints --"
Get-ADComputer -Filter * -Properties OperatingSystem, IPv4Address, Created, LastLogonDate | Sort-Object Name | ForEach-Object {
    Write-Output ("  {0,-14} OU={1,-42} OS={2} IP={3} cree={4}" -f $_.Name, ($_.DistinguishedName -replace '^CN=[^,]+,',''), $_.OperatingSystem, $_.IPv4Address, $_.Created)
}
Write-Output "-- PSO et politique de mots de passe --"
$pso = Get-ADFineGrainedPasswordPolicy -Filter *
foreach ($p in $pso) {
    $sujets = (Get-ADFineGrainedPasswordPolicySubject $p.Name | ForEach-Object { $_.SamAccountName }) -join ', '
    Write-Output "  PSO $($p.Name) : longueur $($p.MinPasswordLength), verrouillage $($p.LockoutThreshold) essais / $($p.LockoutDuration), appliquée à $sujets"
}
$pp = Get-ADDefaultDomainPasswordPolicy
Write-Output "  Politique domaine : longueur $($pp.MinPasswordLength), historique $($pp.PasswordHistoryCount), verrouillage $($pp.LockoutThreshold) essais / $($pp.LockoutDuration)"

Write-Output ""
Write-Output "== 4. PKI (AD CS) =="
Get-Service CertSvc | Select-Object Name, Status, StartType | Format-Table -AutoSize | Out-String | Write-Output
Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Services\CertSvc\Configuration' | Where-Object { $_.PSChildName -notmatch 'Policy$' } | ForEach-Object {
    Write-Output "  CA : $($_.PSChildName)"
}
Write-Output "-- Certificats ordinateur émis par Entreprise-Lab-Root-CA --"
Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Issuer -match 'Entreprise-Lab-Root-CA' } |
    Select-Object Subject, Issuer, NotBefore, NotAfter, Thumbprint,
        @{n = 'EKU'; e = { ($_.EnhancedKeyUsageList.FriendlyName) -join ', ' } } |
    Format-List | Out-String | Write-Output
Write-Output "-- Racine publiée dans le magasin Root --"
Get-ChildItem Cert:\LocalMachine\Root | Where-Object { $_.Subject -match 'Entreprise-Lab-Root-CA' } |
    Select-Object Subject, Thumbprint, NotAfter | Format-List | Out-String | Write-Output
Write-Output "-- AutoEnroll (a05b8cc2...) accordé au groupe Ordinateurs du domaine sur le modèle Machine --"
$dnMachine = "CN=Machine,CN=Certificate Templates,CN=Public Key Services,CN=Services,CN=Configuration,DC=entreprise,DC=lab"
$m = Get-ADObject -Identity $dnMachine -Properties nTSecurityDescriptor
$m.nTSecurityDescriptor.Access | Where-Object { $_.ObjectType -eq [guid]'a05b8cc2-17bc-4802-a710-e7c15ab866a2' } | ForEach-Object {
    $sid = try { $_.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value } catch { $_.IdentityReference.Value }
    Write-Output "  ACE : $sid ($($_.AccessControlType) $($_.ActiveDirectoryRights))"
}
Write-Output "-- Modèles publiés par la CA --"
(Get-ADObject -SearchBase "CN=Enrollment Services,CN=Public Key Services,CN=Services,CN=Configuration,DC=entreprise,DC=lab" -LDAPFilter '(objectClass=pKIEnrollmentService)' -Properties certificateTemplates).certificateTemplates -join ', ' | Write-Output

Write-Output ""
Write-Output "== 5. Stratégies de groupe =="
Get-GPO -All | Sort-Object DisplayName | Select-Object DisplayName, Id, GpoStatus, @{n = 'Version'; e = { "$($_.Computer.DSVersion).$($_.Computer.SysvolVersion)" }}, ModificationTime | Format-Table -AutoSize | Out-String | Write-Output
Write-Output "-- Liens (gpLink) --"
foreach ($dn in @('DC=entreprise,DC=lab', 'OU=Domain Controllers,DC=entreprise,DC=lab')) {
    $o = Get-ADObject -Identity $dn -Properties gpLink
    Write-Output "$dn :"
    (($o.gpLink -split '\]\[' | ForEach-Object { $_ -replace '^\[', '' -replace '\]$', '' }) | ForEach-Object {
        $p = $_ -split ';'
        if ($p[0] -match 'cn=\{([^}]+)\}') { $guid = $Matches[1] } else { $guid = $p[0] }
        $nom = try { (Get-GPO -Guid $guid).DisplayName } catch { "GUID $guid introuvable" }
        "  $nom (ordre de liaison $($p[1]))"
    }) | Write-Output
}
Write-Output "-- GPO-Audit-Avance : extension CSE et version --"
$gAudit = Get-GPO -Name 'GPO-Audit-Avance'
$oAudit = Get-ADObject -Identity $gAudit.Path -Properties gPCMachineExtensionNames, versionNumber
Write-Output "versionNumber AD   : $($oAudit.versionNumber)"
Write-Output "gPCMachineExtensionNames : $($oAudit.gPCMachineExtensionNames)"
$idAudit = '{' + $gAudit.Id.ToString().ToUpper() + '}'
$csvSysvol = "C:\Windows\SYSVOL\domain\Policies\$idAudit\Machine\Microsoft\Windows NT\Audit\audit.csv"
Write-Output "audit.csv SYSVOL   : $(Test-Path $csvSysvol) ($((Get-Item $csvSysvol -ErrorAction SilentlyContinue).Length) octets, modifié $((Get-Item $csvSysvol -ErrorAction SilentlyContinue).LastWriteTime))"
Write-Output "-- audit.csv (extrait) --"
Get-Content $csvSysvol -ErrorAction SilentlyContinue | Select-Object -First 5 | ForEach-Object { Write-Output "  $_" }
Write-Output "-- audit.csv local appliqué --"
Get-Content 'C:\Windows\security\audit\audit.csv' -ErrorAction SilentlyContinue | Select-Object -First 5 | ForEach-Object { Write-Output "  $_" }

Write-Output ""
Write-Output "== 6. Stratégie d'audit effective (auditpol) =="
$guids = '0CCE9215','0CCE9216','0CCE9217','0CCE921B','0CCE923F','0CCE9242','0CCE9240','0CCE922B','0CCE922F','0CCE9230','0CCE9235','0CCE9237','0CCE923C','0CCE9210','0CCE9211','0CCE9212'
$lignes = auditpol /get /category:* /r 2>&1
$lignes | Where-Object { $_ -match '\{0CCE92(15|16|17|1B|3F|42|40|2B|2F|30|35|37|3C|10|11|12)-' } | ForEach-Object {
    $c = $_ -split '","'
    if ($c.Count -ge 5) {
        Write-Output ("  {0,-52} {1}" -f ($c[2] -replace '^"', ''), ($c[4] -replace '^"', ''))
    } else { Write-Output "  $_" }
}

Write-Output ""
Write-Output "== 7. Paramètres de durcissement appliqués =="
$regards = @(
    @{ Cle = 'HKLM:\Software\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging'; Noms = 'EnableScriptBlockLogging' },
    @{ Cle = 'HKLM:\Software\Policies\Microsoft\Windows\PowerShell\ModuleLogging'; Noms = 'EnableModuleLogging' },
    @{ Cle = 'HKLM:\Software\Policies\Microsoft\Windows Defender'; Noms = 'DisableAntiSpyware' },
    @{ Cle = 'HKLM:\Software\Policies\Microsoft\Windows Defender\Real-Time Protection'; Noms = 'DisableRealtimeMonitoring','DisableBehaviorMonitoring','DisableScriptScanning' },
    @{ Cle = 'HKLM:\Software\Policies\Microsoft\Windows Defender\Signature Updates'; Noms = 'ForceUpdateFromMU' },
    @{ Cle = 'HKLM:\Software\Policies\Microsoft\Windows Defender'; Noms = 'PUAProtection' },
    @{ Cle = 'HKLM:\Software\Policies\Microsoft\WindowsFirewall\DomainProfile'; Noms = 'EnableFirewall','DefaultInboundAction','DefaultOutboundAction' },
    @{ Cle = 'HKLM:\Software\Policies\Microsoft\WindowsFirewall\PrivateProfile'; Noms = 'EnableFirewall','DefaultInboundAction','DefaultOutboundAction' },
    @{ Cle = 'HKLM:\Software\Policies\Microsoft\WindowsFirewall\PublicProfile'; Noms = 'EnableFirewall','DefaultInboundAction','DefaultOutboundAction' },
    @{ Cle = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\System'; Noms = 'InactivityTimeoutSecs' },
    @{ Cle = 'HKLM:\Software\Policies\Microsoft\Windows NT\DNSClient'; Noms = 'EnableMulticast' },
    @{ Cle = 'HKLM:\Software\Policies\Microsoft\Windows NT\Terminal Services'; Noms = 'fDenyTSConnections','UserAuthentication' },
    @{ Cle = 'HKLM:\Software\Policies\Microsoft\Windows\CertificateServicesClient\AutoEnrollment'; Noms = 'Enabled','AEPolicy' }
)
foreach ($r in $regards) {
    if (Test-Path $r.Cle) {
        $p = Get-ItemProperty $r.Cle
        $vals = foreach ($n in $r.Noms) { if ($null -ne $p.$n) { "$n=$($p.$n)" } }
        Write-Output ("  {0} : {1}" -f ($r.Cle -replace '^HKLM:\\', ''), ($vals -join ', '))
    } else {
        Write-Output ("  {0} : ABSENT" -f ($r.Cle -replace '^HKLM:\\', ''))
    }
}

Write-Output ""
Write-Output "== 8. RSoP : stratégies appliquées au contrôleur =="
gpresult /r /scope:computer 2>&1 | Select-String -Pattern 'Stratégie de groupe appliquée|Objets Stratégie de groupe appliqués|GPO-|Default Domain' | Select-Object -First 12 | ForEach-Object { Write-Output "  $($_.Line.Trim())" }

Write-Output ""
Write-Output "== 9. Écouteurs réseau du DC =="
Get-NetTCPConnection -State Listen | Where-Object { $_.LocalPort -in 53, 88, 135, 389, 445, 464, 636, 3268, 3269, 3389, 5985 } |
    Sort-Object LocalPort | Select-Object LocalAddress, LocalPort, @{n = 'Service'; e = { $pid2 = $_.OwningProcess; if ($pid2 -eq 4) { 'System' } else { (Get-Process -Id $pid2 -ErrorAction SilentlyContinue).ProcessName } } } |
    Format-Table -AutoSize | Out-String | Write-Output
Get-NetFirewallProfile | Select-Object Name, Enabled, DefaultInboundAction, DefaultOutboundAction | Format-Table -AutoSize | Out-String | Write-Output

Write-Output ""
Write-Output "== 10. Preuves d'audit effectif dans le journal Security (60 dernières minutes) =="
$depuis = (Get-Date).AddMinutes(-60)
$secu = Get-WinEvent -FilterHashtable @{ LogName = 'Security'; StartTime = $depuis } -ErrorAction SilentlyContinue
Write-Output "Événements Security depuis $($depuis.ToString('HH:mm')) : $($secu.Count)"
$interet = 4624, 4625, 4634, 4648, 4672, 4688, 4720, 4722, 4725, 4728, 4732, 4756, 4767, 4768, 4769, 4771, 4776, 5136
$secu | Group-Object Id | Where-Object { $_.Name -in $interet } | Sort-Object { [int]$_.Name } | ForEach-Object {
    Write-Output ("  {0} : {1} événement(s)" -f $_.Name, $_.Count)
}
Write-Output "-- Derniers 4768 (TGT Kerberos délivrés) --"
$secu | Where-Object Id -eq 4768 | Select-Object -First 3 | ForEach-Object {
    $x = [xml]$_.ToXml()
    $data = @{}; $x.Event.EventData.Data | ForEach-Object { $data[$_.Name] = $_.'#text' }
    Write-Output "  $($_.TimeCreated.ToString('HH:mm:ss')) compte=$($data.TargetUserName)@$($data.TargetDomainName) IP=$($data.IpAddress) résultat=$($data.Status)"
}
Write-Output "-- Derniers 4688 (créations de processus) --"
$secu | Where-Object Id -eq 4688 | Select-Object -First 3 | ForEach-Object {
    $x = [xml]$_.ToXml()
    $data = @{}; $x.Event.EventData.Data | ForEach-Object { $data[$_.Name] = $_.'#text' }
    Write-Output "  $($_.TimeCreated.ToString('HH:mm:ss')) processus=$($data.NewProcessName) créateur=$($data.SubjectUserName)"
}
Write-Output "-- Derniers 4624 (ouvertures de session) --"
$secu | Where-Object Id -eq 4624 | Select-Object -First 3 | ForEach-Object {
    $x = [xml]$_.ToXml()
    $data = @{}; $x.Event.EventData.Data | ForEach-Object { $data[$_.Name] = $_.'#text' }
    Write-Output "  $($_.TimeCreated.ToString('HH:mm:ss')) compte=$($data.TargetUserName) type=$($data.LogonType) IP=$($data.IpAddress)"
}

Write-Output ""
Write-Output "== 11. Zone DNS entreprise.lab =="
Get-DnsServerResourceRecord -ZoneName 'entreprise.lab' -RRType A -ErrorAction SilentlyContinue |
    Select-Object HostName, @{n = 'IP'; e = { $_.RecordData.IPv4Address } } | Format-Table -AutoSize | Out-String | Write-Output
Get-DnsServerResourceRecord -ZoneName 'entreprise.lab' -RRType Srv -ErrorAction SilentlyContinue |
    Where-Object { $_.HostName -match '_ldap|_kerberos' } |
    Select-Object HostName, @{n = 'Cible'; e = { "$($_.RecordData.DomainName):$($_.RecordData.Port)" } } | Format-Table -AutoSize | Out-String | Write-Output
Write-Output "-- Zone inverse 99.168.192.in-addr.arpa --"
Get-DnsServerResourceRecord -ZoneName '99.168.192.in-addr.arpa' -RRType PTR -ErrorAction SilentlyContinue |
    Select-Object HostName, @{n = 'Cible'; e = { $_.RecordData.PtrDomainName } } | Sort-Object HostName | Format-Table -AutoSize | Out-String | Write-Output

Write-Output "===== FIN VÉRIFICATION FINALE · $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ====="
