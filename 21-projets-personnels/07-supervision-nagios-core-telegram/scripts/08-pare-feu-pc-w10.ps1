# ============================================================
# 08 — Autorisation ICMPv4 sur le poste pc-w10 (Windows 10 Pro)
# À exécuter dans PowerShell en administrateur.
# ============================================================
New-NetFirewallRule -DisplayName "Autoriser ICMPv4 Echo (Nagios)" `
    -Protocol ICMPv4 -IcmpType 8 -Direction Inbound -Action Allow

Get-NetConnectionProfile
Get-NetTCPConnection -LocalPort 3389 -State Listen
