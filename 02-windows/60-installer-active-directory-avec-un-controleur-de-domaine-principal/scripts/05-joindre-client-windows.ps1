# 05-joindre-client-windows.ps1 — joint lab-win-02 (Windows 10 Pro) au domaine
# entreprise.lab dans OU=Windows, apres bascule de son DNS client sur le DC.
$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'Stop'

$domain = 'entreprise.lab'
$dc     = '192.168.99.21'
$ou     = 'OU=Windows,OU=Postes,OU=Entreprise,DC=entreprise,DC=lab'

$cs = Get-CimInstance Win32_ComputerSystem
Write-Output "== 1. État avant jonction =="
Write-Output "hôte          : $env:COMPUTERNAME"
Write-Output "domaine actuel: $($cs.Domain) (PartOfDomain=$($cs.PartOfDomain))"
if ($cs.PartOfDomain -and $cs.Domain -eq $domain) {
    Write-Output "INFO : le poste est déjà joint à $domain — rien à faire."
    exit 0
}

Write-Output ""
Write-Output "== 2. Bascule DNS client vers le contrôleur de domaine =="
$carte = Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1
Set-DnsClientServerAddress -InterfaceAlias $carte.Name -ServerAddresses $dc
Clear-DnsClientCache
Start-Sleep -Seconds 2
$dns = (Get-DnsClientServerAddress -InterfaceAlias $carte.Name -AddressFamily IPv4).ServerAddresses -join ', '
Write-Output "carte $($carte.Name) : DNS = $dns"
$ipDc = (Resolve-DnsName "lab-win-01.$domain" -Type A -ErrorAction Stop | Where-Object Type -eq 'A' | Select-Object -First 1).IPAddress
Write-Output "Résolution lab-win-01.$domain = $ipDc"
$srv = Resolve-DnsName "_ldap._tcp.dc._msdcs.$domain" -Type SRV -ErrorAction Stop |
    Where-Object Type -eq 'SRV' | Select-Object -First 1
Write-Output "Enregistrement SRV _ldap._tcp.dc._msdcs.$domain -> $($srv.NameTarget):$($srv.Port)"

Write-Output ""
Write-Output "== 3. Jonction au domaine =="
$sec = ConvertTo-SecureString '{{ADMIN_PWD}}' -AsPlainText -Force
$cred = New-Object System.Management.Automation.PSCredential("ENTREPRISE\Administrateur", $sec)
Add-Computer -DomainName $domain -Credential $cred -OUPath $ou -Force -ErrorAction Stop
Write-Output "Jonction demandée dans : $ou"
Write-Output "Un redémarrage est nécessaire pour activer l'appartenance au domaine."
