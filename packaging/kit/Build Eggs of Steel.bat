@echo off
rem Builds Eggs of Steel from your own disc image. See START_HERE.txt.
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\install.ps1" %*
