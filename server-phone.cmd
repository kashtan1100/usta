@echo off
rem Starts the server so that a phone in the same network can reach it.
rem Close the usual server window first: both use port 8090.
setlocal
chcp 65001 >nul
title Usta server for phone
cd /d "%~dp0"
set ip=
for /f %%a in ('powershell -NoProfile -Command "(Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway } | Select-Object -First 1).IPv4Address.IPAddress"') do set ip=%%a
if "%ip%"=="" (
  echo Компьютер не подключён к сети.
  exit /b 1
)
echo Адрес для телефона: http://%ip%:8090/health
echo Телефон должен быть в той же сети, что и компьютер.
set OPEN_TO_NETWORK=true
cd server
call dart run bin/server.dart
echo.
pause
