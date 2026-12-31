@echo off
rem Two phone-sized windows, a client and a master, with one server. Usage: .\run-two
setlocal
chcp 65001 >nul
cd /d "%~dp0"
call dart tool\run_two.dart
