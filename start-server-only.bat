@echo off
chcp 65001 >nul
title Obada Gaming (no browser)
cd /d "%~dp0"
where node >nul 2>nul || (echo Node.js is not installed: https://nodejs.org & pause & exit /b 1)
if "%PORT%"=="" set PORT=8080
node --no-warnings server\server.js --port %PORT%
pause
