# 01-promouvoir-dc.ps1 — promeut lab-win-01 en premier contrôleur de domaine
# de la nouvelle forêt entreprise.lab (DNS intégré).
$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'Stop'
Import-Module ADDSDeployment

$domain  = 'entreprise.lab'
$netbios = 'ENTREPRISE'

Write-Output "== État avant promotion =="
Write-Output "hôte        : $env:COMPUTERNAME"
Write-Output "domaine     : $((Get-CimInstance Win32_ComputerSystem).Domain)"
Write-Output "rôle AD DS  : $((Get-WindowsFeature AD-Domain-Services).Installed)"

if ((Get-CimInstance Win32_ComputerSystem).Domain -eq $domain -and
    (Get-Service NTDS -ErrorAction SilentlyContinue).Status -eq 'Running') {
    Write-Output "INFO : $env:COMPUTERNAME est déjà DC de $domain — rien à faire."
    exit 0
}

# Mot de passe DSRM généré localement, jamais affiché ni journalisé.
$caracteres = (48..57) + (65..90) + (97..122)
$dsrm = -join ($caracteres | Get-Random -Count 28 | ForEach-Object { [char]$_ }) + 'aZ9!'
$dsrmSecurise = ConvertTo-SecureString $dsrm -AsPlainText -Force

Write-Output ""
Write-Output "== Promotion : nouvelle forêt $domain (NetBIOS $netbios, niveau Win2016) =="
try {
    Install-ADDSForest `
        -DomainName $domain `
        -DomainNetbiosName $netbios `
        -ForestMode WinThreshold `
        -DomainMode WinThreshold `
        -InstallDns:$true `
        -DatabasePath 'C:\Windows\NTDS' `
        -LogPath 'C:\Windows\NTDS' `
        -SysvolPath 'C:\Windows\SYSVOL' `
        -SafeModeAdministratorPassword $dsrmSecurise `
        -NoRebootOnCompletion:$false `
        -Force
    Write-Output "Promotion terminée ; redémarrage automatique en cours."
} catch {
    Write-Output "Promotion interrompue par le redémarrage : $($_.Exception.Message)"
}
