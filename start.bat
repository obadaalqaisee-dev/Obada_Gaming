@echo off
chcp 65001 >nul
title Obada Gaming
cd /d "%~dp0"

echo.
echo   ==========================================
echo      Obada Gaming  -  starting the server
echo   ==========================================
echo.

where node >nul 2>nul
if errorlevel 1 (
  echo   [!] Node.js is not installed.
  echo       Download the LTS version from https://nodejs.org then run this file again.
  echo   [!] Node.js غير مثبت. حمّل نسخة LTS من الموقع ثم شغّل هذا الملف مجدداً.
  start "" https://nodejs.org/
  echo.
  pause
  exit /b 1
)

if "%PORT%"=="" set PORT=8080
node --no-warnings server\server.js --port %PORT% --open

echo.
echo   The server stopped. / توقف الخادم.
pause
