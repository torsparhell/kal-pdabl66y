# Installerer døgnjobben for banklinjer på PC-en Visning (vei B, Tor 19.12.2026 – prøves til 26.12.2026).
# Kjør i PowerShell:  irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/visning/banklinjer/installer.ps1 | iex
# Skriptet spør etter en engangskode (fra Claude i chatten, gyldig i 30 minutter) og henter nøkkelen med den.
# Ingen nøkler ligger i repoet. Samme oppsett som lytterne i visning/installer.ps1, men en planlagt oppgave
# én gang i døgnet om natta i stedet for ved pålogging. Til slutt åpnes Fiken for første innlogging.
$ErrorActionPreference = "Stop"
$repo = "https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main"
$sb = "https://oqdjxiokzjepznvhbvkn.supabase.co"
$pub = "sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH"
$klokka = "04:30"

Write-Host "`n== Banklinjer fra Fiken (døgnjobb) ==" -ForegroundColor Cyan

# 1. Node
$node = Get-Command node -ErrorAction SilentlyContinue
if (-not $node) {
  Write-Host "Installerer Node (LTS) med winget ..."
  winget install OpenJS.NodeJS.LTS --silent --accept-package-agreements --accept-source-agreements | Out-Null
  $env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [Environment]::GetEnvironmentVariable("Path", "User")
  $node = Get-Command node -ErrorAction Stop
}
$nodeExe = $node.Source
$npm = Join-Path (Split-Path $nodeExe) "npm.cmd"
Write-Host "Node: $(& $nodeExe --version)"

# 2. Nøkkelen (engangskode)
$kode = Read-Host "Engangskode fra Claude"
$hdr = @{ apikey = $pub; Authorization = "Bearer $pub"; "Content-Type" = "application/json" }
$n = Invoke-RestMethod -Method Post -Uri "$sb/rest/v1/rpc/visning_oppsett" -Headers $hdr -Body (@{ p_kode = $kode.Trim() } | ConvertTo-Json)
if (-not $n.regnskap_henter) { throw "Koden virket ikke (brukt eller utløpt). Be Claude om en ny." }

# 3. Filer. playwright-core styrer Microsoft Edge som alt er installert (laster ikke ned egen nettleser).
$mappe = Join-Path $env:USERPROFILE "regnskap-banklinjer"
New-Item -ItemType Directory -Force -Path $mappe | Out-Null
Invoke-WebRequest "$repo/visning/banklinjer/hent.mjs" -OutFile (Join-Path $mappe "hent.mjs")
Invoke-WebRequest "$repo/visning/banklinjer/package.json" -OutFile (Join-Path $mappe "package.json")
Push-Location $mappe
& $npm install --omit=dev --no-audit --no-fund | Out-Null
Pop-Location

Set-Content -Encoding ASCII (Join-Path $mappe "start.cmd") @"
@echo off
set REGNSKAP_HENTER_NOKKEL=$($n.regnskap_henter)
"$nodeExe" "%USERPROFILE%\regnskap-banklinjer\hent.mjs" >> "%USERPROFILE%\regnskap-banklinjer\logg.txt" 2>&1
"@
Set-Content -Encoding ASCII (Join-Path $mappe "logg-inn.cmd") @"
@echo off
"$nodeExe" "%USERPROFILE%\regnskap-banklinjer\hent.mjs" --logg-inn
"@

# Snarvei på skrivebordet for å logge PC-en inn i Fiken igjen
$skrivebord = [Environment]::GetFolderPath("Desktop")
$sh = New-Object -ComObject WScript.Shell
$lnk = $sh.CreateShortcut((Join-Path $skrivebord "Logg inn i Fiken (banklinjer).lnk"))
$lnk.TargetPath = (Join-Path $mappe "logg-inn.cmd")
$lnk.WorkingDirectory = $mappe
$lnk.Save()

# 4. Planlagt oppgave: hver natt kl. $klokka, vekker PC-en fra hvile, og kjører så snart den kan hvis PC-en var av
$a = New-ScheduledTaskAction -Execute "conhost.exe" -Argument "--headless cmd /c `"$(Join-Path $mappe 'start.cmd')`""
$tr = New-ScheduledTaskTrigger -Daily -At $klokka
$s = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -WakeToRun -ExecutionTimeLimit (New-TimeSpan -Minutes 15)
Register-ScheduledTask -TaskName "Banklinjer fra Fiken" -Action $a -Trigger $tr -Settings $s -Force | Out-Null
Write-Host "Planlagt oppgave «Banklinjer fra Fiken» hver natt kl. $klokka."

# 5. Første innlogging i Fiken (egen Edge-profil, bare for denne jobben)
Write-Host "`nNå åpnes Fiken i et eget Edge-vindu. Logg inn og kryss av for «Husk meg». Vinduet lukkes selv når du er inne." -ForegroundColor Yellow
& (Join-Path $mappe "logg-inn.cmd")

# 6. Prøvekjøring med en gang, så loggen viser om det virker
Write-Host "`nPrøvekjører hentingen ..."
Start-ScheduledTask -TaskName "Banklinjer fra Fiken"
Start-Sleep -Seconds 60
Write-Host "Logg: $((Get-Content (Join-Path $mappe 'logg.txt') -Tail 3 -ErrorAction SilentlyContinue) -join ' | ')"
Write-Host "Ferdig. Du kan lukke vinduet." -ForegroundColor Green
