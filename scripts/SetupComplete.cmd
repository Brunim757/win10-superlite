@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0SetupComplete.ps1"
del /f /q "%~f0" >nul 2>&1
