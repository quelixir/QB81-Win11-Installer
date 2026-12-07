@echo off
rem Double-click this file to install QuickBooks 8.1 on Windows 10/11 (64-bit).
rem It runs Install-QB81.ps1 from the same folder. Any arguments are passed on,
rem e.g.  Install-QB81.cmd -Source "D:\QuickBooks81.iso"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-QB81.ps1" %*
if errorlevel 1 pause
