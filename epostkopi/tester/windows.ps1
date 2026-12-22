# Prøver windows/installer.ps1 på en ekte Windows (GitHub) med en egen disk F: og oppdiktet e-post. Kjøres av .github/workflows/epostkopi.yml
$ErrorActionPreference = "Stop"
function Krev($sant, $hva) { if (-not $sant) { throw "FEILET: $hva" }; Write-Host "  bestått: $hva" -ForegroundColor Green }
$her = "$PWD\epostkopi"; $rot = "F:\E-postkopi"

"create vdisk file=C:\prove.vhdx maximum=3000 type=expandable`nselect vdisk file=C:\prove.vhdx`nattach vdisk`ncreate partition primary`nformat fs=ntfs quick`nassign letter=F" | diskpart | Out-Null
Krev (Test-Path F:\) "egen disk F:"
# Som på PC-en: disken er delt med alle, og en annen bruker finnes
icacls F:\ /grant "*S-1-1-0:(OI)(CI)F" | Out-Null
"ja" | Set-Content F:\apen.txt
$pw = "Prove-" + [guid]::NewGuid()
New-LocalUser hakopi -Password (ConvertTo-SecureString $pw -AsPlainText -Force) | Out-Null
New-SmbShare -Name Arbeidsdisk -Path F:\ -FullAccess Everyone | Out-Null

$prove = "C:\prove"; New-Item -ItemType Directory $prove | Out-Null
$env:PYTHONUTF8 = "1"
python "$her\bygg_pakke.py" "$prove\epostkopi.zip"
@{ minsteLedigGB = 0; maksMbit = 0; indeks = $true; googleKlient = "x"; tjeneste = @{ port = 8765 }; kontoer = @(
    @{ navn = "sparhell"; type = "imap"; bruker = "ola@example.com"; tjener = "127.0.0.1"; port = 10143; tls = $false },
    @{ navn = "gmail"; type = "gmail"; bruker = "ola@gmail.example"; proveserver = 10144 }) } | ConvertTo-Json -Depth 5 |
  ForEach-Object { [IO.File]::WriteAllText("$prove\oppsett.json", $_) }
@"
import sys
from epostkopi.hemmelig import Nokler
n = Nokler(sys.argv[1] + '/nokler')
n.lagre('sparhell', 'hemmelig')
n.lagre('gmail', 'fornyer-1')
"@ | Set-Content -Encoding ASCII "$prove\logg-inn.py"
$env:PYTHONPATH = $her
$server = Start-Process python -ArgumentList "-m tester.proveserver 10143 10144" -WorkingDirectory $her -PassThru -WindowStyle Hidden
Start-Sleep 3
$env:PYTHONPATH = ""

function Installer($valg) {
  $env:EPOSTKOPI_PROVE = $prove; $env:EPOSTKOPI_VALG = $valg
  Get-Content -Raw -Encoding UTF8 "$her\windows\installer.ps1" | Invoke-Expression
}
function Vent-Paa-Kopi($antall) {
  foreach ($i in 1..60) {
    if ((Test-Path "$rot\logg\logg.txt") -and @(Select-String -Path "$rot\logg\logg.txt" -Pattern "gmail: ok").Count -ge $antall -and (Get-ScheduledTask "E-postkopi").State -eq "Ready") { return $true }
    Start-Sleep 1
  }
  $false
}

Write-Host "== Første installasjon"
Installer ""
$i = Get-ScheduledTaskInfo "E-postkopi"
if (Vent-Paa-Kopi 1) { Write-Host "  bestått: den planlagte jobben hentet selv (resultat $((Get-ScheduledTaskInfo 'E-postkopi').LastTaskResult))" -ForegroundColor Green }
else {
  Write-Host "::warning::Den planlagte jobben startet ikke her (ingen er logget på skjermen, resultat $($i.LastTaskResult)). Kjører samme kommando direkte."
  $a = (Get-ScheduledTask "E-postkopi").Actions[0]
  Start-Process $a.Execute -ArgumentList $a.Arguments -WorkingDirectory $a.WorkingDirectory -Wait
}
Get-Content -Encoding UTF8 "$rot\logg\logg.txt"
Krev (@(Get-ChildItem "$rot\data" -Recurse -Filter *.eml).Count -eq 27) "alle e-postene er hentet, ett eksemplar av hver"
Krev (-not (Select-String -Path "$rot\nokler\*" -Pattern "hemmelig|fornyer" -Quiet)) "innloggingen er kryptert"
$t = Get-ScheduledTask "E-postkopi"
Krev ($t.Principal.LogonType -eq "Interactive" -and $t.Principal.RunLevel -eq "Limited" -and $t.Settings.StartWhenAvailable -and $t.Actions[0].Execute -like "*pythonw.exe") "jobben kjører som brukeren, uten vindu, og tar igjen det tapte"
Krev ($t.Triggers.Count -eq 2) "daglig og etter pålogging"

