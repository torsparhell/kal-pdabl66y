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
Invoke-WebRequest "$repo/visning/banklinjer/package-lock.json" -OutFile (Join-Path $mappe "package-lock.json")
Push-Location $mappe
# npm ci: nøyaktig versjonene og sjekksummene i låsefila, aldri en ny pakkeversjon i det stille (gjennomgang 21.12.2026)
& $npm ci --omit=dev --no-audit --no-fund | Out-Null
Pop-Location

# Nøkkelen lagres kryptert med Windows (DPAPI: bare denne brukeren på denne PC-en kan lese den), ikke i klartekst i start.cmd
# (gjennomgang 21.12.2026). les-nokkel.ps1 dekrypterer den når jobben starter.
Set-Content -Encoding ASCII (Join-Path $mappe "les-nokkel.ps1") 'param($fil); $s = Get-Content $fil | ConvertTo-SecureString; [Net.NetworkCredential]::new("", $s).Password'
ConvertTo-SecureString $n.regnskap_henter -AsPlainText -Force | ConvertFrom-SecureString | Set-Content -Encoding ASCII (Join-Path $mappe "nokkel.dpapi")
Set-Content -Encoding ASCII (Join-Path $mappe "start.cmd") @"
@echo off
for /f "delims=" %%k in ('powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\regnskap-banklinjer\les-nokkel.ps1" "%USERPROFILE%\regnskap-banklinjer\nokkel.dpapi"') do set REGNSKAP_HENTER_NOKKEL=%%k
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
# Vent til jobben faktisk er ferdig (høyst 5 min), og si tydelig hva som skjedde (gjennomgang 21.12.2026)
$frist = (Get-Date).AddMinutes(5)
do { Start-Sleep -Seconds 5 } while ((Get-ScheduledTask -TaskName "Banklinjer fra Fiken").State -eq "Running" -and (Get-Date) -lt $frist)
$hale = (Get-Content (Join-Path $mappe 'logg.txt') -Tail 5 -ErrorAction SilentlyContinue) -join "`n"
if ($hale -match "Ikke innlogget|ikke innlogget") {
  Write-Host "`nFiken er ikke logget inn på PC-en. Dobbeltklikk «Logg inn i Fiken (banklinjer)» på skrivebordet, logg inn med «Husk meg», og kjør dette skriptet på nytt." -ForegroundColor Yellow
} elseif ((Get-ScheduledTask -TaskName "Banklinjer fra Fiken").State -eq "Running") {
  Write-Host "`nPrøvekjøringen er ikke ferdig etter 5 minutter. Den fortsetter i bakgrunnen – se logg.txt i $mappe senere." -ForegroundColor Yellow
} elseif ($hale -match "feilet|Error|ENOTFOUND|fetch failed|timeout|Mangler") {
  Write-Host "`nPrøvekjøringen feilet. Det siste i loggen:" -ForegroundColor Yellow
  Write-Host $hale
  Write-Host "Sjekk at PC-en har nett, og kjør skriptet på nytt. Hjelper ikke det: send loggen over til Claude."
} else {
  Write-Host "`nPrøvekjøringen gikk bra. Det siste i loggen:" -ForegroundColor Green
  Write-Host $hale
}
Write-Host "Ferdig. Du kan lukke vinduet." -ForegroundColor Green
