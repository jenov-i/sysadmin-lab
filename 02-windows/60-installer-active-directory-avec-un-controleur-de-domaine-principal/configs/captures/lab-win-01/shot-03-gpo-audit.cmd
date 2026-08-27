@echo off
title DC lab-win-01 - GPO et audit
mode con: cols=112 lines=42
color 1F
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Windows\Temp\shot-03-gpo-audit.ps1
exit /b 0
