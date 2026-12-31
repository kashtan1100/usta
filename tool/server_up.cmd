@echo off
rem Starts the server (with the database) if it is not running and waits for it.
rem Used by run.cmd and run-two.cmd. %1: file for the process id of a new server window.
chcp 65001 >nul
pushd "%~dp0.."

curl.exe -s -f -m 3 -o nul http://localhost:8090/health
if not errorlevel 1 goto ready

echo Включаю сервер и базу...
set server_pid=
for /f %%p in ('powershell -NoProfile -Command "(Start-Process cmd.exe -ArgumentList '/c .\start-server.cmd' -WindowStyle Minimized -PassThru).Id"') do set server_pid=%%p
if not "%~1"=="" >"%~1" echo %server_pid%
set tries=0

:wait
curl.exe -s -f -m 3 -o nul http://localhost:8090/health
if not errorlevel 1 goto ready
set /a tries+=1
if %tries% geq 300 goto failed
if %tries% equ 30 echo Сервер ещё запускается. Если это надолго, посмотрите свёрнутое окно "Usta server".
tasklist /nh /fi "PID eq %server_pid%" | find "cmd.exe" >nul
if errorlevel 1 goto closed
ping -n 2 127.0.0.1 >nul
goto wait

:failed
echo Сервер не запустился. Причина написана в свёрнутом окне "Usta server".
popd
exit /b 1

:closed
echo Окно сервера закрылось раньше времени. Запустите start-server.cmd и посмотрите причину.
popd
exit /b 1

:ready
popd
exit /b 0
