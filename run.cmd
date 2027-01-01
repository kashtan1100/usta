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
if not "%~1"=="" (
  call flutter run %*
  exit /b
)
rem The same port and the same Chrome folder every time: the browser keeps the login
rem and the theme, however this window was closed.
set USTA_CHROME_FOLDER=%~dp0.run-one
set CHROME_EXECUTABLE=%~dp0tool\chrome.cmd
powershell -NoProfile -ExecutionPolicy Bypass -File tool\run_profile.ps1 -Folder "%USTA_CHROME_FOLDER%" -Port 8770
if errorlevel 2 (
  echo Приложение уже открыто: порт 8770 занят. Закройте прошлое окно команды .\run и повторите.
  exit /b 1
)
call flutter run -d chrome --web-port 8770
