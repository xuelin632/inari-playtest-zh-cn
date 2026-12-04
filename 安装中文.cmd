@echo off
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0scripts\InariChinese.ps1" -Action Install -GamePath "%~1"
set "patch_exit=%errorlevel%"
echo.
pause
exit /b %patch_exit%
