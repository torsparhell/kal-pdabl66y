# Slår av museakselerasjonen i Windows mens Moonbum er koblet til, og setter den tilbake etterpå (Tor 22.12.2026).
# Kjør i PowerShell:  irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/visning/musaks/installer.ps1 | iex
# Fjern igjen:        $env:MUSAKS='fjern'; irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/visning/musaks/installer.ps1 | iex
# Legger ett lite program i F:\Musaks og én linje i Vibepollos innstillinger. Kan kjøres flere ganger. Les README.md.
$ErrorActionPreference = "Stop"
$kilde = "https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/visning/musaks"
$mappe = "F:\Musaks"   # Tor 22.12.2026: aldri på C:
$exe = "$mappe\musaks.exe"
$fjern = $env:MUSAKS -eq "fjern"
$nokkel = "global_state_cmd"   # Vibepollo: kjøres når første klient kobler til, uansett app
$logon = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run"
$utf8 = New-Object Text.UTF8Encoding($false)

# 1. Trenger administrator og Windows PowerShell 5.1 (den kan oversette programmet)
$meg = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $meg.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -or $PSVersionTable.PSEdition -eq "Core") {
  Write-Host "Windows spør om lov til å gjøre endringer. Svar Ja. Resten skjer i det nye vinduet."
  $sett = if ($fjern) { "`$env:MUSAKS='fjern'; " } else { "" }
  Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -NoExit -Command `"${sett}irm $kilde/installer.ps1 | iex`""
  return
}
$env:MUSAKS = $null

# 2. Finn Vibepollo gjennom tjenesten
$tjeneste = Get-CimInstance Win32_Service -Filter "Name='ApolloService'"
if (-not $tjeneste) { throw "Finner ikke Vibepollo (tjenesten ApolloService). Ingenting er endret. Si fra til Claude." }
if ($tjeneste.PathName -notmatch '^\s*(?:"([^"]+)"|(\S.*?\.exe))') { throw "Forstår ikke hvor Vibepollo ligger. Ingenting er endret." }
$svc = if ($Matches[1]) { $Matches[1] } else { $Matches[2] }
$conf = Join-Path (Split-Path (Split-Path $svc)) "config\sunshine.conf"
if (-not (Test-Path -LiteralPath $conf)) { throw "Finner ikke $conf. Ingenting er endret. Si fra til Claude." }
$tekst = [IO.File]::ReadAllText($conf)
$port = if ($tekst -match '(?m)^[ \t]*port[ \t]*=[ \t]*(\d+)') { [int]$Matches[1] } else { 47989 }

function Ny-Tekst($tekst, $legg) {
  # Bytter bare vår egen kommando i lista; andres kommandoer og resten av fila står urørt
  $linjer = [regex]::Matches($tekst, "(?m)^[ \t]*$nokkel[ \t]*=[ \t]*([^\r\n]*)(\r?\n|\z)")
  if ($linjer.Count -gt 1) { throw "$nokkel står flere ganger i $conf. Ingenting er endret. Si fra til Claude." }
  $andre = @()
  if ($linjer.Count -and $linjer[0].Groups[1].Value.Trim()) {
    try { $liste = ConvertFrom-Json $linjer[0].Groups[1].Value } catch { throw "Forstår ikke $nokkel i $conf. Ingenting er endret. Si fra til Claude." }
    $andre = @($liste | Where-Object { $_ -and "$($_.do) $($_.undo)" -notlike "*musaks.exe*" })
  }
  if ($legg) { $andre += [pscustomobject]@{ do = "$exe --start $port"; undo = "$exe --rydd"; elevated = $false } }
  $ny = if ($andre.Count) { "$nokkel = [" + (($andre | ForEach-Object { ConvertTo-Json $_ -Compress -Depth 5 }) -join ",") + "]" } else { "" }
  if ($linjer.Count) {
    $m = $linjer[0]
    $inn = if ($ny) { $ny + $m.Groups[2].Value } else { "" }
    return $tekst.Substring(0, $m.Index) + $inn + $tekst.Substring($m.Index + $m.Length)
  }
  if (-not $ny) { return $tekst }
  $skille = if ($tekst -and -not $tekst.EndsWith("`n")) { "`n" } else { "" }
  return $tekst + $skille + $ny + "`n"
}
$nyTekst = Ny-Tekst $tekst (-not $fjern)

