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

Set-Content -Encoding ASCII (Join-Path $brev "start.cmd") @"
@echo off
set BREV_LYTTER_RESERVE=1
set BREV_LYTTER_NOKKEL=$($n.brev_lytter)
"$nodeExe" "%USERPROFILE%\brev-lytter\lytter.mjs" >> "%USERPROFILE%\brev-lytter\logg.txt" 2>&1
"@
Set-Content -Encoding ASCII (Join-Path $beep "start.cmd") @"
@echo off
set /p BEEPER_TOKEN=<"%USERPROFILE%\beeper-lytter\token.txt"
set BEEPER_LYTTER_NOKKEL=$($n.beeper_lytter)
"$nodeExe" "%USERPROFILE%\beeper-lytter\beeper.mjs" >> "%USERPROFILE%\beeper-lytter\logg.txt" 2>&1
"@

# 4. Beeper-token (lese-token uten «Allow sensitive actions»)
$tokenFil = Join-Path $beep "token.txt"
$beeperOk = $false
try { Invoke-WebRequest "http://localhost:23373/v1/info" -UseBasicParsing -TimeoutSec 5 | Out-Null; $beeperOk = $true } catch { }
if (-not $beeperOk) { Write-Host "Beeper Desktop API svarer ikke her. Slå det på i Beeper -> Settings -> Developers." -ForegroundColor Yellow }
$t = Read-Host "Lim inn Beeper-tokenet (lese-token), eller trykk Enter for å hoppe over"
if ($t.Trim()) { Set-Content -Encoding ASCII $tokenFil $t.Trim() } elseif (-not (Test-Path $tokenFil)) { Set-Content -Encoding ASCII $tokenFil "" }

# 5. Planlagte oppgaver i Windows: ved pålogging, skjult, start på nytt hvis de stopper
function Lag-Oppgave($navn, $cmd) {
  $a = New-ScheduledTaskAction -Execute "conhost.exe" -Argument "--headless cmd /c `"$cmd`""
  $tr = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
  $s = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1)
  Register-ScheduledTask -TaskName $navn -Action $a -Trigger $tr -Settings $s -Force | Out-Null
  Start-ScheduledTask -TaskName $navn
}
Lag-Oppgave "Brev-lytter reserve" (Join-Path $brev "start.cmd")
$tv = Get-Content $tokenFil -Raw -ErrorAction SilentlyContinue
if ($tv -and $tv.Trim()) {
  Lag-Oppgave "Beeper-lytter" (Join-Path $beep "start.cmd")
  $beepStatus = "i gang"
} else { $beepStatus = "venter på token (kjør skriptet på nytt når du har det)" }

Start-Sleep -Seconds 15
Write-Host "`nReservelytter: $((Get-Content (Join-Path $brev 'logg.txt') -Tail 2) -join ' | ')"
Write-Host "Beeper-lytter: $beepStatus"
Write-Host "Ferdig. Du kan lukke vinduet." -ForegroundColor Green
