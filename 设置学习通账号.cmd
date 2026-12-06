@echo off
setlocal
cd /d "%~dp0"

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0launch.ps1" -Configure
if errorlevel 1 (
    echo.
    echo Settings could not be saved.
    pause
)

