@echo off
chcp 65001 >nul
if not exist "%~dp0scripts\InariChinese.ps1" (
    echo [ERROR] scripts\InariChinese.ps1 not found.
    echo 请先将整个 ZIP 压缩包完整解压到文件夹中，再双击运行本脚本。
    echo Please extract the entire ZIP archive before running this script.
    echo.
    pause
    exit /b 1
)
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0scripts\InariChinese.ps1" -Action Install -GamePath "%~1"
set "patch_exit=%errorlevel%"
echo.
pause
exit /b %patch_exit%
