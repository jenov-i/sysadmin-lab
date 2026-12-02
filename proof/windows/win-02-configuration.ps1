$ErrorActionPreference = "Continue"

function Section($t) { Write-Output "`n=== $t ===" }

Section "Identite avant"
$env:COMPUTERNAME
whoami
(Get-CimInstance Win32_ComputerSystem).UserName

Section "Mot de passe Administrateur"
net user Administrateur mot-de-passe-retire
net user Administrateur | Select-String "Compte actif|Le mot de passe expire|Nom d'utilisateur"

Section "Mot de passe client1"
net user client1 mot-de-passe-retire
net user client1 | Select-String "Compte actif|Le mot de passe expire|Nom d'utilisateur"

Section "Carte reseau"
$carte = Get-NetAdapter -Physical | Where-Object { $_.Status -eq "Up" } | Select-Object -First 1
$carte | Format-List Name, InterfaceIndex, Status, MacAddress
$index = $carte.InterfaceIndex

Section "Adresse IP fixe 192.168.99.22/24"
Get-NetIPAddress -InterfaceIndex $index -AddressFamily IPv4 |
    Where-Object { $_.PrefixOrigin -ne "WellKnown" } |
    Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue
Get-NetRoute -InterfaceIndex $index -DestinationPrefix "0.0.0.0/0" |
    Remove-NetRoute -Confirm:$false -ErrorAction SilentlyContinue
New-NetIPAddress -InterfaceIndex $index -IPAddress 192.168.99.22 -PrefixLength 24 -DefaultGateway 192.168.99.2
Set-DnsClientServerAddress -InterfaceIndex $index -ServerAddresses 192.168.99.2, 1.1.1.1

Section "Fuseau horaire"
Set-TimeZone -Id "W. Central Africa Standard Time"
Get-TimeZone | Format-List Id, DisplayName

Section "Bureau a distance"
Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server" -Name fDenyTSConnections -Value 0
Enable-NetFirewallRule -Name "RemoteDesktop-UserMode-In-TCP" -ErrorAction SilentlyContinue
Enable-NetFirewallRule -Name "RemoteDesktop-UserMode-In-UDP" -ErrorAction SilentlyContinue
(Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server").fDenyTSConnections

Section "Pare-feu : autoriser ICMP et RDP"
Remove-NetFirewallRule -DisplayName "Lab ICMPv4" -ErrorAction SilentlyContinue
New-NetFirewallRule -DisplayName "Lab ICMPv4" -Protocol ICMPv4 -IcmpType 8 -Direction Inbound -Action Allow | Out-Null
Get-NetFirewallRule -DisplayName "Lab ICMPv4" | Format-List DisplayName, Enabled, Direction, Action

Section "Auto-connexion client1"
$WINLOGON = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"
Set-ItemProperty -Path $WINLOGON -Name AutoAdminLogon -Value "1" -Type String
Set-ItemProperty -Path $WINLOGON -Name DefaultUserName -Value "client1" -Type String
Set-ItemProperty -Path $WINLOGON -Name DefaultDomainName -Value "." -Type String
Set-ItemProperty -Path $WINLOGON -Name DefaultPassword -Value "mot-de-passe-retire" -Type String
Get-ItemProperty -Path $WINLOGON | Select-Object AutoAdminLogon, DefaultUserName, DefaultDomainName

Section "Nom de l'ordinateur"
Rename-Computer -NewName "lab-win-02" -Force

Section "Etat final"
Get-NetIPConfiguration | Format-List InterfaceAlias, IPv4Address, IPv4DefaultGateway, DNSServer
Write-Output "FIN"
