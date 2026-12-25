# Prøver windows/installer.ps1 og hele programmet på en ekte Windows (GitHub), med en egen disk N: og oppdiktede bilder.
$ErrorActionPreference = "Stop"
function Krev($sant, $hva) { if (-not $sant) { throw "FEILET: $hva" }; Write-Host "  bestått: $hva" -ForegroundColor Green }
$her = "$PWD\bildekopi"; $rot = "N:\Bildekopi"; $kilde = "$env:USERPROFILE\Pictures\iCloud Photos\Photos"

"create vdisk file=C:\prove.vhdx maximum=1500 type=expandable`nselect vdisk file=C:\prove.vhdx`nattach vdisk`ncreate partition primary`nformat fs=ntfs quick`nassign letter=N" | diskpart | Out-Null
Krev (Test-Path N:\) "egen disk N:"
icacls N:\ /grant "*S-1-1-0:(OI)(CI)F" | Out-Null
New-Item -ItemType Directory "N:\Noen andres" | Out-Null
$rotAcl = (Get-Acl N:\).Sddl; $andreAcl = (Get-Acl "N:\Noen andres").Sddl
$pw = "Prove-" + [guid]::NewGuid()
New-LocalUser hakopi -Password (ConvertTo-SecureString $pw -AsPlainText -Force) | Out-Null
New-SmbShare -Name Envemme -Path N:\ -FullAccess Everyone | Out-Null

$prove = "C:\prove"; New-Item -ItemType Directory $prove | Out-Null
$env:PYTHONUTF8 = "1"
python "$her\bygg_pakke.py" "$prove\bildekopi.zip"
'{ "minsteLedigKildeGB": 1, "minsteLedigKopiGB": 0, "ventPaaPlassMin": 1 }' | Set-Content -Encoding ASCII "$prove\oppsett.json"

