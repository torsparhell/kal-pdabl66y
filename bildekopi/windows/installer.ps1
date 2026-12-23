# Bildekopi på Windows (Tor 23.12.2026): egen kopi av iCloud-bildene, som ikke følger med når noe slettes i iCloud.
# Kjør i PowerShell:  irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/bildekopi/windows/installer.ps1 | iex
# Lager mappa på N: med tilganger, henter Python og programmet, og setter opp den faste jobben. Rører aldri iCloud-mappa,
# roten av disken eller andres mapper. Kan kjøres flere ganger. Les bildekopi/README.md.
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$pyUrl = "https://www.python.org/ftp/python/3.14.11/python-3.14.11-embed-amd64.zip"
$pySha = "52b9775fe08eb7344068fb2ea161482cd78fdccbbe921603271cd60aaaec5964"
$pakkeUrl = "https://github.com/torsparhell/kal-pdabl66y/releases/download/bildekopi/bildekopi-1.0.0.zip"
$pakkeSha = "b3a1633b3c40fb95bbdb6ed319e22419c8a1e15fa20518d33e6cf413d0ba58a7"
$jobb = "Bildekopi"

# Annen mappe: sett $env:BILDEKOPI_MAPPE først. Aldri på C: (Tor)
$rot = if ($env:BILDEKOPI_MAPPE) { $env:BILDEKOPI_MAPPE } else { "N:\Bildekopi" }
$prove = $env:BILDEKOPI_PROVE   # bare for testene på GitHub: mappe med ferdig pakke og oppsett.json
if ($prove) { $pakkeUrl = "$prove\bildekopi.zip"; $pakkeSha = (Get-FileHash $pakkeUrl).Hash }

Write-Host "`n== Egen kopi av iCloud-bildene ==" -ForegroundColor Cyan
if ($rot.Substring(0, 2) -eq $env:SystemDrive) { throw "Kopien skal ikke ligge på $($env:SystemDrive). Ingenting er endret." }
$vol = Get-Volume -DriveLetter $rot[0] -ErrorAction SilentlyContinue
if (-not $vol) { throw "Finner ikke disken $($rot.Substring(0, 2)). Ingenting er endret." }
if ($vol.FileSystemType -notin "NTFS", "ReFS") { throw "$($rot.Substring(0, 2)) er $($vol.FileSystemType) og kan ikke ha egne tilganger på mappa. Ingenting er endret. Si fra til Claude." }
$program = "$rot\program"; $oppsett = "$rot\oppsett.json"; $py = "$program\python\python.exe"
$installert = Test-Path -LiteralPath $oppsett
if (-not $installert -and (Test-Path -LiteralPath $rot) -and (Get-ChildItem -LiteralPath $rot -Force | Where-Object Name -NotIn "bilder", "liste", "skadet", "arbeid", "logg", "nokler", "program", "STATUS.txt" | Select-Object -First 1)) {
  throw "$rot finnes fra før og inneholder noe annet. Ingenting er endret. Si fra til Claude."
}
$valg = if ($env:BILDEKOPI_VALG) { $env:BILDEKOPI_VALG } elseif (-not $installert) { "1" } else {
  Write-Host "Bildekopien er installert fra før. Hva vil du gjøre?"
  Write-Host "  1  Oppdatere programmet (kopien beholdes)"
  Write-Host "  2  Fortsette etter STOPPET (bare når du vet hvorfor mange bilder er endret eller borte)"
  Write-Host "  3  Avinstallere (kopien beholdes)"
  Read-Host "Skriv 1, 2 eller 3"
}
if ($valg -notin "1", "2", "3") { throw "Stoppet. Ingenting er endret." }
if ($valg -ne "1" -and -not $installert) { throw "Bildekopien er ikke installert. Ingenting er endret." }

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
  Stop-ScheduledTask -TaskName $jobb -ErrorAction SilentlyContinue
  Get-Process python, pythonw -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith("$program\", "OrdinalIgnoreCase") } | Stop-Process -Force
  Start-Sleep -Seconds 1
}

function Hent-Pakke($url, $sha, $til) {
  $fil = "$program\nedlastet.zip"
  if (Test-Path -LiteralPath $url) { Copy-Item -LiteralPath $url $fil } else { Invoke-WebRequest $url -OutFile $fil -UseBasicParsing }
  if ((Get-FileHash -LiteralPath $fil -Algorithm SHA256).Hash -ne $sha) {
    Remove-Item -LiteralPath $fil
    throw "Fila fra $url er ikke den som er kontrollert. Den er slettet. Si fra til Claude."
  }
  if (Test-Path -LiteralPath $til) { Remove-Item -LiteralPath $til -Recurse -Force }
  Expand-Archive -LiteralPath $fil -DestinationPath $til
  Remove-Item -LiteralPath $fil
}

$sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value

