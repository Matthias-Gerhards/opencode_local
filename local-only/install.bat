@echo off
rem local-only: Fragt Organisations_Name, Model_Name, Model_Url, Windows_Username und optional den API-Key ab, erzeugt
rem opencode.jsonc aus der Vorlage opencode.jsonc_template neben diesem Skript und kopiert sie nach
rem C:\Users\<Windows_Username>\.config\opencode\. rg.exe von hier kommt nach
rem C:\Users\<Windows_Username>\.cache\opencode\bin\, wo opencode ripgrep ausserhalb des PATH sucht. Ein eingegebener
rem API-Key wird als Windows-Benutzervariable ORGANISATION_API_KEY gesetzt (Name wie unter "env" in der Vorlage).
rem Danach startet opencode.exe direkt, ohne Starter-Skript. Testfassung fuer macOS/Linux: install.sh.
rem Die Vorlage wird nie geaendert; eine vorhandene opencode.jsonc wird an beiden Orten vorher als
rem opencode.jsonc.bak gesichert (ueberschreibt die Sicherung des vorigen Laufs).
rem Benutzereingaben nie mit %...% expandieren (& | < > wuerden ausgefuehrt), nur ueber $env: in PowerShell lesen.
setlocal
cd /d "%~dp0"

if not exist "opencode.jsonc_template" (
  echo Error: opencode.jsonc_template not found next to install.bat.
  goto fail
)
if not exist "rg.exe" (
  echo Error: rg.exe not found next to install.bat.
  goto fail
)

:ask_org
set "Organisations_Name="
set /p "Organisations_Name=Organisations_Name: "
if not defined Organisations_Name goto ask_org

:ask_model
set "Model_Name="
set /p "Model_Name=Model_Name: "
if not defined Model_Name goto ask_model

:ask_url
set "Model_Url="
set /p "Model_Url=Model_Url: "
if not defined Model_Url goto ask_url

rem Enter = angemeldeter Benutzer
set "Windows_Username="
set /p "Windows_Username=Windows_Username [%USERNAME%]: "
if not defined Windows_Username set "Windows_Username=%USERNAME%"

rem Enter = Variable nicht aendern (ein frueher gesetzter Key bleibt). Die Eingabe ist sichtbar.
set "Api_Key="
set /p "Api_Key=ORGANISATION_API_KEY [Enter = keep current]: "

rem Pruefen vor dem Backup, wie in install.sh. Werte landen in JSON-Strings: " und \ wuerden die Datei zerstoeren.
rem Benutzername: in Windows verbotene Zeichen ablehnen (verhindert auch Pfade wie ..\x); C:\Users\<Windows_Username>
rem muss existieren (wird nie angelegt, sonst entstuende bei Tippfehlern still ein falscher Ordner).
rem API-Key: Benutzervariablen gelten nur fuer den angemeldeten Benutzer, daher nur fuer diesen setzbar.
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$values = @($env:Organisations_Name, $env:Model_Name, $env:Model_Url);" ^
  "if ($values | Where-Object { $_.IndexOfAny([char[]](34, 92)) -ge 0 }) { [Console]::Error.WriteLine('Error: values must not contain double quotes or backslashes.'); exit 1 }" ^
  "if ($env:Model_Url -notmatch '^https?://') { [Console]::Error.WriteLine('Error: Model_Url must start with http:// or https://.'); exit 1 }" ^
  "if ($env:Windows_Username -match '[\\/:*?<>|\[\];=,+]' -or $env:Windows_Username.Contains([char]34) -or $env:Windows_Username.Trim('.') -eq '') { [Console]::Error.WriteLine('Error: invalid Windows_Username.'); exit 1 }" ^
  "if (-not (Test-Path -LiteralPath (Join-Path 'C:\Users' $env:Windows_Username) -PathType Container)) { [Console]::Error.WriteLine('Error: C:\Users\' + $env:Windows_Username + ' does not exist.'); exit 1 }" ^
  "if (([string]$env:Api_Key).Trim() -and $env:Windows_Username -ne $env:USERNAME) { [Console]::Error.WriteLine('Error: the API key can only be set for the logged-in user ' + $env:USERNAME + '. Run install.bat as ' + $env:Windows_Username + '.'); exit 1 }"
