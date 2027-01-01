@echo off
rem Builds the Android app that talks to the server on this computer.
rem The address is written into the app: build again when it changes.
rem Another server: .\build-apk http://192.168.1.5:8090
setlocal
chcp 65001 >nul
cd /d "%~dp0"
set url=%~1
if not "%url%"=="" goto build
set ip=
for /f %%a in ('powershell -NoProfile -Command "(Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway } | Select-Object -First 1).IPv4Address.IPAddress"') do set ip=%%a
if "%ip%"=="" (
  echo Компьютер не подключён к сети.
  exit /b 1
)
set url=http://%ip%:8090

:build
echo Собираю приложение для сервера %url%
call flutter build apk --release --target-platform android-arm64,android-arm --dart-define=API_URL=%url%
if errorlevel 1 exit /b 1
echo Готово: build\app\outputs\flutter-apk\app-release.apk
echo Сервер для телефона: .\server-phone