# ---- Avinstallering ----
if ($valg -eq "3") {
  Stopp-Programmet
  Som-Administrator "Unregister-ScheduledTask -TaskName '$jobb' -Confirm:`$false -ErrorAction SilentlyContinue"
  foreach ($m in "program", "arbeid", "logg", "oppsett.json") { if (Test-Path -LiteralPath "$rot\$m") { Remove-Item -LiteralPath "$rot\$m" -Recurse -Force } }
  Write-Host "Programmet og den faste jobben er fjernet." -ForegroundColor Green
  Write-Host "Kopien av bildene ligger fortsatt i $rot\bilder. Ingenting i iCloud er rørt. Si fra til Claude, så slås vakta av."
  return
}

# ---- Mappa, programmet og den faste jobben ----
if ($valg -eq "1") {
  $ledig = [math]::Round($vol.SizeRemaining / 1GB)
  if ($ledig -lt 60 -and -not $installert -and -not $prove) { throw "Bare $ledig GB ledig på $($rot.Substring(0, 2)). Ingenting er endret." }
  Stopp-Programmet
  # Bare denne brukeren og systemet. Arver ingenting fra disken, så det gjelder også gjennom delingene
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
`$hvem = New-ScheduledTaskPrincipal -UserId `$sid -LogonType Interactive -RunLevel Limited
`$logon = New-ScheduledTaskTrigger -AtLogOn -User (New-Object Security.Principal.SecurityIdentifier `$sid).Translate([Security.Principal.NTAccount]).Value
`$logon.Delay = 'PT10M'
`$daglig = New-ScheduledTaskTrigger -Daily -At '02:10'
`$daglig.Repetition = (New-ScheduledTaskTrigger -Once -At '02:10' -RepetitionInterval (New-TimeSpan -Hours 4) -RepetitionDuration (New-TimeSpan -Hours 23)).Repetition
`$gjor = New-ScheduledTaskAction -Execute '$program\python\pythonw.exe' -Argument '-m bildekopi --oppsett "$oppsett" kopier' -WorkingDirectory `$rot
`$regler = New-ScheduledTaskSettingsSet -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Days 7) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName '$jobb' -Force -Principal `$hvem -Action `$gjor -Settings `$regler -Trigger `$daglig, `$logon -Description 'Kopierer nye iCloud-bilder. Sletter aldri noe. Se bildekopi/README.md' | Out-Null
"@
  $feil = @((Get-Acl -LiteralPath $rot).Access | Where-Object { $_.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value -notin $sid, "S-1-5-18" })
  if ($feil -or -not (Get-Acl -LiteralPath $rot).AreAccessRulesProtected) { throw "Mappa $rot er åpen for andre enn deg. Stoppet før noe ble kopiert. Si fra til Claude." }
  Write-Host "Mappa $rot er klar. Bare du og Windows selv har tilgang." -ForegroundColor Green

  New-Item -ItemType Directory -Force -Path $program | Out-Null
  Write-Host "Henter Python og programmet ..."
  Hent-Pakke $pyUrl $pySha "$program\python"
  Hent-Pakke $pakkeUrl $pakkeSha "$program\app"
  # Python skal bare finne sine egne filer og programmet vårt
  $pth = (Get-ChildItem "$program\python\python*._pth").FullName
  [IO.File]::WriteAllLines($pth, @((Get-ChildItem "$program\python\python*.zip").Name, ".", "..\app"))
  if ($prove -and -not $installert) { Copy-Item "$prove\oppsett.json" $oppsett }
  & $py -m bildekopi --oppsett $oppsett lag-oppsett
  if ($LASTEXITCODE -ne 0) { throw "Programmet starter ikke. Si fra til Claude." }
}
if ($valg -eq "2") {
  Stopp-Programmet
  & $py -m bildekopi --oppsett $oppsett godkjenn
  if ($LASTEXITCODE -ne 0) { throw "Fikk ikke godkjent. Si fra til Claude." }
}

$ErrorActionPreference = "Continue"      # Windows PowerShell gjør ellers en linje på stderr til en feil
& $py -m bildekopi --oppsett $oppsett finn 2>&1 | ForEach-Object { Write-Host "$_" }
$fant = $LASTEXITCODE -eq 0
$ErrorActionPreference = "Stop"
try { Start-ScheduledTask -TaskName $jobb }
catch { Start-Process "$program\python\pythonw.exe" -ArgumentList "-m bildekopi --oppsett `"$oppsett`" kopier" -WorkingDirectory $rot }
if (-not $fant) {
  Write-Host "`nProgrammet er på plass, men venter på iCloud. Gjør det som står over, og lim inn den samme linja igjen (velg 1)." -ForegroundColor Yellow
  return
}
Write-Host "`nFerdig. Bildene kopieres nå i bakgrunnen, uten vindu. Første gang kan det ta et døgn eller mer." -ForegroundColor Green
Write-Host "Se hvor langt den er kommet: åpne $rot\STATUS.txt. Bildene ligger i $rot\bilder. Du kan lukke vinduet."
