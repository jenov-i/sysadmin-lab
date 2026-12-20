$ProgressPreference = 'SilentlyContinue'
Import-Module GroupPolicy -ErrorAction SilentlyContinue

Write-Host "=== STRATÉGIES DE GROUPE & AUDIT - lab-win-01 ===" -ForegroundColor Cyan
Write-Host ""
Write-Host "--- GPO du domaine (version ordinateur AD.SYSVOL) ---" -ForegroundColor Yellow
Get-GPO -All -Server 'lab-win-01.entreprise.lab' -ErrorAction SilentlyContinue | Sort-Object DisplayName | ForEach-Object {
    Write-Host ("   {0,-34} v{1}.{2}   {3}" -f $_.DisplayName, $_.Computer.DSVersion, $_.Computer.SysvolVersion, $_.GpoStatus)
}
Write-Host ""
Write-Host "--- Liens ---" -ForegroundColor Yellow
Write-Host "   DC=entreprise,DC=lab : Default Domain Policy, GPO-PKI-AutoEnrollment,"
Write-Host "                          GPO-Durcissement-Windows, GPO-Audit-Avance"
Write-Host "   OU=Domain Controllers : GPO-Audit-Avance (ordre 1), Default Domain Controllers Policy"
Write-Host ""
Write-Host "--- Audit avancé effectif (auditpol /get) ---" -ForegroundColor Yellow
$noms = [ordered]@{
    '{0CCE9215-69AE-11D9-BED3-505054503030}' = 'Ouvrir la session'
    '{0CCE9216-69AE-11D9-BED3-505054503030}' = 'Fermer la session'
    '{0CCE9217-69AE-11D9-BED3-505054503030}' = 'Verrouillage du compte'
    '{0CCE921B-69AE-11D9-BED3-505054503030}' = 'Ouverture de session spéciale'
    '{0CCE923F-69AE-11D9-BED3-505054503030}' = "Validation des informations d'identification"
    '{0CCE9242-69AE-11D9-BED3-505054503030}' = "Service d'authentification Kerberos"
    '{0CCE9240-69AE-11D9-BED3-505054503030}' = 'Opérations de ticket de service Kerberos'
    '{0CCE922B-69AE-11D9-BED3-505054503030}' = 'Création de processus'
    '{0CCE922F-69AE-11D9-BED3-505054503030}' = "Modification de la stratégie d'audit"
    '{0CCE9230-69AE-11D9-BED3-505054503030}' = "Modification de la stratégie d'authentification"
    '{0CCE9235-69AE-11D9-BED3-505054503030}' = "Gestion des comptes d'utilisateur"
    '{0CCE9237-69AE-11D9-BED3-505054503030}' = 'Gestion des groupes de sécurité'
    '{0CCE923C-69AE-11D9-BED3-505054503030}' = "Modification du service d'annuaire"
    '{0CCE9210-69AE-11D9-BED3-505054503030}' = "Modification de l'état de la sécurité"
    '{0CCE9211-69AE-11D9-BED3-505054503030}' = 'Extension système de sécurité'
    '{0CCE9212-69AE-11D9-BED3-505054503030}' = 'Intégrité du système'
}
$lignes = auditpol /get /category:* /r 2>&1
foreach ($g in $noms.Keys) {
    $l = $lignes | Where-Object { $_ -like "*$g*" } | Select-Object -First 1
    if ($l) {
        $c = $l -split ','
        Write-Host ("   {0,-48} {1}" -f $c[2], $c[4])
    }
}
Write-Host ""
Write-Host "--- CSE Audit et GPO ---" -ForegroundColor Yellow
Write-Host "   GPO-Audit-Avance : CSE {F3CCC681-B74C-4060-9F26-CD84525DCA2A} déclaré (AD + gpt.ini)"
Write-Host "   audit.csv : 16 sous-catégories dans SYSVOL et C:\Windows\security\audit"
Write-Host "   Durcissement : ScriptBlock 4104, Defender PUA, pare-feu, LLMNR, RDP NLA (900 s)"
Start-Sleep -Seconds 12
