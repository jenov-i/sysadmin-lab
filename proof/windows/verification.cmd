@echo off
chcp 437 > nul
set OUT=C:\Windows\Temp\verif.txt
echo === systeme === > %OUT%
hostname >> %OUT%
wmic os get caption,version /value | findstr "=" >> %OUT%
wmic computersystem get name,domain,username /value | findstr "=" >> %OUT%
echo === comptes locaux === >> %OUT%
net user >> %OUT%
echo === fuseau === >> %OUT%
tzutil /g >> %OUT%
echo === reseau === >> %OUT%
ipconfig | findstr /C:"Adresse IPv4" /C:"Passerelle" /C:"Suffixe DNS" >> %OUT%
echo === dns === >> %OUT%
ipconfig /all | findstr /C:"Serveurs DNS" >> %OUT%
echo === bureau a distance (0 = actif) === >> %OUT%
reg query "HKLM\SYSTEM\CurrentControlSet\Control\Terminal Server" /v fDenyTSConnections >> %OUT%
echo === pare-feu ICMP === >> %OUT%
netsh advfirewall firewall show rule name="Lab ICMPv4" | findstr /C:"Nom" /C:"Actif" /C:"Action" /C:"Protocole" >> %OUT%
echo === ecoute 3389 === >> %OUT%
netstat -an | findstr ":3389" | findstr LISTENING >> %OUT%
echo === fin === >> %OUT%
