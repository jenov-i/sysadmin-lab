@echo off
title DC lab-win-01 - entreprise.lab
mode con: cols=118 lines=44
color 1F
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Windows\Temp\shot-01-domaine.ps1
exit /b 0
