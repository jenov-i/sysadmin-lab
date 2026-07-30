# install-roles.ps1 - Configuration paramétrable pour l'installation des rôles serveur
# Ce fichier peut être chargé avant exécution

param(
    [string]$ComputerName = "lab-win-01",
    [string]$IPAddress = "192.168.99.21",
    [array]$Roles = @("DHCP", "DNS", "AD-Domain-Services"),
    [bool]$InstallTools = $true,
    [bool]$AutoReboot = $false
)

# Journal des actions
$LogFile = "C:\Temp\install-roles.log"
"=== Installation rôles serveur - $ComputerName ===" | Out-File $LogFile
"Date: $(Get-Date)" | Out-File $LogFile -Append

# Configuration réseau statique
# Set-NetIPInterface -InterfaceAlias "Ethernet" -Dhcp Disabled
# New-NetIPAddress -InterfaceAlias "Ethernet" -IPAddress $IPAddress -PrefixLength 24 -DefaultGateway "192.168.99.2"
# Set-DnsClientServerAddress -InterfaceAlias "Ethernet" -ServerAddresses "192.168.99.2","8.8.8.8"

# Journal des installations
function Log-Installation {
    param([string]$Role, [bool]$Success)
    $status = if ($Success) { "✓ OK" } else { "✗ NOK" }
    "$status $Role" | Out-File $LogFile -Append
}

Write-Host "Configuration chargée pour : $ComputerName"