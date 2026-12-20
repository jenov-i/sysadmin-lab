$ProgressPreference = 'SilentlyContinue'
Import-Module GroupPolicy -ErrorAction SilentlyContinue

Write-Host "=== POSTE CLIENT JOINT AU DOMAINE - lab-win-02 (Windows 10 Pro 22H2) ===" -ForegroundColor Cyan
Write-Host ""
$cs = Get-CimInstance Win32_ComputerSystem
$dns = (Get-DnsClientServerAddress -InterfaceAlias Ethernet0 -AddressFamily IPv4).ServerAddresses -join ', '
Write-Host ("Hôte         : {0}    Domaine : {1}    PartOfDomain : {2}" -f $env:COMPUTERNAME, $cs.Domain, $cs.PartOfDomain)
Write-Host ("DNS client   : {0}" -f $dns)
Write-Host ("Session      : {0}    Canal sécurisé : {1}" -f (whoami), (Test-ComputerSecureChannel))
Write-Host ""
Write-Host "--- GPO reçues par l'ordinateur ---" -ForegroundColor Yellow
$appliquees = gpresult /r /scope:computer 2>&1 | Select-String -Pattern '^\s+(Default Domain Policy|GPO-[A-Za-z-]+)\s*$' | ForEach-Object { $_.Line.Trim() } | Select-Object -Unique
foreach ($g in $appliquees) { Write-Host "   $g" }
Write-Host ""
Write-Host "--- Stratégie d'audit reçue (extrait) ---" -ForegroundColor Yellow
$int = @('{0CCE9215-69AE-11D9-BED3-505054503030}', '{0CCE9217-69AE-11D9-BED3-505054503030}', '{0CCE922B-69AE-11D9-BED3-505054503030}', '{0CCE923F-69AE-11D9-BED3-505054503030}', '{0CCE9242-69AE-11D9-BED3-505054503030}', '{0CCE9235-69AE-11D9-BED3-505054503030}')
$lignes = auditpol /get /category:* /r 2>&1
foreach ($g in $int) {
    $l = $lignes | Where-Object { $_ -like "*$g*" } | Select-Object -First 1
    if ($l) { $c = $l -split ','; Write-Host ("   {0,-46} {1}" -f $c[2], $c[4]) }
}
Write-Host ""
Write-Host "--- PKI : racine de confiance et certificat ordinateur auto-enrôlé ---" -ForegroundColor Yellow
$racine = Get-ChildItem Cert:\LocalMachine\Root | Where-Object { $_.Subject -match 'Entreprise-Lab-Root-CA' } | Select-Object -First 1
if ($racine) { Write-Host ("   Racine    : {0}  (empreinte {1})" -f $racine.Subject, $racine.Thumbprint) }
$cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Issuer -match 'Entreprise-Lab-Root-CA' } | Select-Object -First 1
if ($cert) {
    Write-Host ("   Certificat: {0}" -f $cert.Subject)
    Write-Host ("   Émetteur  : {0}" -f $cert.Issuer)
    Write-Host ("   Validité  : {0} -> {1}" -f $cert.NotBefore.ToString('dd/MM/yyyy'), $cert.NotAfter.ToString('dd/MM/yyyy'))
    Write-Host ("   EKU       : {0}" -f (($cert.EnhancedKeyUsageList.FriendlyName) -join ', '))
    Write-Host ("   Empreinte : {0}" -f $cert.Thumbprint)
}
Write-Host ""
$nb4104 = (Get-WinEvent -LogName 'Microsoft-Windows-PowerShell/Operational' -MaxEvents 80 -ErrorAction SilentlyContinue | Where-Object Id -eq 4104 | Measure-Object).Count
$nb4624 = (Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 4624 } -MaxEvents 5 -ErrorAction SilentlyContinue | Measure-Object).Count
Write-Host ("--- Journalisation : {0} événements ScriptBlock 4104 récents | événements 4624 présents : {1} ---" -f $nb4104, ($nb4624 -gt 0))
Start-Sleep -Seconds 12
