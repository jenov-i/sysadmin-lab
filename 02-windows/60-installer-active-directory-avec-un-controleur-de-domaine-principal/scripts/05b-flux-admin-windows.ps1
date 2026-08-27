# 05b-flux-admin-windows.ps1 — ouvre explicitement WinRM (5985) et RDP (3389)
# sur tous les profils pare-feu. Après jonction, le profil réseau du poste passe
# en Domaine et le durcissement GPO (DefaultInboundAction=Block) bloque les flux
# d'administration si les règles natives ne couvrent pas le profil Domaine.
$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'Continue'

Write-Output "== Profils réseau et pare-feu =="
Get-NetConnectionProfile | Select-Object InterfaceAlias, NetworkCategory | Format-Table -AutoSize | Out-String | Write-Output
Get-NetFirewallProfile | Select-Object Name, Enabled, DefaultInboundAction | Format-Table -AutoSize | Out-String | Write-Output

Write-Output "== Règles natives WinRM / RDP avant =="
Get-NetFirewallRule -ErrorAction SilentlyContinue |
    Where-Object { $_.DisplayName -match 'Windows Remote Management|Bureau à distance|Remote Desktop' } |
    Select-Object DisplayName, Enabled, Profile, Action | Format-Table -AutoSize -Wrap | Out-String | Write-Output

foreach ($regle in @(
        @{ Nom = 'LAB-WinRM-5985'; Port = 5985 },
        @{ Nom = 'LAB-RDP-3389';   Port = 3389 })) {
    if (-not (Get-NetFirewallRule -DisplayName $regle.Nom -ErrorAction SilentlyContinue)) {
        New-NetFirewallRule -DisplayName $regle.Nom -Direction Inbound -Protocol TCP `
            -LocalPort $regle.Port -Action Allow -Profile Any | Out-Null
        Write-Output "  + règle créée : $($regle.Nom) (TCP $($regle.Port), tous profils)"
    } else {
        Enable-NetFirewallRule -DisplayName $regle.Nom -ErrorAction SilentlyContinue
        Write-Output "  = règle déjà présente, réactivée : $($regle.Nom)"
    }
}
# Réactiver aussi les règles natives si elles existent
Get-NetFirewallRule -ErrorAction SilentlyContinue |
    Where-Object { $_.DisplayName -match 'Windows Remote Management \(HTTP-In\)|Bureau à distance|Remote Desktop' } |
    Enable-NetFirewallRule -ErrorAction SilentlyContinue

Write-Output "== Règles LAB après =="
Get-NetFirewallRule -DisplayName 'LAB-WinRM-5985', 'LAB-RDP-3389' |
    Select-Object DisplayName, Enabled, Profile, Action, Direction | Format-Table -AutoSize | Out-String | Write-Output

Write-Output "== Services =="
Get-Service WinRM, TermService | Select-Object Name, Status, StartType | Format-Table -AutoSize | Out-String | Write-Output
Write-Output "== Écouteurs WinRM =="
winrm enumerate winrm/config/listener 2>&1 | Select-String -Pattern 'Address|Port|ListeningOn|Transport' | Out-String | Write-Output