function Installer($valg) {
  $env:BILDEKOPI_PROVE = $prove; $env:BILDEKOPI_VALG = $valg
  Get-Content -Raw -Encoding UTF8 "$her\windows\installer.ps1" | Invoke-Expression
}
$py = "$rot\program\python\python.exe"
function Vent-Ferdig { foreach ($i in 1..120) { Start-Sleep 1; if (-not (Get-Process pythonw -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$rot*" })) { return } }; throw "FEILET: ble ikke ferdig" }
function Kopier { $ErrorActionPreference = "Continue"; & $py -m bildekopi --oppsett "$rot\oppsett.json" kopier 2>&1 | ForEach-Object { "$_" } | Write-Host; $global:kode = $LASTEXITCODE }
function Ny-Kontroll { "import sqlite3`nk=sqlite3.connect(r'$rot\liste\bildekopi.sqlite'); k.execute('delete from info'); k.commit()" | Set-Content -Encoding ASCII "$prove\k.py"; & $py "$prove\k.py" }
function Antall($m) { @(Get-ChildItem -LiteralPath $m -Recurse -File -ErrorAction SilentlyContinue).Count }
function Avtrykk($m) { (Get-ChildItem -LiteralPath $m -Recurse -File | Sort-Object FullName | ForEach-Object { $_.FullName + (Get-FileHash -LiteralPath $_.FullName).Hash + $_.LastWriteTimeUtc.Ticks }) -join "`n" }
function Status { Get-Content -Raw -Encoding UTF8 "$rot\STATUS.txt" }

Write-Host "== Uten iCloud"
$ut = Installer "" 6>&1 | Out-String -Width 900; Write-Host $ut
Krev ($ut -match "slå på iCloud Photos" -and $ut -match "venter på iCloud") "sier hva Tor må slå på i iCloud for Windows"
Vent-Ferdig

Write-Host "== Første kopi"
Push-Location $her; python -m tester.lag_bilder $kilde 60; Pop-Location
[IO.File]::WriteAllBytes("$kilde\blåbær æøå.JPG", [IO.File]::ReadAllBytes("$kilde\IMG_0000.JPG") + [byte]1)
$for = Avtrykk $kilde
$ut = Installer "1" 6>&1 | Out-String -Width 900; Write-Host $ut
Krev ($ut -match "61 filer" -and $ut -match "Ferdig") "fant iCloud-mappa selv"
Start-Sleep 5; Vent-Ferdig
if ((Status) -notmatch "Alt iCloud viser") { Write-Host "::warning::Den planlagte jobben startet ikke av seg selv her (ingen er logget på skjermen). Kjører samme kommando."; Kopier }
Write-Host (Status)
Krev ((Antall "$rot\bilder") -eq 61 -and (Status) -match "Alt iCloud viser") "alle bildene er kopiert"
Krev ((Avtrykk $kilde) -eq $for) "kilden er helt urørt"
$f = Get-ChildItem "$rot\bilder" -Recurse -Filter IMG_0003.JPG
Krev ($f.IsReadOnly -and $f.LastWriteTimeUtc -eq (Get-Item "$kilde\IMG_0003.JPG").LastWriteTimeUtc -and $f.CreationTimeUtc -eq (Get-Item "$kilde\IMG_0003.JPG").CreationTimeUtc) "skrivebeskyttet, med de samme tidsstemplene"
$t = Get-ScheduledTask "Bildekopi"
Krev ($t.Principal.LogonType -eq "Interactive" -and $t.Principal.RunLevel -eq "Limited" -and $t.Settings.StartWhenAvailable -and $t.Actions[0].Execute -like "*pythonw.exe" -and $t.Triggers.Count -eq 2 -and @($t.Triggers.Repetition.Interval) -contains "PT4H") "fast jobb uten vindu, som brukeren"

Write-Host "== Tilganger"
$navn = @((Get-Acl $rot).Access | ForEach-Object { $_.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value } | Sort-Object -Unique)
Krev ($navn.Count -eq 2 -and $navn -contains "S-1-5-18") "bare brukeren og systemet står på mappa"
Krev ((Get-Acl N:\).Sddl -eq $rotAcl -and (Get-Acl "N:\Noen andres").Sddl -eq $andreAcl) "roten av N: og andres mapper er urørt"
Krev (@((Get-Acl $f.FullName).Access | Where-Object { $_.IdentityReference -match "Everyone|Users|hakopi" }).Count -eq 0) "bildene har arvet det samme"
net use \\localhost\Envemme /user:hakopi $pw | Out-Null
$inne = $true; try { Get-ChildItem \\localhost\Envemme\Bildekopi -ErrorAction Stop | Out-Null } catch [UnauthorizedAccessException] { $inne = $false }
Krev (-not $inne) "en annen bruker kommer ikke inn gjennom delingen"
net use \\localhost\Envemme /delete | Out-Null

Write-Host "== Slettet, endret og skadet"
Remove-Item "$kilde\IMG_0001.HEIC"
[IO.File]::WriteAllBytes("$kilde\IMG_0003.JPG", [IO.File]::ReadAllBytes("$kilde\IMG_0003.JPG") + [byte]2)
Copy-Item "$kilde\IMG_0006.JPG" "$prove\fasit.JPG"
$s = Get-ChildItem "$rot\bilder" -Recurse -Filter IMG_0006.JPG; $s.IsReadOnly = $false
$b = [IO.File]::ReadAllBytes($s.FullName); $b[-20] = $b[-20] -bxor 1; $tid = $s.LastWriteTimeUtc; [IO.File]::WriteAllBytes($s.FullName, $b); $s.LastWriteTimeUtc = $tid
Ny-Kontroll; Kopier
Krev ($kode -eq 0 -and (Status) -match "beholdt:\s+1") "slettet i iCloud: kopien beholdes og telles"
Krev ((Antall "$rot\bilder") -eq 62 -and (Get-ChildItem "$rot\bilder" -Recurse -Filter "IMG_0003 (2).JPG")) "endret i iCloud: begge utgavene ligger der"
Krev ((Get-FileHash $s.FullName).Hash -eq (Get-FileHash "$prove\fasit.JPG").Hash -and (Antall "$rot\skadet") -eq 1) "skadet kopi er hentet på nytt, og den skadde lagt til side"

Write-Host "== Lange stier og samme navn"
$dyp = "\\?\$kilde\" + (("m" * 60 + "\") * 5); [IO.Directory]::CreateDirectory($dyp) | Out-Null
[IO.File]::WriteAllBytes("$($dyp)IMG_0000.JPG", [IO.File]::ReadAllBytes("$kilde\IMG_0000.JPG") + [byte]3)
Kopier
Krev ($kode -eq 0 -and (Antall "$rot\bilder") -eq 63 -and (Get-ChildItem "$rot\bilder" -Recurse -Filter "IMG_0000 (2).JPG")) "sti over 260 tegn, og samme navn får eget navn"

Write-Host "== Drept midt i"
$stor = New-Object byte[] 60MB; (New-Object Random 1).NextBytes($stor)
foreach ($i in 1..6) { $stor[0] = $i; [IO.File]::WriteAllBytes("$kilde\film$i.mpg", $stor) }
$p = Start-Process $py -ArgumentList "-m bildekopi --oppsett $rot\oppsett.json kopier" -PassThru -WindowStyle Hidden
foreach ($i in 1..3000) { if (@(Get-ChildItem "$rot\arbeid" -Filter *.ny | Where-Object Length -gt 1MB).Count) { break }; Start-Sleep -Milliseconds 5 }
Stop-Process $p -Force; $p.WaitForExit()
$halve = @(Get-ChildItem "$rot\arbeid" -Filter *.ny).Count; Write-Host "  halve filer etter avbruddet: $halve"
Krev ($halve -ge 1) "ble drept midt i en fil"
Krev (@(Get-ChildItem "$rot\bilder" -Recurse -Filter "film*.mpg" | Where-Object Length -ne 60MB).Count -eq 0) "ingen halv fil i kopien"
Kopier
Krev ($kode -eq 0 -and @(Get-ChildItem "$rot\bilder" -Recurse -Filter "film*.mpg").Count -eq 6 -and (Antall "$rot\arbeid") -eq 0) "fortsatte der den slapp"

Write-Host "== Full disk"
fsutil file createnew N:\fyll.bin ((Get-Volume N).SizeRemaining - 30MB) | Out-Null
$stor[0] = 99; [IO.File]::WriteAllBytes("$kilde\film9.mpg", $stor)
Kopier
Krev ($kode -eq 1 -and (Status) -match "nesten full" -and (Antall "$rot\bilder") -eq 69 -and (Antall "$rot\arbeid") -eq 0) "stopper rent når disken er full"
Remove-Item N:\fyll.bin; Kopier
Krev ($kode -eq 0 -and (Antall "$rot\bilder") -eq 70) "tar resten når det er plass"

Write-Host "== Skadevare i iCloud-mappa"
$o = Get-Content -Raw "$rot\oppsett.json" | ConvertFrom-Json
$o | Add-Member sperre @{ endret = 10; ukjentType = 10 }; $o | ConvertTo-Json | Set-Content -Encoding ASCII "$rot\oppsett.json"
$for = Avtrykk "$rot\bilder"
Get-ChildItem $kilde -Filter IMG_*.JPG | ForEach-Object { $b = New-Object byte[] 700; (New-Object Random).NextBytes($b); [IO.File]::WriteAllBytes($_.FullName, $b) }
Kopier
Krev ($kode -eq 1 -and (Status) -match "STOPPET" -and (Avtrykk "$rot\bilder") -eq $for) "massesperren: ingenting i kopien er rørt"
Installer "2"; Start-Sleep 3; Vent-Ferdig
if ((Status) -match "STOPPET") { Kopier }
Krev ((Status) -match "Alt iCloud viser" -and (Status) -match "Ser skadet ut" -and (Antall "$rot\bilder") -gt 70) "valg 2 går videre, og beholder de gamle"

Write-Host "== Ekte plassholdere (Cloud Files API)"
$sky = "$env:USERPROFILE\Skyprove"; $inn = "$prove\inn"; New-Item -ItemType Directory $sky | Out-Null
Push-Location $her; python -m tester.lag_bilder $inn 9; Pop-Location
$tj = Start-Process python -ArgumentList "`"$her\tester\skyprove.py`" `"$sky`" $inn" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$prove\sky.txt" -RedirectStandardError "$prove\skyfeil.txt"
foreach ($i in 1..30) { Start-Sleep 1; if ((Get-Content "$prove\sky.txt") -contains "klar" -or $tj.HasExited) { break } }
Get-Content "$prove\skyfeil.txt", "$prove\sky.txt" | Write-Host
if ($tj.HasExited) { throw "FEILET: den falske skytjenesten startet ikke" }
function Skyattr { Get-ChildItem $sky -Force | ForEach-Object { [int]$_.Attributes } }
Krev (@(Skyattr | Where-Object { $_ -band 0x400000 }).Count -eq 9) "ni ekte plassholdere, ingen på disken"
attrib +P "$sky\IMG_0000.JPG"; Get-Content "$sky\IMG_0000.JPG" | Out-Null; [IO.File]::ReadAllBytes("$sky\IMG_0001.HEIC") | Out-Null      # Tors egne: en festet og en åpnet
$rot2 = "$prove\kopi2"; New-Item -ItemType Directory $rot2 | Out-Null
@{ kilde = $sky; minsteLedigKildeGB = 1; minsteLedigKopiGB = 0 } | ConvertTo-Json | Set-Content -Encoding ASCII "$rot2\oppsett.json"
& $py -m bildekopi --oppsett "$rot2\oppsett.json" kopier; $k2 = $LASTEXITCODE
foreach ($i in 1..30) { Start-Sleep 1; if (@(Skyattr | Where-Object { $_ -band 0x400000 }).Count -ge 7) { break } }
Get-Content "$prove\sky.txt" | Write-Host
Get-ChildItem $sky -Force | ForEach-Object { Write-Host ("  {0} 0x{1:x}" -f $_.Name, [int]$_.Attributes) }
Krev ($k2 -eq 0 -and (Antall "$rot2\bilder") -eq 9) "alle ble lastet ned og kopiert"
$likt = @(Get-ChildItem "$rot2\bilder" -Recurse -File | Where-Object { (Get-FileHash $_.FullName).Hash -ne (Get-FileHash "$inn\$($_.Name)").Hash }).Count
Krev ($likt -eq 0) "innholdet er bit for bit det samme"
Krev ((Antall $sky) -eq 9 -and @(Skyattr | Where-Object { $_ -band 0x400000 }).Count -eq 7) "de sju vi lastet ned er frigjort, og ingen er slettet"
Krev (-not ([int](Get-Item "$sky\IMG_0000.JPG").Attributes -band 0x400000) -and -not ([int](Get-Item "$sky\IMG_0001.HEIC").Attributes -band 0x400000)) "de Tor hadde på PC-en fra før, er der fortsatt"
$for = @(Get-Content "$prove\sky.txt" | Where-Object { $_ -like "lastet ned*" }).Count
& $py -m bildekopi --oppsett "$rot2\oppsett.json" kopier
Krev ($LASTEXITCODE -eq 0 -and @(Get-Content "$prove\sky.txt" | Where-Object { $_ -like "lastet ned*" }).Count -eq $for) "neste kjøring laster ikke ned noe på nytt"
Stop-Process $tj -Force

Write-Host "== Avinstallering"
$for = Avtrykk "$rot\bilder"; $kf = Avtrykk $kilde
Installer "3"
Krev (-not (Get-ScheduledTask "Bildekopi" -ErrorAction SilentlyContinue) -and -not (Test-Path "$rot\program")) "jobben og programmet er borte"
Krev ((Avtrykk "$rot\bilder") -eq $for -and (Avtrykk $kilde) -eq $kf) "kopien og kilden er urørt"
Installer ""; Start-Sleep 3; Vent-Ferdig
Krev ((Avtrykk "$rot\bilder").Contains($for.Split("`n")[0])) "kan installeres på nytt over den gamle kopien"
exit 0
