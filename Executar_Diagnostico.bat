@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Verificar_Drivers.ps1"
set "rc=%ERRORLEVEL%"
if not "%rc%"=="0" echo Diagnostico terminou com erro %rc%.
echo.
pause
exit /b %rc%
