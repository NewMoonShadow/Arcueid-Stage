@echo off
cd /d "%~dp0"
if "%~1"=="" goto visual
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Start.ps1" %*
if errorlevel 1 pause
exit /b %errorlevel%

:visual
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\launch\window.ps1" -EntryScript Start.ps1
if errorlevel 1 pause
