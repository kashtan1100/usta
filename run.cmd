@echo off
rem Starts the server (with the database) and the app. Usage: .\run
rem Another device: .\run -d emulator-5554
rem Client and master side by side: .\run-two
setlocal
chcp 65001 >nul
cd /d "%~dp0"

call tool\server_up.cmd
if errorlevel 1 exit /b 1

echo Сервер работает. Открываю приложение...
if "%~1"=="" (
  rem The same port every time, so the browser keeps the login and the theme.
  call flutter run -d chrome --web-port 8770
) else (
  call flutter run %*
)
