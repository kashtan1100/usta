# Gets the Chrome folder for .\run ready. ASCII only: PowerShell 5 reads files without BOM as ANSI.
# Exit code 2: the port is busy, the app is already open.
#
# Flutter keeps the browser data in a temp folder and saves it only when it exits
# properly. Close the command window instead, and the login is lost. So Chrome
# gets a folder of its own, like the two windows of .\run-two.
param([string]$Folder, [int]$Port)

if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { exit 2 }

# A window left from a command that was closed: a folder serves only one Chrome.
$left = Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" | Where-Object {
  $_.CommandLine -and $_.CommandLine -notmatch '--type=' -and
  $_.CommandLine.Contains("--user-data-dir=$Folder")
}
foreach ($window in $left) {
  taskkill.exe /PID $window.ProcessId | Out-Null
  Wait-Process -Id $window.ProcessId -Timeout 5 -ErrorAction SilentlyContinue
  if (Get-Process -Id $window.ProcessId -ErrorAction SilentlyContinue) {
    taskkill.exe /PID $window.ProcessId /T /F | Out-Null
    Start-Sleep -Milliseconds 500
  }
}

# First time: take the login from where Flutter kept it.
$old = Join-Path (Get-Location) '.dart_tool\chrome-device\Default'
if (-not (Test-Path $Folder)) {
  New-Item -ItemType Directory $Folder | Out-Null
  if (Test-Path $old) { Copy-Item $old (Join-Path $Folder 'Default') -Recurse -ErrorAction SilentlyContinue }
}
exit 0