if errorlevel 1 goto fail

if exist "opencode.jsonc" (
  copy /y "opencode.jsonc" "opencode.jsonc.bak" >nul || goto fail
  echo Backup: opencode.jsonc.bak
)

rem Woertlich ersetzen (String.Replace, keine Regex); UTF-8 ohne BOM lesen und schreiben, Zeilenenden bleiben erhalten
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference = 'Stop';" ^
  "$enc = New-Object System.Text.UTF8Encoding $false;" ^
  "$text = [IO.File]::ReadAllText((Join-Path (Get-Location) 'opencode.jsonc_template'), $enc);" ^
  "$text = $text.Replace('Organisation LLM', $env:Organisations_Name).Replace('Organisation model', $env:Model_Name).Replace('model-id', $env:Model_Name).Replace('http://llm.intern:8000/v1', $env:Model_Url);" ^
  "[IO.File]::WriteAllText((Join-Path (Get-Location) 'opencode.jsonc'), $text, $enc)"
if errorlevel 1 goto fail
echo Written: opencode.jsonc

rem Nach C:\Users\<Windows_Username>\.config\opencode kopieren; nur .config\opencode wird bei Bedarf angelegt,
rem vorhandene Datei dort ebenfalls als .bak sichern
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference = 'Stop';" ^
  "$dir = Join-Path (Join-Path 'C:\Users' $env:Windows_Username) '.config\opencode';" ^
  "$target = Join-Path $dir 'opencode.jsonc';" ^
  "New-Item -ItemType Directory -Force -Path $dir | Out-Null;" ^
  "if (Test-Path -LiteralPath $target) { Copy-Item -LiteralPath $target -Destination ($target + '.bak') -Force; Write-Host ('Backup: ' + $target + '.bak') }" ^
  "Copy-Item -LiteralPath 'opencode.jsonc' -Destination $target -Force;" ^
  "Write-Host ('Copied to: ' + $target)"
if errorlevel 1 goto fail

rem ripgrep dorthin, wo opencode es ohne PATH-Eintrag findet (Global.Path.bin = <XDG_CACHE_HOME oder ~\.cache>\opencode\bin;
rem ein gesetztes XDG_CACHE_HOME wird hier nicht beachtet). Vorhandene Datei wird ersetzt; schlaegt fehl, solange
rem opencode laeuft und rg.exe benutzt.
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference = 'Stop';" ^
  "$dir = Join-Path (Join-Path 'C:\Users' $env:Windows_Username) '.cache\opencode\bin';" ^
  "New-Item -ItemType Directory -Force -Path $dir | Out-Null;" ^
  "Copy-Item -LiteralPath 'rg.exe' -Destination (Join-Path $dir 'rg.exe') -Force;" ^
  "Write-Host ('Copied to: ' + (Join-Path $dir 'rg.exe'))"
if errorlevel 1 goto fail

rem Dauerhaft fuer den angemeldeten Benutzer (HKCU\Environment), wirkt in neu geoeffneten Fenstern. Leerzeichen am
rem Rand entfernen (beim Einfuegen leicht mitkopiert). Der laufende Hintergrund-Server kennt den neuen Key erst nach
rem "opencode service stop" und dem naechsten Start.
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference = 'Stop';" ^
  "$key = ([string]$env:Api_Key).Trim();" ^
  "if (-not $key) { Write-Host 'ORGANISATION_API_KEY: unchanged'; exit 0 }" ^
  "[Environment]::SetEnvironmentVariable('ORGANISATION_API_KEY', $key, 'User');" ^
  "Write-Host 'Set: ORGANISATION_API_KEY (user environment variable). Takes effect in new terminals after: opencode service stop'"
if errorlevel 1 goto fail

pause
exit /b 0

:fail
pause
exit /b 1
