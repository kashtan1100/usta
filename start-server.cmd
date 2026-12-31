@echo off
rem Double-click to start the Usta server. Keep this window open.
chcp 65001 >nul
title Usta server
cd /d "%~dp0server"
call dart run bin/server.dart
echo.
pause
