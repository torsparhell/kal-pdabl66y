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
@{ minsteLedigGB = 0; maksMbit = 0; indeks = $true; nyeKontoer = $false; googleKlient = "x"; tjeneste = @{ port = 8765 }; kontoer = @(
    @{ navn = "sparhell"; type = "imap"; bruker = "ola@example.com"; tjener = "127.0.0.1"; port = 10143; tls = $false },
    @{ navn = "gmail"; type = "gmail"; bruker = "ola@gmail.example"; proveserver = 10144 }) } | ConvertTo-Json -Depth 5 |
  ForEach-Object { [IO.File]::WriteAllText("$prove\oppsett.json", $_) }
@"
import sys
from epostkopi.hemmelig import Nokler
n = Nokler(sys.argv[1] + '/nokler')
for navn in sys.argv[2:] or ('sparhell', 'gmail'):
    n.lagre(navn, 'hemmelig' if navn == 'sparhell' else 'fornyer-1')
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

# Skriptet sender koden som krever administrator på kommandolinja, gjennom «runas». Her er den dobbelt så lang som i dag
$b64 = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes("#" + ("x" * 9000) + "`nexit 7"))
Krev ((Start-Process powershell.exe -Verb RunAs -Wait -PassThru -ArgumentList "-NoProfile -EncodedCommand $b64").ExitCode -eq 7) "lang kode til administrator kommer hel fram"

Write-Host "== Første installasjon"
Installer ""
Krev (-not (Get-ScheduledTask "E-postkopi (meldinger)" -ErrorAction SilentlyContinue)) "uten Beeper på PC-en: meldingene er ikke med, resten går"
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

