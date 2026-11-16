# Site B (winserv25, Windows Server 2025) : génération de la paire de clés WireGuard.
# Source : mémoire ESGAE 2025-2026, page 44. La configuration du tunnel [Interface]/[Peer]
# est ensuite saisie dans l'interface graphique WireGuard (Add Tunnel > Add empty tunnel).
# Ne pas publier C:\wireguard\siteB_private.key ni la sortie de la clé privée.
$ErrorActionPreference = 'Stop'

$WgDir = 'C:\Program Files\WireGuard'
$KeyDir = 'C:\wireguard'
New-Item -ItemType Directory -Force -Path $KeyDir | Out-Null

Push-Location $WgDir
try {
    $PrivateKeyPath = Join-Path $KeyDir 'siteB_private.key'
    $PublicKeyPath = Join-Path $KeyDir 'siteB_public.key'
    if (-not (Test-Path $PrivateKeyPath)) {
        & .\wg.exe genkey | Out-File -Encoding ascii -NoNewline $PrivateKeyPath
    }
    Get-Content $PrivateKeyPath | & .\wg.exe pubkey |
        Out-File -Encoding ascii -NoNewline $PublicKeyPath
} finally {
    Pop-Location
}

Write-Host 'Clé publique du Site B à déclarer comme [Peer] sur graylog-srv :'
Get-Content (Join-Path $KeyDir 'siteB_public.key')
Write-Host ''
