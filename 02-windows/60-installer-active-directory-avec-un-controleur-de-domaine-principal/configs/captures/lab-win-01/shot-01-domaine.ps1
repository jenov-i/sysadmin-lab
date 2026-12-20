$ProgressPreference = 'SilentlyContinue'
Import-Module ActiveDirectory, DnsServer -ErrorAction SilentlyContinue
$serveur = 'lab-win-01.entreprise.lab'
$d = Get-ADDomain -Server $serveur
$f = Get-ADForest -Server $serveur

Write-Host "=== CONTROLEUR DE DOMAINE PRINCIPAL - lab-win-01 (Windows Server 2022 Core) ===" -ForegroundColor Cyan
Write-Host ""
Write-Host ("Forêt        : {0}   (niveau {1}, racine {2})" -f $f.Name, $f.ForestMode, $f.RootDomain)
Write-Host ("Domaine      : {0}   NetBIOS {1}   niveau {2}" -f $d.DNSRoot, $d.NetBIOSName, $d.DomainMode)
Write-Host ("PDC Emulator : {0}" -f $d.PDCEmulator)
Write-Host "DNS intégré  : zone entreprise.lab + zone inverse 99.168.192.in-addr.arpa"
Write-Host "Corbeille AD : activée"
Write-Host ""
Write-Host "--- Zone DNS entreprise.lab : enregistrements A ---" -ForegroundColor Yellow
Get-DnsServerResourceRecord -ZoneName entreprise.lab -RRType A |
    Where-Object { $_.HostName -notmatch 'DomainDnsZones|ForestDnsZones' } |
    Sort-Object HostName | ForEach-Object {
        Write-Host ("   {0,-16} {1}" -f $_.HostName, $_.RecordData.IPv4Address)
    }
Write-Host ""
Write-Host "--- Enregistrements SRV (localisation du DC) ---" -ForegroundColor Yellow
foreach ($n in '_ldap._tcp.dc._msdcs', '_ldap._tcp', '_kerberos._tcp', '_kerberos._udp') {
    $r = Resolve-DnsName "$n.entreprise.lab" -Type SRV -DnsOnly -ErrorAction SilentlyContinue |
        Where-Object Type -eq 'SRV' | Select-Object -First 1
    if ($r) { Write-Host ("   {0,-24} -> {1}:{2}" -f $n, $r.NameTarget, $r.Port) }
}
Write-Host ""
Write-Host "--- Objets du domaine ---" -ForegroundColor Yellow
Write-Host "   12 OU   |   4 groupes (GG_ADMINS_IT, GG_LINUX_SSH, GG_FINANCE, GG_UTILISATEURS)"
Write-Host "   4 comptes : alice.martin, chloe.diallo, bruno.kone, svc-sauvegarde"
Get-ADComputer -Filter * -Server $serveur | Sort-Object Name | ForEach-Object {
    Write-Host ("   {0,-13} {1}" -f $_.Name, ($_.DistinguishedName -replace '^CN=[^,]+,', ''))
}
Write-Host ""
Write-Host "   Politique domaine : 12 caractères, historique 10, verrouillage 5 essais / 15 min"
Write-Host "   PSO-Admins (GG_ADMINS_IT) : 16 caractères, verrouillage 5 essais / 30 min"
Start-Sleep -Seconds 12