[IO.File]::WriteAllText("$prove\krypto.py", @"
import io, sys
from epostkopi import tekst
p = tekst._pypdf()
from pypdf._crypt_providers import crypt_provider
w, b = p.PdfWriter(), io.BytesIO()
w.add_blank_page(100, 100)
w.encrypt('', 'eier', algorithm='AES-256')
w.write(b)
ut = tekst.Vedleggsleser()('pdf', b.getvalue())
sys.exit(crypt_provider[0] != 'pycryptodome' or len(p.PdfReader(io.BytesIO(b.getvalue())).pages) != 1)
"@)
& "$rot\program\python\python.exe" "$prove\krypto.py"
Krev ($LASTEXITCODE -eq 0) "PDF-er som er kryptert uten passord, kan leses med det som følger med pakken"

Write-Host "== Kjøre om igjen, mens jobbene starter midt i"
$for = (Get-Item "$rot\nokler\gmail.dpapi").LastWriteTime
"import time; time.sleep(90)" | Set-Content -Encoding ASCII "$prove\sover.py"
"while (`$true) { try { Start-Process '$rot\program\python\pythonw.exe' -ArgumentList '$prove\sover.py' } catch { }; Start-Sleep 4 }" | Set-Content -Encoding ASCII "$prove\forstyrr.ps1"
$forstyrrer = Start-Process powershell -PassThru -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File $prove\forstyrr.ps1"
Start-Sleep 3
Krev ([bool](Get-Process pythonw -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$rot*" })) "en jobb går mens det oppdateres (kontroll av prøven)"
try { Installer "1" } finally { Stop-Process $forstyrrer -Force }
Krev (-not (Get-ChildItem "$rot\program" | Where-Object Name -NotIn "python", "app", "python.gammel", "app.gammel")) "ingenting ligger igjen halvveis"
Get-Process pythonw -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$rot*" } | ForEach-Object { $c = (Get-CimInstance Win32_Process -Filter "ProcessId=$($_.Id)").CommandLine; if ($c -like "*sover.py*") { Stop-Process $_ -Force } }
if (-not (Vent-Paa-Kopi 2)) { Write-Host "::warning::Jobben startet ikke av seg selv etter oppdatering" }
Krev ((Get-Item "$rot\nokler\gmail.dpapi").LastWriteTime -eq $for) "innloggingen er beholdt"
Krev (@(Get-ChildItem "$rot\data" -Recurse -Filter *.eml).Count -eq 27) "ingen dobbel e-post"

Write-Host "== Søket (av til vanlig)"
Krev (-not (Get-ScheduledTask "E-postkopi (søk)" -ErrorAction SilentlyContinue)) "søketjenesten er ikke slått på av vanlig installasjon"
$ut = Installer "sok" 6>&1 | Out-String
Krev ($ut -match "Tailscale er ikke installert" -and $ut -match "tailscale.com/download") "uten Tailscale: sier hva som er neste trinn, og søket er likevel på"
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

Write-Host "== Koblet til Brev gjennom Tailscale (falsk tailscale.exe, ekte https med eget sertifikat)"
$vert = "visning.prove1234.ts.net"; $env:TS_PROVE = $prove
New-Item -ItemType Directory "$env:ProgramFiles\Tailscale" -Force | Out-Null
Add-Type -OutputType ConsoleApplication -OutputAssembly "$env:ProgramFiles\Tailscale\tailscale.exe" -TypeDefinition @'
using System; using System.IO;
static class P { static int Main(string[] a) {
  string m = Environment.GetEnvironmentVariable("TS_PROVE") + "\\", alt = string.Join(" ", a), serve = m + "serve.json";
  File.AppendAllText(m + "ts-logg.txt", alt + "\n");
  if (alt == "status --json") { Console.Write(File.ReadAllText(m + "status.json")); return 0; }
  if (alt == "serve status --json") { Console.Write(File.Exists(serve) ? File.ReadAllText(serve) : "{}"); return 0; }
  if (alt.EndsWith(" off")) { File.Delete(serve); return 0; }
  if (alt == "serve --bg --yes --https=443 http://127.0.0.1:8765") {
    File.WriteAllText(serve, "{\"TCP\":{\"443\":{\"HTTPS\":true}},\"Web\":{\"visning.prove1234.ts.net:443\":{\"Handlers\":{\"/\":{\"Proxy\":\"http://127.0.0.1:8765\"}}}}}"); return 0; }
  return 2; } }
'@
function Status($tilstand, $https) {
  @{ BackendState = $tilstand; Self = @{ DNSName = "$vert." }; CertDomains = @(if ($https) { $vert }) } | ConvertTo-Json | ForEach-Object { [IO.File]::WriteAllText("$prove\status.json", $_) }
}
Status "NeedsLogin" $false
$ut = & $py -m epostkopi --oppsett "$rot\oppsett.json" koble-brev | Out-String
Krev ($LASTEXITCODE -eq 3 -and $ut -match "Log in") "ikke logget inn: sier hva som er neste trinn"

$ssl = "$env:ProgramFiles\Git\usr\bin\openssl.exe"
[IO.File]::WriteAllText("$prove\ssl.cnf", "[req]`ndistinguished_name=dn`nx509_extensions=e`nprompt=no`n[dn]`nCN=$vert`n[e]`nsubjectAltName=DNS:$vert`nbasicConstraints=critical,CA:TRUE`n")
$ErrorActionPreference = "Continue"
& $ssl req -x509 -newkey rsa:2048 -nodes -days 2 -config "$prove\ssl.cnf" -keyout "$prove\n.pem" -out "$prove\s.pem" 2>&1 | Out-Null
$ErrorActionPreference = "Stop"
Get-Content "$prove\n.pem", "$prove\s.pem" | Set-Content -Encoding ASCII "$prove\begge.pem"
Import-Certificate -FilePath "$prove\s.pem" -CertStoreLocation Cert:\LocalMachine\Root | Out-Null
Add-Content "$env:SystemRoot\System32\drivers\etc\hosts" "`n127.0.0.1 $vert"
$env:PYTHONPATH = $her
$front = Start-Process python -ArgumentList "-m tester.tlsfront $prove\begge.pem 8765" -WorkingDirectory $her -PassThru -WindowStyle Hidden
$env:PYTHONPATH = ""; Start-Sleep 2
Status "Running" $true
$env:EPOSTKOPI_PROVE_SKJERM = "$prove\skjerm.txt"
$ut = Installer "sok" 6>&1 | Out-String
Write-Host $ut
Krev ((Test-Path "$prove\skjerm.txt") -and $ut -match "Ferdig. Du kan lukke vinduet") "hele linja til Tor virker, og koden vises"
Krev (-not $ut.Contains($n) -and -not $ut.Contains($vert)) "nøkkelen og adressen står ikke som tekst i vinduet"
# Teller treff: -Quiet gir ett svar per fil i PowerShell 5.1, og en liste med to «False» regnes som sann
$treff = @(Get-ChildItem "$rot\logg", "$rot\oppsett.json" -Recurse -File | Select-String -SimpleMatch -Pattern $n | ForEach-Object { $_.Filename })
Krev ($n.Length -ge 32 -and $treff.Count -eq 0) "nøkkelen står ikke i loggen"
[IO.File]::WriteAllText("$prove\fasit.py", "import sys`nfrom epostkopi import tailnett as t`nsys.exit(open(sys.argv[1], encoding='utf-8').read() != '\n'.join(t.tegn(t.innhold('https://$vert', sys.argv[2]))))")
& $py "$prove\fasit.py" "$prove\skjerm.txt" $n
Krev ($LASTEXITCODE -eq 0) "koden inneholder adressen og nøkkelen"
$s = Invoke-RestMethod "https://$vert/sok?q=vinn" -Headers @{ Authorization = "Bearer $n" }
Krev ($s.treff.Count -eq 1) "søket svarer gjennom https-adressen"
Krev (-not (Select-String "$prove\ts-logg.txt" -Pattern "funnel" -Quiet)) "aldri Funnel"
Remove-Item "$prove\skjerm.txt"; $env:EPOSTKOPI_PROVE_SKJERM = ""
$p = Start-Process $py -ArgumentList "`"$her\tester\konsoll.py`" $prove\konsoll.json" -PassThru     # samme Python som hos Tor
if (-not $p.WaitForExit(60000)) { $p.Kill(); throw "FEILET: QR-koden i et ekte vindu ble hengende" }
$k = Get-Content -Raw "$prove\konsoll.json" | ConvertFrom-Json
if ($k.feil) { Write-Host $k.feil }
if (-not $k.vist) { $k.sett | ForEach-Object { Write-Host $_ } }
Krev ($k.vist -and $k.borte) "koden vises i et ekte konsollvindu, og er borte etter Enter"
Installer "1"
Start-Sleep 5
Krev ([bool](Get-NetTCPConnection -LocalPort 8765 -State Listen -ErrorAction SilentlyContinue)) "søket går igjen etter en vanlig oppdatering"
Stop-Process $front -Force

New-Item -ItemType Directory flytt | Out-Null
Get-Process python, pythonw | Where-Object { $_.Path -like "$rot*" } | Stop-Process -Force; Start-Sleep 1
Copy-Item -Recurse "$rot\data" flytt\data; Copy-Item "$prove\oppsett.json", "$prove\logg-inn.py" flytt\

Write-Host "== Oppgradering der en konto er ny i malen (som kasserer i 1.3.0)"
@"
import json, sys, zipfile
prove, rot = sys.argv[1:]
fra, til = zipfile.ZipFile(prove + '/epostkopi.zip'), prove + '/ny.zip'
with zipfile.ZipFile(til, 'w') as z:
    for n in fra.namelist():
        b = fra.read(n)
        if n == 'epostkopi/mal.json':
            m = json.loads(b)
            m['kontoer'] = m['kontoer'][:2] + [{'navn': 'forening', 'type': 'gmail', 'bruker': 'styret@example.com', 'proveserver': 10144}]
            b = json.dumps(m).encode()
        z.writestr(n, b)
fra.close()
fil = rot + '/oppsett.json'
d = json.load(open(fil, encoding='utf-8-sig'))
del d['nyeKontoer']
d['maksMbit'] = 77
json.dump(d, open(fil, 'w', encoding='utf-8'))
"@ | Set-Content -Encoding ASCII "$prove\ny.py"
& $py "$prove\ny.py" $prove $rot
Krev ($LASTEXITCODE -eq 0) "pakke med en konto til er laget"
Copy-Item "$prove\epostkopi.zip" "$prove\gammel.zip"; Copy-Item -Force "$prove\ny.zip" "$prove\epostkopi.zip"
$for = "gmail", "sparhell" | ForEach-Object { (Get-Item "$rot\nokler\$_.dpapi").LastWriteTimeUtc.Ticks }
Installer "1"
$etter = "gmail", "sparhell" | ForEach-Object { (Get-Item "$rot\nokler\$_.dpapi").LastWriteTimeUtc.Ticks }
Krev ((Test-Path "$rot\nokler\forening.dpapi") -and "$for" -eq "$etter") "bare den nye kontoen ble logget inn"
$d = Get-Content -Raw -Encoding UTF8 "$rot\oppsett.json" | ConvertFrom-Json
Krev (($d.kontoer.navn -join " ") -eq "sparhell gmail forening" -and $d.maksMbit -eq 77) "kontoen er lagt til, og resten av oppsettet står"
foreach ($i in 1..60) { if (Select-String -Path "$rot\logg\logg.txt" -Pattern "forening: ok" -Quiet) { break }; Start-Sleep 1 }
if (-not (Select-String -Path "$rot\logg\logg.txt" -Pattern "forening: ok" -Quiet)) {
  Write-Host "::warning::Jobben startet ikke av seg selv etter oppgraderingen. Kjører samme kommando direkte."
  & $py -m epostkopi --oppsett "$rot\oppsett.json" hent
}
Krev (@(Get-ChildItem "$rot\data" -Recurse -Filter *.eml).Count -eq 49 -and @(Get-ChildItem "$rot\data\forening" -Recurse -Filter *.eml).Count -eq 22) "bare den nye kontoen er hentet, resten er ikke doblet"
foreach ($i in 1..30) { $s = Invoke-RestMethod "http://127.0.0.1:8765/sok?q=vinn" -Headers @{ Authorization = "Bearer $n" }; if (@($s.treff[0].steder).Count -eq 2) { break }; Start-Sleep 1 }
Krev (@($s.treff).Count -eq 1 -and (($s.treff[0].steder.konto | Sort-Object) -join " ") -eq "forening gmail") "søket går igjen og finner e-posten i begge kontoene, som ett treff"
$s = Invoke-RestMethod "http://127.0.0.1:8765/sok" -Method Post -Body '{"q":"vinn","kontoer":"styret@example.com"}' -Headers @{ Authorization = "Bearer $n" }
Krev (@($s.treff).Count -eq 1 -and $s.treff[0].konto -eq "forening") "søket kan holdes til den nye kontoen"
Copy-Item -Force "$prove\gammel.zip" "$prove\epostkopi.zip"

Write-Host "== Meldingene fra Beeper, med nøkkelen lytteren har"
$env:PYTHONPATH = $her
$falsk = Start-Process python -ArgumentList "-m tester.falskbeeper 23373" -WorkingDirectory $her -PassThru -WindowStyle Hidden
$env:PYTHONPATH = ""; Start-Sleep 3
$bl = "$env:USERPROFILE\beeper-lytter"; New-Item -ItemType Directory -Force $bl | Out-Null
Set-Content -Encoding ASCII "$bl\token.txt" "lesenokkel"      # som på Visning: lytteren er fra før 21.12.2026, og installasjonen lager token.dpapi selv
$d = Get-Content -Raw -Encoding UTF8 "$rot\oppsett.json" | ConvertFrom-Json
Krev ($d.meldinger.kilder[0].adresse -eq "http://localhost:23373" -and $d.meldinger.kilder[0].nokkel -eq "lytter") "oppsettet fra før har fått med Beeper"
$d.meldinger.forsiktigPauseSek = 0; $d.meldinger.pauseSek = 0; $d.PSObject.Properties.Remove("vakt")
[IO.File]::WriteAllText("$rot\oppsett.json", ($d | ConvertTo-Json -Depth 6))
$ut = Installer "1" 6>&1 | Out-String
Krev ($ut -match "Meldingene i Beeper hentes" -and -not $ut.Contains("lesenokkel")) "samme installasjonslinje tar med meldingene"
Krev ((Test-Path "$bl\token.dpapi") -and (Get-Content "$bl\token.txt") -eq "lesenokkel" -and -not (Get-Content -Raw "$bl\token.dpapi").Contains("lesenokkel")) "nøkkelen fra den gamle lytteren er brukt, og lytteren har fortsatt sin"
$t = Get-ScheduledTask "E-postkopi (meldinger)"
Krev ($t.Triggers[0].Repetition.Interval -eq "PT15M" -and -not $t.Triggers[0].Repetition.Duration -and $t.Principal.RunLevel -eq "Limited" -and $t.Actions[0].Execute -like "*pythonw.exe" -and "$($t.Settings.MultipleInstances)" -eq "IgnoreNew") "hvert kvarter, som brukeren, uten vindu, én om gangen"
foreach ($i in 1..120) { if (Select-String -Path "$rot\logg\logg.txt" -Pattern "Meldinger: ok" -Quiet) { break }; Start-Sleep 1 }
if (-not (Select-String -Path "$rot\logg\logg.txt" -Pattern "Meldinger: ok" -Quiet)) {
  Write-Host "::warning::Meldingsjobben startet ikke av seg selv her. Kjører samme kommando direkte."
  Start-Process $t.Actions[0].Execute -ArgumentList $t.Actions[0].Arguments -WorkingDirectory $rot -Wait
}
Select-String -Path "$rot\logg\logg.txt" -Pattern "Meldinger" | ForEach-Object { Write-Host $_.Line }
$h = Invoke-RestMethod "http://127.0.0.1:8765/meldinger/helse" -Headers @{ Authorization = "Bearer $n" }
Krev ($h.meldinger -eq 49 -and $h.stoppet -eq 1 -and $h.forsvinner -eq 1) "alt Beeper har, er med, og søketjenesten sier hvor langt det går"
$s = Invoke-RestMethod "http://127.0.0.1:8765/meldinger/sok" -Method Post -Body '{"q":"middag"}' -Headers @{ Authorization = "Bearer $n" }
Krev (@($s.treff).Count -eq 1 -and $s.treff[0].samtale.nettverk -eq "Signal") "søket finner meldingen ($($s.ms) ms)"
$s = Invoke-RestMethod "http://127.0.0.1:8765/sok?q=middag" -Headers @{ Authorization = "Bearer $n" }
Krev (@($s.treff).Count -eq 0) "e-postsøket gir ingen meldinger"
Krev (@(Get-ChildItem "$rot\data\meldinger" -Recurse -File | Select-String -SimpleMatch -Pattern "forsvinnende" | ForEach-Object { $_.Filename }).Count -eq 0) "meldinger som skal forsvinne, ligger ikke på disken"
$jsonl = (Get-ChildItem "$rot\data\meldinger" -Recurse -Filter *.jsonl | Select-Object -First 1).FullName
Krev (@((Get-Acl $jsonl).Access | Where-Object { $_.IdentityReference -match "Everyone|Users|hakopi|Administrators" }).Count -eq 0) "meldingsfilene har samme tilgang som resten"
Remove-Item -Recurse -Force $bl

Write-Host "== Avinstallering"
Installer "3"
Krev (@(Get-ChildItem "$rot\data\meldinger" -Recurse -Filter *.jsonl).Count -gt 0) "meldingene ligger igjen"
Krev (-not (Get-ScheduledTask "E-postkopi*" -ErrorAction SilentlyContinue)) "jobbene er borte"
Krev (-not (Test-Path "$prove\serve.json")) "delingen i Tailscale er tatt bort"
Krev (-not (Test-Path "$rot\nokler") -and -not (Test-Path "$rot\program")) "programmet og innloggingene er borte"
Krev (@(Get-ChildItem "$rot\data" -Recurse -Filter *.eml).Count -eq 49) "kopien ligger igjen"
Installer ""
Krev (Test-Path "$rot\nokler\gmail.dpapi") "kan installeres på nytt over den gamle kopien"
Stop-Process $server, $falsk -Force
exit 0
