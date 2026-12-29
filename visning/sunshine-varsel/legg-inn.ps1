# Legger inn Sunshine-varselet i Lokal KI. Startes bare av Tor («Legg inn Sunshine-varselet.cmd»). Går noe galt, settes alt tilbake.
param([string]$Rot = (Split-Path $PSScriptRoot), [int]$Port = 9932, [switch]$Ja)
$ErrorActionPreference = 'Stop'
$ny = Join-Path $PSScriptRoot 'filer'; $kopi = $null
function Tilstand { Invoke-RestMethod "http://localhost:$Port/api/tilstand" -TimeoutSec 15 }
function Omstart { try { Invoke-RestMethod "http://localhost:$Port/api/omstart" -Method Post -Headers @{ 'X-LokalKI' = '1' } -ContentType 'application/json' -Body '{}' -TimeoutSec 15 | Out-Null } catch { } }
function VentOppe { foreach ($i in 1..45) { Start-Sleep 2; try { if ((Tilstand).PSObject.Properties['strom']) { return $true } } catch { } }; return $false }
try {
  # 1. Er filene de samme som da dette ble laget?
  $liste = @((Get-Content -LiteralPath (Join-Path $PSScriptRoot 'liste.json') -Raw -Encoding UTF8 | ConvertFrom-Json) | ForEach-Object { $_ })
  foreach ($f in $liste) {
    $n = Join-Path $ny $f.fil; $g = Join-Path $Rot $f.fil
    if ((Get-FileHash -LiteralPath $n -Algorithm SHA256).Hash -ne $f.ny) { throw "$($f.fil) i pakken er skadet." }
    $har = if (Test-Path -LiteralPath $g) { (Get-FileHash -LiteralPath $g -Algorithm SHA256).Hash } else { '' }
    if ($har -ne $f.gammel -and $har -ne $f.ny) { throw "$($f.fil) er endret av en annen chat i mellomtiden." }
  }
  # 2. Er noe i gang?
  $t = Tilstand
  if (@($t.lastet | Where-Object { $_ }).Count -or $t.flere.gaar) {
    Write-Host 'En modell er lastet nå. Går testen fortsatt, blir den avbrutt.' -ForegroundColor Yellow
    if (-not $Ja -and (Read-Host 'Skriv j for å legge inn likevel, eller trykk Enter for å vente til senere') -ne 'j') { Write-Host 'Ingenting er endret.'; return }
  }
  # 3. Windows-oppgaven trenger administrator
  Write-Host 'Windows spør om lov. Svar Ja.'
  $svar = Join-Path ([IO.Path]::GetTempPath()) "lokalki-$([Guid]::NewGuid().ToString('N')).txt"
  $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
  Start-Process powershell.exe -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $PSScriptRoot 'oppgave.ps1')`" -Sid $sid -Svar `"$svar`""
  $s = if (Test-Path -LiteralPath $svar) { [IO.File]::ReadAllText($svar); Remove-Item -LiteralPath $svar } else { 'fikk ikke svar' }
  if ($s -ne 'ok') { throw "Oppgaven ble ikke laget: $s." }
  # 4. Kopi av det gamle, så de nye filene
  $k = Join-Path $Rot ('backup\' + (Get-Date -Format 'yyyy-MM-dd-HHmm') + '-foer-sunshine')
  foreach ($fil in @($liste | Where-Object { $_.gammel } | ForEach-Object { $_.fil }) + 'tjeneste.ps1') {
    $til = Join-Path $k $fil; [void][IO.Directory]::CreateDirectory((Split-Path $til)); Copy-Item -LiteralPath (Join-Path $Rot $fil) -Destination $til
  }
  $kopi = $k
  foreach ($f in $liste) { Copy-Item -LiteralPath (Join-Path $ny $f.fil) -Destination (Join-Path $Rot $f.fil) -Force }
  Write-Host 'Starter Lokal KI på nytt'
  Omstart
  if (-not (VentOppe)) { throw 'Den nye utgaven startet ikke.' }
  Write-Host 'Ferdig. Trykk F5 på siden til Lokal KI.' -ForegroundColor Green
} catch {
  $feil = $_.Exception.Message
  if ($kopi) {
    foreach ($f in $liste) { if ($f.gammel) { Copy-Item -LiteralPath (Join-Path $kopi $f.fil) -Destination (Join-Path $Rot $f.fil) -Force } }
    Omstart; Write-Host "$feil Alt er satt tilbake som før. Si fra til Claude." -ForegroundColor Yellow
  } else { Write-Host "$feil Lokal KI er ikke endret. Si fra til Claude." -ForegroundColor Yellow }
}