# 3. Vibepollo må startes på nytt. Er noen koblet til nå, brytes strømmen
if ($nyTekst -ne $tekst -and (Get-NetUDPEndpoint -LocalPort ($port + 9) -ErrorAction SilentlyContinue)) {
  Write-Host "Noen er koblet til PC-en nå. Vibepollo må startes på nytt, og da brytes strømmen i noen sekunder." -ForegroundColor Yellow
  if ((Read-Host "Gå videre? (j/n)") -ne "j") { throw "Stoppet. Ingenting er endret." }
}

# 4. Programmet: oversettes her på PC-en av Windows selv
function Stopp-Vakt {
  Get-Process musaks -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe } | Stop-Process -Force
  if (Test-Path -LiteralPath $exe) { Start-Process $exe "--rydd" -Wait }
}
if (-not $fjern) {
  if (-not (Test-Path "F:\")) { throw "Finner ikke disken F:. Ingenting er endret." }
  New-Item -ItemType Directory -Force -Path $mappe | Out-Null
  $kode = Invoke-RestMethod "$kilde/Musaks.cs"
  $prove = "$mappe\musaks-ny.exe"
  Remove-Item -LiteralPath $prove -Force -ErrorAction SilentlyContinue
  Add-Type -TypeDefinition $kode -OutputAssembly $prove -OutputType WindowsApplication -ReferencedAssemblies System.dll
  $svar = (Start-Process $prove "--prov" -Wait -PassThru).ExitCode
  if ($svar -ne 0) { Remove-Item -LiteralPath $prove -Force; throw "Windows lot ikke programmet endre akselerasjonen (kode $svar). Vibepollo er ikke endret. Si fra til Claude." }
  Stopp-Vakt
  Move-Item -LiteralPath $prove -Destination $exe -Force
  # Logger du inn mens Moonbum alt er koblet til (etter omstart), har Vibepollo ikke fått kjørt kommandoen
  Set-ItemProperty -Path $logon -Name "Musaks" -Value "$exe --start $port"
}

# 5. Vibepollos innstillinger: kopi først, og tilbake til kopien hvis Vibepollo ikke starter
if ($nyTekst -ne $tekst) {
  $kopi = Join-Path $(if (Test-Path $mappe) { $mappe } else { Split-Path $conf }) ("sunshine.conf." + (Get-Date -Format "yyyyMMdd-HHmmss"))
  Stop-Service ApolloService -Force
  $naa = [IO.File]::ReadAllText($conf)
  Copy-Item -LiteralPath $conf -Destination $kopi
  try {
    [IO.File]::WriteAllText($conf, (Ny-Tekst $naa (-not $fjern)), $utf8)
    Start-Service ApolloService
    Start-Sleep 8
    if ((Get-Service ApolloService).Status -ne "Running") { throw "Vibepollo startet ikke" }
  } catch {
    $feil = $_
    Stop-Service ApolloService -Force -ErrorAction SilentlyContinue
    Copy-Item -LiteralPath $kopi -Destination $conf -Force
    Start-Service ApolloService
    throw "Gikk ikke: $feil. Innstillingene i Vibepollo er satt tilbake. Si fra til Claude."
  }
}

# 6. Fjerning
if ($fjern) {
  Stopp-Vakt
  Remove-ItemProperty -Path $logon -Name "Musaks" -ErrorAction SilentlyContinue
  if (Test-Path -LiteralPath $mappe) { Remove-Item -LiteralPath $mappe -Recurse -Force }
  Write-Host "Fjernet. Museakselerasjonen er som før." -ForegroundColor Green
  return
}

# 7. Pekerfarten: Moonbum regner med midten (10). Endres ikke, bare sagt fra om
$fart = (Get-ItemProperty "HKCU:\Control Panel\Mouse").MouseSensitivity
if ($fart -ne "10") { Write-Host "Obs: pekerfarten i Windows er $fart (midten er 10). Da følger bildet ikke helt nøyaktig. Si fra til Claude." -ForegroundColor Yellow }
Write-Host "Ferdig. Museakselerasjonen slås av når Moonbum kobler til, og på igjen like etter at den kobler fra." -ForegroundColor Green
