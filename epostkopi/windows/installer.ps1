# E-postkopi på Windows (Tor 22.12.2026): lokal, bare lesende kopi av e-postene, også foreningens, og meldingene i Beeper (23.12.2026).
# Kjør i PowerShell:  irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/epostkopi/windows/installer.ps1 | iex
# Dette er bare det tynne laget for Windows: mappa med tilganger, Python, den daglige jobben og innloggingen.
# Søket til Brev, over Tailscale:  $env:EPOSTKOPI_VALG="sok"; irm <samme adresse> | iex
# Selve programmet er det samme som på Linux. Kan kjøres flere ganger. Les epostkopi/README.md.
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$pyUrl = "https://www.python.org/ftp/python/3.14.11/python-3.14.11-embed-amd64.zip"
$pySha = "52b9775fe08eb7344068fb2ea161482cd78fdccbbe921603271cd60aaaec5964"
$pakkeUrl = "https://github.com/torsparhell/kal-pdabl66y/releases/download/epostkopi/epostkopi-1.5.2.zip"
$pakkeSha = "e961d31db83e910f6e9ba765638fad5f655ab5ed7b14155fb4a9f5212dc89828"
$jobb = "E-postkopi"
$sokJobb = "E-postkopi (søk)"
$meldJobb = "E-postkopi (meldinger)"
# Nøkkelen Beeper-lytteren alt har på PC-en. Den brukes der den ligger, og finnes den ikke, blir meldingene ikke med
$beeperNokkel = Join-Path $env:USERPROFILE "beeper-lytter\token.dpapi"
# Lyttere fra før 21.12.2026 har nøkkelen i token.txt. Lag den krypterte utgaven også; token.txt blir liggende, for den gamle lytteren leser den.
$gammelNokkel = Join-Path $env:USERPROFILE "beeper-lytter\token.txt"
if (-not (Test-Path -LiteralPath $beeperNokkel) -and (Test-Path -LiteralPath $gammelNokkel)) {
  $g = "$(Get-Content -LiteralPath $gammelNokkel -Raw)".Trim()
  if ($g) { ConvertTo-SecureString $g -AsPlainText -Force | ConvertFrom-SecureString | Set-Content -Encoding ASCII -LiteralPath $beeperNokkel }
  $g = $null
}
$harBeeper = Test-Path -LiteralPath $beeperNokkel

# Annen mappe: sett $env:EPOSTKOPI_MAPPE først. Aldri på C: (Tor 22.12.2026)
$rot = if ($env:EPOSTKOPI_MAPPE) { $env:EPOSTKOPI_MAPPE } else { "F:\E-postkopi" }
$prove = $env:EPOSTKOPI_PROVE   # bare for testene på GitHub: mappe med ferdig pakke og oppsett.json
if ($prove) { $pakkeUrl = "$prove\epostkopi.zip"; $pakkeSha = (Get-FileHash $pakkeUrl).Hash }

Write-Host "`n== Lokal kopi av e-posten og meldingene ==" -ForegroundColor Cyan
if ($rot.Substring(0, 2) -eq $env:SystemDrive) { throw "Kopien skal ikke ligge på $($env:SystemDrive). Ingenting er endret." }
$vol = Get-Volume -DriveLetter $rot[0] -ErrorAction SilentlyContinue
if (-not $vol) { throw "Finner ikke disken $($rot.Substring(0, 2)). Ingenting er endret." }
if ($vol.FileSystemType -notin "NTFS", "ReFS") { throw "$($rot.Substring(0, 2)) er $($vol.FileSystemType) og kan ikke ha egne tilganger på mappa. Ingenting er endret. Si fra til Claude." }
$program = "$rot\program"; $oppsett = "$rot\oppsett.json"; $py = "$program\python\python.exe"
$installert = Test-Path -LiteralPath $oppsett
if (-not $installert -and (Test-Path -LiteralPath $rot) -and (Get-ChildItem -LiteralPath $rot -Force | Where-Object Name -NotIn "data", "program" | Select-Object -First 1)) {
  throw "$rot finnes fra før og inneholder noe annet. Ingenting er endret. Si fra til Claude."
}
$valg = if ($env:EPOSTKOPI_VALG) { $env:EPOSTKOPI_VALG } elseif (-not $installert) { "1" } else {
  Write-Host "E-postkopien er installert fra før. Hva vil du gjøre?"
  Write-Host "  1  Oppdatere programmet (kopien og innloggingene beholdes; bare nye kontoer må logges inn). Tar også med meldingene fra Beeper"
  Write-Host "  2  Logge inn på nytt (for eksempel etter nytt passord)"
  Write-Host "  3  Avinstallere"
  Read-Host "Skriv 1, 2 eller 3"
}
if ($valg -notin "1", "2", "3", "sok") { throw "Stoppet. Ingenting er endret." }

