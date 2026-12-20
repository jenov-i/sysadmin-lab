@echo off
title lab-win-02 - poste client du domaine entreprise.lab
mode con: cols=118 lines=42
color 1F
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Windows\Temp\shot-04-client.ps1
exit /b 0
