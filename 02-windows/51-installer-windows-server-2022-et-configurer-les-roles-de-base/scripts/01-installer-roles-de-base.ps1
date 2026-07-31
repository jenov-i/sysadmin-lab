# 01-installer-roles-de-base.ps1
# Script d'installation des rôles serveur Windows Server 2022
# Exécuter en tant qu'administrateur via PowerShell remoting (WinRM)

param(
    [switch]$IncludeTools = $true,
    [switch]$SkipAD = $false
)

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Installation des rôles serveur Windows Server 2022" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan

# Vérifier l'administrateur
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Error "Ce script doit être exécuté en tant qu'administrateur"
    exit 1
}

$dateDebut = Get-Date
Write-Host "`nDate: $dateDebut"
Write-Host ""

# Fonction pour installer un rôle
function Install-Role {
    param(
        [string]$RoleName,
        [string]$DisplayName
    )
    
    Write-Host "Installation de $DisplayName..." -ForegroundColor Yellow
    
    $feature = Get-WindowsFeature -Name $RoleName
    
    if ($feature.Installed) {
        Write-Host "  ✓ $DisplayName déjà installé" -ForegroundColor Green
        return $true
    }
    
    $params = @{
        Name = $RoleName
        WarningAction = 'SilentlyContinue'
    }
    
    if ($IncludeTools) {
        $params.IncludeManagementTools = $true
    }
    
    $result = Install-WindowsFeature @params
    
    if ($result.Success) {
        Write-Host "  ✓ $DisplayName installé avec succès" -ForegroundColor Green
        return $true
    } else {
        Write-Host "  ✗ Échec installation $DisplayName" -ForegroundColor Red
        Write-Host "  Erreur: $($result.ExitCode)" -ForegroundColor Red
        return $false
    }
}

# Installation des rôles
$results = @{}

# 1. DHCP Server
$results['DHCP'] = Install-Role -RoleName 'DHCP' -DisplayName 'Serveur DHCP'

# 2. DNS Server (nom "DNS" sur Server 2022, pas "DNS-Server")
$results['DNS'] = Install-Role -RoleName 'DNS' -DisplayName 'Serveur DNS'

# 3. AD Domain Services
if (-not $SkipAD) {
    $results['AD'] = Install-Role -RoleName 'AD-Domain-Services' -DisplayName 'Services AD DS'
}

# Vérification finale
Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "Résultats de l'installation" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan

Get-WindowsFeature DHCP, DNS | Where-Object {$_.Installed -eq $true} | ForEach-Object {
    Write-Host "  ✅ $($_.DisplayName)" -ForegroundColor Green
}

if (-not $SkipAD) {
    Get-WindowsFeature AD-Domain-Services | Where-Object {$_.Installed -eq $true} | ForEach-Object {
        Write-Host "  ✅ $($_.DisplayName)" -ForegroundColor Green
    }
}

# Services associés
Write-Host "`nServices associés :" -ForegroundColor Yellow
$services = @('DHCPServer', 'DNS')
foreach ($svc in $services) {
    try {
        $status = (Get-Service -Name $svc -ErrorAction Stop).Status
        $color = if ($status -eq 'Running') { 'Green' } else { 'Yellow' }
        Write-Host "  $svc : $status" -ForegroundColor $color
    } catch {
        Write-Host "  $svc : Non trouvé" -ForegroundColor Gray
    }
}

# Durée totale
$dateFin = Get-Date
$duree = $dateFin - $dateDebut
Write-Host "`nDurée totale: $($duree.Minutes)m $($duree.Seconds)s" -ForegroundColor Cyan
Write-Host "Script terminé avec succès" -ForegroundColor Green