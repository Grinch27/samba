@echo off
rem Requires elevated 64-bit Windows PowerShell. No execution-policy bypass.
powershell.exe -NoProfile -File "%~dp0manage.ps1" -Action Password %*
exit /b %ERRORLEVEL%