Write-Host "== Tilganger"
$navn = @((Get-Acl $rot).Access | ForEach-Object { $_.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value } | Sort-Object -Unique)
Krev ($navn.Count -eq 2 -and $navn -contains "S-1-5-18") "bare brukeren og systemet står på mappa"
$fil = (Get-ChildItem "$rot\data" -Recurse -Filter *.eml | Select-Object -First 1).FullName
Krev (@((Get-Acl $fil).Access | Where-Object { $_.IdentityReference -match "Everyone|Users|hakopi|Administrators" }).Count -eq 0) "e-postfilene har arvet det samme"
net use \\localhost\Arbeidsdisk /user:hakopi $pw | Out-Null
Krev ((Get-Content \\localhost\Arbeidsdisk\apen.txt) -eq "ja") "hakopi kommer inn på delingen (kontroll av prøven)"
$inne = $true; try { Get-ChildItem \\localhost\Arbeidsdisk\E-postkopi -ErrorAction Stop | Out-Null } catch [UnauthorizedAccessException] { $inne = $false }
Krev (-not $inne) "hakopi kommer ikke inn i mappa gjennom delingen"
$inne = $true; try { [IO.File]::ReadAllBytes($fil.Replace("F:\", "\\localhost\Arbeidsdisk\")) | Out-Null } catch { $inne = $false }
Krev (-not $inne) "hakopi får ikke lest en e-post selv med hele stien"
net use \\localhost\Arbeidsdisk /delete | Out-Null

Write-Host "== Kjøre om igjen"
$for = (Get-Item "$rot\nokler\gmail.dpapi").LastWriteTime
Installer "1"
if (-not (Vent-Paa-Kopi 2)) { Write-Host "::warning::Jobben startet ikke av seg selv etter oppdatering" }
Krev ((Get-Item "$rot\nokler\gmail.dpapi").LastWriteTime -eq $for) "innloggingen er beholdt"
Krev (@(Get-ChildItem "$rot\data" -Recurse -Filter *.eml).Count -eq 27) "ingen dobbel e-post"

Write-Host "== Søket (av til vanlig)"
Krev (-not (Get-ScheduledTask "E-postkopi (søk)" -ErrorAction SilentlyContinue)) "søketjenesten er ikke slått på av vanlig installasjon"
Installer "sok"
Start-Sleep 5
$py = "$rot\program\python\python.exe"
$n = & $py -m epostkopi --oppsett "$rot\oppsett.json" tjeneste-nokkel
if (-not (Get-NetTCPConnection -LocalPort 8765 -State Listen -ErrorAction SilentlyContinue)) {
  Write-Host "::warning::Søkejobben startet ikke av seg selv her. Starter samme kommando direkte."
  $a = (Get-ScheduledTask "E-postkopi (søk)").Actions[0]; Start-Process $a.Execute -ArgumentList $a.Arguments; Start-Sleep 5
}
$lytter = @(Get-NetTCPConnection -LocalPort 8765 -State Listen)
Krev ($lytter.Count -eq 1 -and $lytter[0].LocalAddress -eq "127.0.0.1") "søket lytter bare på maskinen selv"
$s = Invoke-RestMethod "http://127.0.0.1:8765/sok?q=vinn" -Headers @{ Authorization = "Bearer $n" }
Krev ($s.treff.Count -eq 1 -and $s.treff[0].messageId -eq "prove-99@example.com") "søket svarer ($($s.ms) ms)"

New-Item -ItemType Directory flytt | Out-Null
Get-Process python, pythonw | Where-Object { $_.Path -like "$rot*" } | Stop-Process -Force; Start-Sleep 1
Copy-Item -Recurse "$rot\data" flytt\data; Copy-Item "$prove\oppsett.json", "$prove\logg-inn.py" flytt\

Write-Host "== Avinstallering"
Installer "3"
Krev (-not (Get-ScheduledTask "E-postkopi*" -ErrorAction SilentlyContinue)) "jobbene er borte"
Krev (-not (Test-Path "$rot\nokler") -and -not (Test-Path "$rot\program")) "programmet og innloggingene er borte"
Krev (@(Get-ChildItem "$rot\data" -Recurse -Filter *.eml).Count -eq 27) "kopien ligger igjen"
Installer ""
Krev (Test-Path "$rot\nokler\gmail.dpapi") "kan installeres på nytt over den gamle kopien"
Stop-Process $server -Force
exit 0
