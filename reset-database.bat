@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo This deletes ALL global scores and players stored in the data folder.
echo سيحذف هذا كل النتائج واللاعبين المحفوظين في مجلد data.
set /p OK=Type YES to continue / اكتب YES للمتابعة: 
if /i not "%OK%"=="YES" (echo Cancelled. & pause & exit /b 0)
if exist data rmdir /s /q data
echo Done. / تم.
pause
