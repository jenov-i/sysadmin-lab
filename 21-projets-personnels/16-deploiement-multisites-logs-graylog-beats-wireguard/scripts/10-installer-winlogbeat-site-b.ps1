# Site B (winserv25, Windows Server 2025) : installation du service Winlogbeat,
# test de configuration/connexion et règle de pare-feu entrante/sortante.
# Source : mémoire ESGAE 2025-2026, pages 53-55. Prérequis : Winlogbeat extrait dans
# C:\winlogbeat et configs\winlogbeat.yml copié en C:\winlogbeat\winlogbeat.yml.
# La commande doit être lancée dans PowerShell en administrateur sur winserv25.
$ErrorActionPreference = 'Stop'

Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
Set-Location 'C:\winlogbeat'

.\winlogbeat.exe test config -e
.\winlogbeat.exe test output
.\install-service-winlogbeat.ps1

Start-Service winlogbeat
Set-Service -Name winlogbeat -StartupType Automatic
Get-Service winlogbeat

if (-not (Get-NetFirewallRule -DisplayName 'Winlogbeat outbound' -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -DisplayName 'Winlogbeat outbound' -Direction Outbound `
        -Program 'C:\winlogbeat\winlogbeat.exe' -Action Allow | Out-Null
}
Get-NetFirewallRule -DisplayName 'Winlogbeat outbound'

Get-Content 'C:\ProgramData\winlogbeat\logs\winlogbeat' -Tail 50
Get-Content 'C:\ProgramData\winlogbeat\logs\winlogbeat' | Select-String 'ERROR'
