@echo off
rem Connective one-click native Windows build.
rem Double-click this file: it elevates itself, then builds
rem Connective-<version>-windows-x64-setup.exe next to this script
rem (plus a portable\ tree you can run without installing).
rem First run downloads Go + Flutter SDK + sing-box + wintun
rem (and VS Build Tools / Inno Setup via winget if missing) —
rem expect 10-20 minutes; later runs reuse the cached downloads.
cd /d "%~dp0"

fltmc >nul 2>&1
if %errorlevel% neq 0 (
    echo Requesting administrator rights...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0build.ps1" -SrcRoot "%~dp0src"
set ERR=%errorlevel%

echo.
if "%ERR%"=="0" (
    echo ===== BUILD SUCCEEDED =====
) else (
    echo ===== BUILD FAILED exit %ERR% ===
    echo Full log: %~dp0build.log
    echo Please send build.log to the developer.
)
echo Press any key to close...
pause >nul
exit /b %ERR%
