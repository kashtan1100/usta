@echo off
rem Starts the server (with the database) and the app. Usage: .\run
rem Another device: .\run -d emulator-5554
setlocal
chcp 65001 >nul
cd /d "%~dp0"

curl.exe -s -f -m 3 -o nul http://localhost:8090/health
if not errorlevel 1 goto app

echo Включаю сервер и базу...
start "Usta server" /min cmd /c ""%~dp0start-server.cmd""
set tries=0

:wait
curl.exe -s -f -m 3 -o nul http://localhost:8090/health
if not errorlevel 1 goto app
set /a tries+=1
if %tries% geq 300 goto failed
ping -n 2 127.0.0.1 >nul
goto wait

:failed
echo Сервер не запустился. Причина написана в свёрнутом окне "Usta server".
exit /b 1

:app
echo Сервер работает. Открываю приложение...
if "%~1"=="" (
  rem The same port every time, so the browser keeps the login and the theme.
  call flutter run -d chrome --web-port 8770
) else (
  call flutter run %*
)
