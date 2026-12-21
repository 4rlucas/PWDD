@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0PWDD.ps1"
set "rc=%ERRORLEVEL%"
if not "%rc%"=="0" echo PWDD terminou com erro %rc%.
echo.
pause
exit /b %rc%
