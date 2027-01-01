@echo off
rem Chrome for .\run with a folder of its own: run.cmd gives it to Flutter as CHROME_EXECUTABLE.
rem Flutter adds its temp folder, but Chrome takes the first --user-data-dir it sees.
setlocal
set app=Google\Chrome\Application\chrome.exe
set chrome=%ProgramFiles%\%app%
if not exist "%chrome%" set chrome=%ProgramFiles(x86)%\%app%
if not exist "%chrome%" set chrome=%LOCALAPPDATA%\%app%
"%chrome%" "--user-data-dir=%USTA_CHROME_FOLDER%" --hide-crash-restore-bubble %*