function Som-Administrator([string]$kode) {
  # Kjører bare det som krever administrator. Er vinduet alt administrator, kjøres det her
  $meg = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
  if ($meg.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { & ([scriptblock]::Create($kode)); return }
  Write-Host "Windows spør nå om lov til å gjøre endringer (User Account Control). Trykk Yes."
  $kode = "try { `$ErrorActionPreference = 'Stop'; $kode } catch { Write-Host `$_ -ForegroundColor Red; Read-Host 'Noe gikk galt. Ta bilde av vinduet og trykk Enter'; exit 1 }"
  $b64 = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($kode))
  $p = Start-Process powershell.exe -Verb RunAs -Wait -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -EncodedCommand $b64"
  if ($p.ExitCode -ne 0) { throw "Det Windows spurte om lov til, ble ikke fullført. Kjør skriptet på nytt." }
}

function Stopp-Programmet {
  foreach ($j in $jobb, $sokJobb, $meldJobb) { Stop-ScheduledTask -TaskName $j -ErrorAction SilentlyContinue }
  Get-Process python, pythonw -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith("$program\", "OrdinalIgnoreCase") } | Stop-Process -Force
  Start-Sleep -Seconds 1
}

# Pakker ut ved siden av det som er i bruk ($til.ny). Bytt-Programmet setter det på plass
function Hent-Pakke($url, $sha, $til) {
  $fil = "$program\nedlastet.zip"
  if (Test-Path -LiteralPath $url) { Copy-Item -LiteralPath $url $fil } else { Invoke-WebRequest $url -OutFile $fil -UseBasicParsing }
  if ((Get-FileHash -LiteralPath $fil -Algorithm SHA256).Hash -ne $sha) {
    Remove-Item -LiteralPath $fil
    throw "Fila fra $url er ikke den som er kontrollert. Den er slettet. Si fra til Claude."
  }
  if (Test-Path -LiteralPath "$til.ny") { Remove-Item -LiteralPath "$til.ny" -Recurse -Force }
  Expand-Archive -LiteralPath $fil -DestinationPath "$til.ny"
  Remove-Item -LiteralPath $fil
}

# Jobbene starter av seg selv (meldingene hvert kvarter) og låser da filene. Byttet tar et øyeblikk, og prøves igjen hvis en jobb kom imellom
function Bytt-Programmet {
  foreach ($forsok in 1..10) {
    Stopp-Programmet
    try {
      foreach ($m in "python", "app") {
        if (-not (Test-Path -LiteralPath "$program\$m.ny")) { continue }      # byttet i forrige forsøk
        if (Test-Path -LiteralPath "$program\$m") {
          if (Test-Path -LiteralPath "$program\$m.gammel") { Remove-Item -LiteralPath "$program\$m.gammel" -Recurse -Force }
          Rename-Item -LiteralPath "$program\$m" "$m.gammel"
        }
        Rename-Item -LiteralPath "$program\$m.ny" $m
      }
      break
    } catch { if ($forsok -eq 10) { throw "Fikk ikke byttet programmet, fordi noe holder filene åpne ($($_.Exception.Message)). Kopien er ikke rørt. Lim inn linja en gang til." } }
  }
  foreach ($m in "python", "app") { if (Test-Path -LiteralPath "$program\$m.gammel") { Remove-Item -LiteralPath "$program\$m.gammel" -Recurse -Force -ErrorAction SilentlyContinue } }
}

$sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value

# ---- Avinstallering ----
if ($valg -eq "3") {
  # Slutter å dele søket i Tailscale (bare vår egen deling)
  if ((Get-ScheduledTask -TaskName $sokJobb -ErrorAction SilentlyContinue) -and (Test-Path -LiteralPath $py)) { & $py -m epostkopi --oppsett $oppsett koble-fra | Out-Null }
  Stopp-Programmet
  Som-Administrator "Unregister-ScheduledTask -TaskName '$jobb' -Confirm:`$false -ErrorAction SilentlyContinue; Unregister-ScheduledTask -TaskName '$sokJobb' -Confirm:`$false -ErrorAction SilentlyContinue; Unregister-ScheduledTask -TaskName '$meldJobb' -Confirm:`$false -ErrorAction SilentlyContinue"
  foreach ($m in "program", "nokler", "logg", "oppsett.json") { if (Test-Path -LiteralPath "$rot\$m") { Remove-Item -LiteralPath "$rot\$m" -Recurse -Force } }
  Write-Host "Programmet, innloggingene og den daglige jobben er fjernet." -ForegroundColor Green
  Write-Host "Kopien av e-posten og meldingene ligger fortsatt i $rot\data. Vil du slette den også, slett mappa $rot i File Explorer."
  Write-Host "Si fra til Claude, så slås vakta av."
  return
}

# ---- Mappa og den daglige jobben ----
if ($valg -in "1", "sok") {
  $ledig = [math]::Round($vol.SizeRemaining / 1GB)
  if ($ledig -lt 40 -and -not $prove) { throw "Bare $ledig GB ledig på $($rot.Substring(0, 2)). Det bør være minst 40 GB. Ingenting er endret." }
  Stopp-Programmet
  $sok = if ($valg -eq "sok") { "1" } else { "" }
  $meld = if ($harBeeper) { "1" } else { "" }
  # Mappa: bare denne brukeren og systemet. Arver ingenting fra disken, så det gjelder også gjennom delingene
  Som-Administrator @"
`$rot = '$rot'; `$sid = '$sid'
New-Item -ItemType Directory -Force -Path `$rot | Out-Null
`$acl = New-Object Security.AccessControl.DirectorySecurity
`$acl.SetAccessRuleProtection(`$true, `$false)
`$acl.SetOwner((New-Object Security.Principal.SecurityIdentifier `$sid))
foreach (`$s in 'S-1-5-18', `$sid) {
  `$acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier `$s), 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')))
}
Set-Acl -LiteralPath `$rot -AclObject `$acl
`$mappe = Get-Item -LiteralPath `$rot; `$mappe.Attributes = `$mappe.Attributes -bor [IO.FileAttributes]::NotContentIndexed
`$hvem = New-ScheduledTaskPrincipal -UserId `$sid -LogonType Interactive -RunLevel Limited
`$logon = New-ScheduledTaskTrigger -AtLogOn -User (New-Object Security.Principal.SecurityIdentifier `$sid).Translate([Security.Principal.NTAccount]).Value
`$logon.Delay = 'PT15M'
`$gjor = New-ScheduledTaskAction -Execute '$program\python\pythonw.exe' -Argument '-m epostkopi --oppsett "$oppsett" hent' -WorkingDirectory `$rot
`$regler = New-ScheduledTaskSettingsSet -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Days 3) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName '$jobb' -Force -Principal `$hvem -Action `$gjor -Settings `$regler -Trigger (New-ScheduledTaskTrigger -Daily -At '05:20'), `$logon -Description 'Henter ny e-post til den lokale kopien. Bare lesing. Se epostkopi/README.md' | Out-Null
if ('$meld') {
  # Hvert kvarter. Går den forrige runden ennå, startes ingen ny
  `$gjor = New-ScheduledTaskAction -Execute '$program\python\pythonw.exe' -Argument '-m epostkopi --oppsett "$oppsett" meldinger' -WorkingDirectory `$rot
  Register-ScheduledTask -TaskName '$meldJobb' -Force -Principal `$hvem -Action `$gjor -Settings `$regler -Trigger (New-ScheduledTaskTrigger -Once -At (Get-Date).Date -RepetitionInterval (New-TimeSpan -Minutes 15)) -Description 'Henter nye meldinger fra Beeper til den lokale kopien. Bare lesing. Se epostkopi/README.md' | Out-Null
}
if ('$sok') {
  `$logon.Delay = 'PT1M'
  `$gjor = New-ScheduledTaskAction -Execute '$program\python\pythonw.exe' -Argument '-m epostkopi --oppsett "$oppsett" tjeneste' -WorkingDirectory `$rot
  `$regler = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 99 -RestartInterval (New-TimeSpan -Minutes 1) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
  Register-ScheduledTask -TaskName '$sokJobb' -Force -Principal `$hvem -Action `$gjor -Settings `$regler -Trigger `$logon -Description 'Lar Brev soke i den lokale kopien' | Out-Null
}
"@
  $feil = @((Get-Acl -LiteralPath $rot).Access | Where-Object { $_.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value -notin $sid, "S-1-5-18" })
  if ($feil -or -not (Get-Acl -LiteralPath $rot).AreAccessRulesProtected) { throw "Mappa $rot er åpen for andre enn deg. Stoppet før noe ble hentet. Si fra til Claude." }
  Write-Host "Mappa $rot er klar. Bare du og Windows selv har tilgang." -ForegroundColor Green

  # ---- Programmet ----
  New-Item -ItemType Directory -Force -Path $program | Out-Null
  Write-Host "Henter Python og programmet ..."
  Hent-Pakke $pyUrl $pySha "$program\python"
  Hent-Pakke $pakkeUrl $pakkeSha "$program\app"
  # Python skal bare finne sine egne filer og programmet vårt
  $pth = (Get-ChildItem "$program\python.ny\python*._pth").FullName
  [IO.File]::WriteAllLines($pth, @((Get-ChildItem "$program\python.ny\python*.zip").Name, ".", "..\app"))
  Bytt-Programmet
  if ($prove -and -not $installert) { Copy-Item "$prove\oppsett.json" $oppsett }
}
$kontoer = @(& $py -m epostkopi --oppsett $oppsett lag-oppsett)
if ($LASTEXITCODE -ne 0) { throw "Programmet starter ikke. Si fra til Claude." }

# ---- Innloggingen. Passord skrives rett inn i programmet, som krypterer dem med Windows ----
foreach ($k in $kontoer) {
  if ($valg -ne "2") { & $py -m epostkopi --oppsett $oppsett er-logget-inn $k; if ($LASTEXITCODE -eq 0) { continue } }
  if ($prove) { & $py "$prove\logg-inn.py" $rot $k; if ($LASTEXITCODE -ne 0) { throw "Prøveinnloggingen feilet" }; continue }
  while ($true) {
    & $py -m epostkopi --oppsett $oppsett logg-inn $k
    if ($LASTEXITCODE -eq 0) { break }
    if ((Read-Host "Skriv p for å prøve $k igjen, eller h for å hoppe over den nå") -ne "p") { break }
  }
}

if (-not $prove) {
  & $py -m epostkopi --oppsett $oppsett koble-vakt
  if ($LASTEXITCODE -ne 0) { Write-Host "Kopien virker, men vakta er ikke koblet til. Si fra til Claude." -ForegroundColor Yellow }
}
if ($valg -eq "sok") {
  & $py -m epostkopi --oppsett $oppsett slaa-paa-indeks
  & $py -m epostkopi --oppsett $oppsett tjeneste-nokkel | Out-Null
}
# Søket startes også etter en vanlig oppdatering når det er slått på fra før; ellers sto det stille til neste pålogging
if ($valg -eq "sok" -or ($valg -eq "1" -and (Get-ScheduledTask -TaskName $sokJobb -ErrorAction SilentlyContinue))) {
  try { Start-ScheduledTask -TaskName $sokJobb } catch { }
  foreach ($i in 1..15) { Start-Sleep 1; $gaar = Get-Process pythonw -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith("$program\", "OrdinalIgnoreCase") }; if ($gaar) { break } }
  if (-not $gaar) { Start-Process "$program\python\pythonw.exe" -ArgumentList "-m epostkopi --oppsett `"$oppsett`" tjeneste" -WorkingDirectory $rot }
}
try { Start-ScheduledTask -TaskName $jobb }
catch { Start-Process "$program\python\pythonw.exe" -ArgumentList "-m epostkopi --oppsett `"$oppsett`" hent" -WorkingDirectory $rot }
if ($harBeeper) {
  try { Start-ScheduledTask -TaskName $meldJobb } catch { Write-Host "Meldingene begynner innen et kvarter." }
} elseif ($valg -ne "sok") { Write-Host "Meldingene er ikke med: fant ikke nøkkelen til Beeper-lytteren på denne PC-en. Si fra til Claude." -ForegroundColor Yellow }
# Den gamle Beeper-lytteren (beeper-lytter/): ny utgave som hopper over samtaler der meldingene forsvinner (Tor 23.12.2026)
$lytter = Join-Path $env:USERPROFILE "beeper-lytter\beeper.mjs"
if (-not $prove -and $valg -in "1", "sok" -and (Test-Path -LiteralPath $lytter)) {
  try {
    Invoke-WebRequest "https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/beeper-lytter/beeper.mjs" -OutFile "$lytter.ny" -UseBasicParsing
    if (-not (Select-String -LiteralPath "$lytter.ny" -SimpleMatch "messageExpirySeconds" -Quiet)) { throw "feil fil" }
    Move-Item -LiteralPath "$lytter.ny" $lytter -Force
    Stop-ScheduledTask -TaskName "Beeper-lytter" -ErrorAction SilentlyContinue
    Get-CimInstance Win32_Process -Filter "Name='node.exe'" | Where-Object { $_.CommandLine -like "*beeper-lytter\beeper.mjs*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Seconds 2
    Start-ScheduledTask -TaskName "Beeper-lytter"
    Write-Host "Beeper-lytteren er oppdatert."
  } catch { Write-Host "Beeper-lytteren ble ikke oppdatert ($($_.Exception.Message)). Alt annet er i orden. Si fra til Claude." -ForegroundColor Yellow }
}
if ($valg -eq "sok") {
  # Adressen i Tailscale og QR-koden til Brev. Nøkkelen står bare i koden, aldri som tekst
  Write-Host "`nSøket er slått på. Kobler det til Brev ..." -ForegroundColor Cyan
  & $py -m epostkopi --oppsett $oppsett koble-brev
  if ($LASTEXITCODE -ne 0) { Write-Host "`nKopien og søket går, men Brev er ikke koblet til ennå. Gjør det som står over." -ForegroundColor Yellow; return }
  Write-Host "`nFerdig. Du kan lukke vinduet. Ny telefon, eller vil du se koden igjen: lim inn den samme linja." -ForegroundColor Green
  return
}
Write-Host "`nFerdig. E-posten hentes nå i bakgrunnen, uten vindu. Første gang tar det noen timer." -ForegroundColor Green
Write-Host "Etterpå går den av seg selv hver morgen kl. 05:20, og et kvarter etter at du logger på Windows."
if ($harBeeper) { Write-Host "Meldingene i Beeper hentes også, rolig. De eldste kan ta noen dager. Beeper må være åpen." }
Write-Host "Kopien ligger i $rot\data. Du kan lukke vinduet."
