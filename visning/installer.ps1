# Installerer reserve-Brev-lytteren og Beeper-lytteren på PC-en Visning (Tor 17.12.2026).
# Kjør i PowerShell:  irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/visning/installer.ps1 | iex
# Skriptet spør etter en engangskode (fra Claude i chatten, gyldig i 30 minutter) og henter nøklene med den.
# Ingen nøkler ligger i repoet. Beeper-lytteren leser bare – den kan ikke sende meldinger.
$ErrorActionPreference = "Stop"
$repo = "https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main"
$sb = "https://oqdjxiokzjepznvhbvkn.supabase.co"
$pub = "sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH"

Write-Host "`n== Brev-lytter (reserve) og Beeper-lytter ==" -ForegroundColor Cyan

# 1. Node
$node = Get-Command node -ErrorAction SilentlyContinue
if (-not $node) {
  Write-Host "Installerer Node (LTS) med winget ..."
  winget install OpenJS.NodeJS.LTS --silent --accept-package-agreements --accept-source-agreements | Out-Null
  $env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [Environment]::GetEnvironmentVariable("Path", "User")
  $node = Get-Command node -ErrorAction Stop
}
$nodeExe = $node.Source
Write-Host "Node: $(& $nodeExe --version)"

# 2. Nøklene (engangskode)
$kode = Read-Host "Engangskode fra Claude"
$hdr = @{ apikey = $pub; Authorization = "Bearer $pub"; "Content-Type" = "application/json" }
$n = Invoke-RestMethod -Method Post -Uri "$sb/rest/v1/rpc/visning_oppsett" -Headers $hdr -Body (@{ p_kode = $kode.Trim() } | ConvertTo-Json)
if (-not $n.brev_lytter) { throw "Koden virket ikke (brukt eller utløpt). Be Claude om en ny." }

# 3. Filer
$brev = Join-Path $env:USERPROFILE "brev-lytter"
$beep = Join-Path $env:USERPROFILE "beeper-lytter"
New-Item -ItemType Directory -Force -Path $brev, $beep | Out-Null
Invoke-WebRequest "$repo/brev-lytter/lytter.mjs" -OutFile (Join-Path $brev "lytter.mjs")
Invoke-WebRequest "$repo/beeper-lytter/beeper.mjs" -OutFile (Join-Path $beep "beeper.mjs")

# Nøklene lagres kryptert med Windows (DPAPI: bare denne brukeren på denne PC-en kan lese dem), ikke i klartekst i start.cmd
# (gjennomgang 21.12.2026). les-nokkel.ps1 dekrypterer dem når lytterne starter.
$lesNokkel = 'param($fil); $s = Get-Content $fil | ConvertTo-SecureString; [Net.NetworkCredential]::new("", $s).Password'
Set-Content -Encoding ASCII (Join-Path $brev "les-nokkel.ps1") $lesNokkel
Set-Content -Encoding ASCII (Join-Path $beep "les-nokkel.ps1") $lesNokkel
ConvertTo-SecureString $n.brev_lytter -AsPlainText -Force | ConvertFrom-SecureString | Set-Content -Encoding ASCII (Join-Path $brev "nokkel.dpapi")
ConvertTo-SecureString $n.beeper_lytter -AsPlainText -Force | ConvertFrom-SecureString | Set-Content -Encoding ASCII (Join-Path $beep "nokkel.dpapi")
Set-Content -Encoding ASCII (Join-Path $brev "start.cmd") @"
@echo off
set BREV_LYTTER_RESERVE=1
for /f "delims=" %%k in ('powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\brev-lytter\les-nokkel.ps1" "%USERPROFILE%\brev-lytter\nokkel.dpapi"') do set BREV_LYTTER_NOKKEL=%%k
"$nodeExe" "%USERPROFILE%\brev-lytter\lytter.mjs" >> "%USERPROFILE%\brev-lytter\logg.txt" 2>&1
"@
Set-Content -Encoding ASCII (Join-Path $beep "start.cmd") @"
@echo off
for /f "delims=" %%k in ('powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\beeper-lytter\les-nokkel.ps1" "%USERPROFILE%\beeper-lytter\token.dpapi"') do set BEEPER_TOKEN=%%k
for /f "delims=" %%k in ('powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\beeper-lytter\les-nokkel.ps1" "%USERPROFILE%\beeper-lytter\nokkel.dpapi"') do set BEEPER_LYTTER_NOKKEL=%%k
"$nodeExe" "%USERPROFILE%\beeper-lytter\beeper.mjs" >> "%USERPROFILE%\beeper-lytter\logg.txt" 2>&1
"@

# 4. Beeper-token (lese-token uten «Allow sensitive actions»)
$tokenFil = Join-Path $beep "token.dpapi"
$gammel = Join-Path $beep "token.txt"   # fra før 21.12.2026: flyttes over til kryptert fil og slettes
if ((Test-Path $gammel) -and -not (Test-Path $tokenFil)) {
  $g = (Get-Content $gammel -Raw).Trim()
  if ($g) { ConvertTo-SecureString $g -AsPlainText -Force | ConvertFrom-SecureString | Set-Content -Encoding ASCII $tokenFil }
  Remove-Item $gammel -Force
}
$beeperOk = $false
try { Invoke-WebRequest "http://localhost:23373/v1/info" -UseBasicParsing -TimeoutSec 5 | Out-Null; $beeperOk = $true } catch { }
if (-not $beeperOk) { Write-Host "Beeper Desktop API svarer ikke her. Slå det på i Beeper -> Settings -> Developers." -ForegroundColor Yellow }
$t = Read-Host "Lim inn Beeper-tokenet (lese-token), eller trykk Enter for å hoppe over"
if ($t.Trim()) { ConvertTo-SecureString $t.Trim() -AsPlainText -Force | ConvertFrom-SecureString | Set-Content -Encoding ASCII $tokenFil }

# 5. Planlagte oppgaver i Windows: ved pålogging, skjult, start på nytt hvis de stopper
# Den gamle utgaven stoppes først: Windows starter ikke en oppgave som alt kjører, så den ville gått til PC-en
# ble startet på nytt (25.12.2026).
function Lag-Oppgave($navn, $cmd, $skript) {
  Stop-ScheduledTask -TaskName $navn -ErrorAction SilentlyContinue
  Get-CimInstance Win32_Process -Filter "Name='node.exe'" | Where-Object { $_.CommandLine -like "*$skript*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  Start-Sleep -Seconds 2
  $a = New-ScheduledTaskAction -Execute "conhost.exe" -Argument "--headless cmd /c `"$cmd`""
  $tr = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
  $s = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1)
  Register-ScheduledTask -TaskName $navn -Action $a -Trigger $tr -Settings $s -Force | Out-Null
  Start-ScheduledTask -TaskName $navn
}
Lag-Oppgave "Brev-lytter reserve" (Join-Path $brev "start.cmd") "brev-lytter\lytter.mjs"
$tv = Get-Content $tokenFil -Raw -ErrorAction SilentlyContinue
if ($tv -and $tv.Trim()) {
  Lag-Oppgave "Beeper-lytter" (Join-Path $beep "start.cmd") "beeper-lytter\beeper.mjs"
  $beepStatus = "i gang"
} else { $beepStatus = "venter på token (kjør skriptet på nytt når du har det)" }

Start-Sleep -Seconds 15
Write-Host "`nReservelytter: $((Get-Content (Join-Path $brev 'logg.txt') -Tail 2) -join ' | ')"
Write-Host "Beeper-lytter: $beepStatus"
Write-Host "Ferdig. Du kan lukke vinduet." -ForegroundColor Green
