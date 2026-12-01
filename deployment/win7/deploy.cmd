@echo off
rem Launch the verified offline bundle; elevation is requested by the script.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0management\deploy.ps1"
set "result=%ERRORLEVEL%"
pause
exit /b %result%
