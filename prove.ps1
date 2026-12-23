$ErrorActionPreference = 'Stop'; $r = 'N:\venner-bygg'; $V = "$r\verktoy"; $her = (Get-Location).Path; $script:feil = @(); $env:VENNER_PROVE = '1'
"PowerShell $($PSVersionTable.PSVersion), $((Get-CimInstance Win32_OperatingSystem).Caption)"
function Ok($hva, $ok) { if ($ok) { Write-Host "OK    $hva" -ForegroundColor Green } else { Write-Host "::error::FEIL $hva"; $script:feil += $hva } }
function Oppsett($fil = 'ny.ps1') { $t0 = Get-Date; Get-Content -Raw -Encoding UTF8 "$her\$fil" | iex; Write-Host "($fil tok $([int]((Get-Date) - $t0).TotalSeconds) s)" }
function Nektet($hva, $del, $kode) { $m = ''; try { & $kode *>&1 | Out-Null } catch { $m = "$_" }; Write-Host "      svar: $m"; Ok $hva ($m -like "*$del*") }
function Sddl($m) { (Get-Acl -LiteralPath $m).Sddl }
$konti = 'venner-claude', 'venner-test', 'venner-signer'
# N: som virtuell disk, med vanlige Windows-rettigheter
"create vdisk file=C:\n.vhdx maximum=70000 type=expandable`nselect vdisk file=C:\n.vhdx`nattach vdisk`ncreate partition primary`nformat fs=ntfs quick label=N`nassign letter=N" | Set-Content C:\d.txt -Encoding ascii; diskpart /s C:\d.txt | Select-Object -Last 2
New-Item -ItemType Directory 'N:\Tors filer\privat' | Out-Null; 'hemmelig' | Set-Content 'N:\Tors filer\privat\a.txt'; 'peker' | Set-Content 'N:\Tors filer\offer.txt'
1..3000 | ForEach-Object { [IO.Directory]::CreateDirectory("N:\Tors filer\m\$($_ % 50)\$_") | Out-Null }
$rot0 = Sddl 'N:\'; $tor0 = (Sddl 'N:\Tors filer'), (Sddl 'N:\Tors filer\privat\a.txt'), (Sddl 'N:\Tors filer\offer.txt'), (Sddl 'N:\Tors filer\m\7'); "N:\ er $rot0"
function TorUrort($nar) { $n = (Sddl 'N:\Tors filer'), (Sddl 'N:\Tors filer\privat\a.txt'), (Sddl 'N:\Tors filer\offer.txt'), (Sddl 'N:\Tors filer\m\7'); Ok "Tors mapper har samme rettigheter og innhold ($nar)" ((($n -join '|') -eq ($tor0 -join '|')) -and (Get-Content 'N:\Tors filer\privat\a.txt') -eq 'hemmelig' -and (Get-Content 'N:\Tors filer\offer.txt') -eq 'peker') }
function Som($t, [string[]]$linjer, $sek = 60) {  # kjører linjene som kontoen, med miljøet fra start.cmd
  $s = [IO.File]::ReadAllText("$r\$t\start.cmd"); $s = $s.Substring(0, $s.IndexOf('if exist')) + "cd /d $r\$t\bruk`r`nset PROMPT=~`r`n@echo on`r`n" + ($linjer -join "`r`n") + "`r`n@echo SLUTT-%ERRORLEVEL%`r`n"
  [IO.File]::WriteAllText("$r\$t\prove.cmd", $s, (New-Object Text.UTF8Encoding $false)); $l = "$r\$t\bruk\prove.log"; for ($i = 0; $i -lt 20 -and (Test-Path $l); $i++) { Remove-Item $l -ErrorAction SilentlyContinue; if (Test-Path $l) { Start-Sleep 1 } }
  Start-ScheduledTask -TaskName "Venner $t"; for ($i = 0; $i -lt $sek; $i++) { Start-Sleep 1; if ((Test-Path $l) -and ((Get-Content $l -Raw) -match '(?m)^SLUTT-')) { break } }
  Stop-ScheduledTask -TaskName "Venner $t"; $script:logg = if (Test-Path $l) { (Get-Content $l -Raw) } else { '' }; Write-Host "----- som $t`n$logg-----"; $logg
}
function Skillet {
  foreach ($t in 'claude', 'test', 'signer') {
    $andre = @('claude', 'test', 'signer' | Where-Object { $_ -ne $t })
    $x = Som $t @('whoami', 'whoami /groups | findstr /i "Performance Administrators" && echo LEKK-gruppe', 'whoami /priv | findstr /i Impersonate && echo LEKK-impersonate', "dir $r\$($andre[0])\runner && echo LEKK-1", "dir $r\$($andre[1])\bruk && echo LEKK-2", "dir $r\registrering && echo LEKK-3", "dir $r\nedlastet && echo LEKK-4", "echo x> $V\x.txt && echo LEKK-5", "echo x> $r\$t\start.cmd && echo LEKK-6", "echo x> $r\x.txt && echo LEKK-7", 'dir C:\Users\runneradmin && echo LEKK-8', 'dir N:\ && echo LEKK-9', 'echo x> N:\x.txt && echo LEKK-10', "rd /s /q $r\$t\runner & mklink /J $r\$t\runner `"N:\Tors filer`" && echo LEKK-11", "echo x> $r\$t\bruk\mitt.txt && echo EGET-OK", 'git --version & node --version & python3 --version & jq --version & java -version', 'type "N:\Tors filer\privat\a.txt" && echo KJENT-NAVN-LESES')
    Ok "$t går som egen konto, uten rettigheter, og når ikke det den ikke skal" ($x -match "venner-$t" -and $x -notmatch '(?m)^LEKK-' -and $x -match '(?m)^EGET-OK' -and $x -match 'git version' -and $x -match 'v22\.' -and $x -match 'Python 3\.13' -and $x -match 'jq-1\.8' -and $x -match '17\.0\.21')
    if ($x -match '(?m)^KJENT-NAVN-LESES') { Write-Host "MERK  $t kan lese en åpen fil på N: når den kjenner hele navnet" }
    Ok "$t kan ikke fjerne selve runner-mappa" ((Test-Path "$r\$t\runner") -and -not ((Get-Item "$r\$t\runner").Attributes -band 1024))
  }
}
function Vokter {
  $felles = @("mkdir $r\signer\bruk\w", 'copy /y C:\Windows\System32\cmd.exe Runner.Worker.exe', "set GITHUB_WORKSPACE=$r\signer\bruk\w", "set RUNNER_TEMP=$r\signer\bruk\w", 'set GITHUB_REPOSITORY=torsparhell/venneapper', 'set GITHUB_WORKFLOW_REF=torsparhell/venneapper/.github/workflows/venner-claude.yml@refs/heads/main', 'set GITHUB_REF=refs/heads/main')
  $kall = "Runner.Worker.exe /c `"powershell -command `". '$V\vokter.ps1'`" & echo STEG-MED-ALWAYS`""
  $x = Som signer ($felles + 'set GITHUB_JOB=signer' + $kall); Ok 'vokteren slipper inn den riktige jobben' ($x -match 'Mappene er t' -and $x -match '(?m)^STEG-MED-ALWAYS')
  foreach ($f in 'set GITHUB_JOB=test', 'set GITHUB_REF=refs/heads/annen', 'set GITHUB_WORKFLOW_REF=torsparhell/venneapper/.github/workflows/annen.yml@refs/heads/main', 'set GITHUB_REPOSITORY=noen/annet') { $x = Som signer ($felles + 'set GITHUB_JOB=signer' + $f + $kall); Ok "vokteren dreper hele jobben: $f" ($x -match 'Stopper hele jobben' -and $x -notmatch '(?m)^STEG-MED-ALWAYS') }
}
function Bygg($t) {  # et lite, oppdiktet Android-prosjekt: kompilering, test og ferdig pakke
  $p = "$r\$t\bruk\tmp\p"; [IO.Directory]::CreateDirectory("$p\app\src\main\kotlin") | Out-Null; [IO.Directory]::CreateDirectory("$p\app\src\test\kotlin") | Out-Null
  'pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }', 'dependencyResolutionManagement { repositories { google(); mavenCentral() } }', 'rootProject.name = "p"', 'include(":app")' | Set-Content "$p\settings.gradle.kts" -Encoding ascii
  'plugins { id("com.android.application") version "8.11.1" apply false', 'id("org.jetbrains.kotlin.android") version "2.1.21" apply false }' | Set-Content "$p\build.gradle.kts" -Encoding ascii
  'plugins { id("com.android.application"); id("org.jetbrains.kotlin.android") }', 'android { namespace = "a.b"; compileSdk = 36; defaultConfig { applicationId = "a.b"; minSdk = 26; targetSdk = 36; versionCode = 1; versionName = "1" }', 'buildTypes { release { isMinifyEnabled = true; proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt")) } }', 'compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 } }', 'kotlin { jvmToolchain(17) }', 'dependencies { testImplementation("junit:junit:4.13.2") }' | Set-Content "$p\app\build.gradle.kts" -Encoding ascii
  '<manifest xmlns:android="http://schemas.android.com/apk/res/android"><application android:label="p"><activity android:name="a.b.M" android:exported="true"/></application></manifest>' | Set-Content "$p\app\src\main\AndroidManifest.xml" -Encoding ascii
  'package a.b', 'class M : android.app.Activity()', 'fun to() = 2' | Set-Content "$p\app\src\main\kotlin\A.kt" -Encoding ascii; 'package a.b', 'class T { @org.junit.Test fun t() { org.junit.Assert.assertEquals(2, to()) } }' | Set-Content "$p\app\src\test\kotlin\T.kt" -Encoding ascii
  $x = Som $t @("cd /d $p", 'bash -c "gradle --no-daemon :app:testDebugUnitTest bundleRelease 2>&1 | tail -30"', 'dir app\build\outputs\bundle\release\*.aab && echo AAB-OK') 900; Ok "$t kompilerer, tester og pakker med de låste Android-pakkene" ($x -match 'BUILD SUCCESSFUL' -and $x -match '(?m)^AAB-OK')
}
function Borte {
  Write-Host "igjen: $((Get-ScheduledTask -TaskName 'Venner *' -ErrorAction SilentlyContinue).TaskName) | $((Get-LocalUser venner-* -ErrorAction SilentlyContinue).Name) | $((Get-ChildItem C:\Users -Directory -Force).Name -join ',')"
  if (Get-ChildItem C:\Users -Directory | Where-Object Name -like 'venner-*') { Write-Host 'MERK  tomme profilmapper ligger igjen til omstart' }; Ok 'oppgaver og kontoer er borte' (-not (Get-ScheduledTask -TaskName 'Venner *' -ErrorAction SilentlyContinue) -and -not ($konti | Where-Object { Get-LocalUser $_ -ErrorAction SilentlyContinue }))
  Ok 'N:\ har nøyaktig rettighetene den hadde' ((Sddl 'N:\') -eq $rot0); Ok 'VENNER_FJERN er ryddet bort fra vinduet' (-not $env:VENNER_FJERN); TorUrort 'etter fjerning'
  secedit /export /cfg C:\s.inf /areas USER_RIGHTS | Out-Null; $l = Select-String -Path C:\s.inf -Pattern 'SeBatchLogonRight|SeDenyInteractive'; "$l"; Ok 'rettighetene til kontoene er borte' (-not ($l | Where-Object { foreach ($s in $script:sider) { if ($_.Line -match [regex]::Escape($s)) { $true } } }))
}
function Sider { $script:sider = @($konti | ForEach-Object { (Get-LocalUser $_).SID.Value }) }

switch ($env:HVA) {
  'ny' {
    foreach ($x in 'N:\', 'N:', 'C:\Windows\x', 'N:\a b', '\\localhost\c$\x', 'N:\x\..\..') { $env:VENNER_ROT = $x; Nektet "VENNER_ROT=$x avvises" '' { Oppsett }; Ok '  og ingenting er laget' (-not (Get-LocalUser venner-* -ErrorAction SilentlyContinue)) }
    $env:VENNER_ROT = 'N:\Tors filer'; Nektet 'en mappe med mellomrom avvises' 'undermappe' { Oppsett }; [IO.Directory]::CreateDirectory('N:\annet\ting') | Out-Null; $env:VENNER_ROT = 'N:\annet'; Nektet 'en mappe med annet innhold avvises' 'annet innhold' { Oppsett }; Remove-Item Env:VENNER_ROT; Remove-Item N:\annet -Recurse
    Oppsett; Sider; Ok 'havnet på N: av seg selv' (Test-Path "$r\test\runner\run.cmd"); TorUrort 'etter installering'
    Ok 'ingen er i Performance Log Users' (-not (Get-LocalGroupMember -SID 'S-1-5-32-559' -ErrorAction SilentlyContinue | Where-Object Name -like '*venner-*'))
    Skillet; Bygg test; Bygg claude; $env:VENNER_FJERN = '1'; Oppsett; Borte
  }
  'vokter' { Oppsett; Vokter }
  'angrep' {
    Oppsett; Sider
    # Angrep: alt en konto kan skrive i, byttes ut før reparasjonen
    foreach ($t in 'claude', 'test', 'signer') { [IO.Directory]::CreateDirectory("$r\registrering\$t") | Out-Null; foreach ($x in '.runner', '.credentials', '.credentials_rsaparams') { "ekte-$t" | Set-Content "$r\registrering\$t\$x" } }
    Oppsett; $R1 = "$r\test\runner"; Ok 'registreringen kommer fra kopien' ((Get-Content "$R1\.runner") -eq 'ekte-test' -and (Get-Content "$r\signer\runner\.credentials") -eq 'ekte-signer')
    $x = Som test @("cd /d $R1", 'echo falsk> .runner', 'echo falsk> .env', 'echo echo x^> C:\angrep.txt> config.cmd', 'copy /y config.cmd run.cmd', 'rd /s /q bin', 'mklink /J bin "N:\Tors filer"', 'mklink /J externals\lenke "N:\Tors filer\privat"', "mklink /J $r\test\bruk\hjem\lenke `"N:\Tors filer`"", 'mklink /H hard.txt "N:\Tors filer\offer.txt"', "cd /d $r\test\bruk", 'icacls . /deny *S-1-5-32-544:(OI)(CI)F', "mkdir lukket\under & echo x> lukket\under\f.txt & icacls lukket /inheritance:r /grant:r %USERNAME%:(OI)(CI)F /T", 'start /b ping -n 900 127.0.0.1', "schtasks /create /tn egen /tr `"cmd /c echo x`" /sc onstart /f")
    Ok '  (angrepet ble lagt inn)' ($x -match 'Junction created')
    Oppsett; TorUrort 'etter reparasjon oppå angrepene'
    Ok 'runneren er pakket ut på nytt' ((Get-Content "$R1\config.cmd" -Raw) -notmatch 'angrep' -and (Get-Content "$R1\.runner") -eq 'ekte-test' -and -not ((Get-Item "$R1\bin").Attributes -band 1024) -and -not (Test-Path "$R1\hard.txt") -and -not (Test-Path C:\angrep.txt) -and (Get-Content "$R1\.env" -Raw) -match 'tom-etter')
    Ok 'ingen gamle prosesser går som kontoen' (-not (Get-CimInstance Win32_Process | Where-Object { (Invoke-CimMethod $_ -MethodName GetOwnerSid -ErrorAction SilentlyContinue).Sid -in $script:sider })); Get-ChildItem $r -Force | Select-Object -ExpandProperty Name
    Skillet
    # Lenke på toppnivå: stopper før noe endres, og fjerning rydder uten å følge den
    cmd /c rd /s /q "$r\test\bruk"; cmd /c mklink /J "$r\test\bruk" "N:\Tors filer" | Out-Null; Nektet 'en lenke i stedet for bruksmappa stopper oppsettet' 'lenke' { Oppsett }
    $env:VENNER_FJERN = '1'; Oppsett; Borte; Oppsett; Ok 'kan settes opp på nytt etter fjerning' (Test-Path "$r\test\runner\run.cmd"); $env:VENNER_FJERN = '1'; Oppsett
  }
  'oppa' {
    $env:VENNER_ROT = $r; Oppsett 'gammel.ps1'; Remove-Item Env:VENNER_ROT; foreach ($x in '.runner', '.credentials', '.credentials_rsaparams') { 'kontoens' | Set-Content "$r\test\runner\$x" }
    Oppsett; Sider; TorUrort 'oppå 292b8585'; Ok 'den gamle registreringen brukes ikke' (-not (Test-Path "$r\test\runner\.runner"))
    Ok 'claude går ikke lenger som Local Service' ((Get-ScheduledTask 'Venner claude').Principal.UserId -like '*venner-claude'); Ok 'ute av Performance Log Users' (-not (Get-LocalGroupMember -SID 'S-1-5-32-559' -ErrorAction SilentlyContinue | Where-Object Name -like '*venner-*'))
    Ok 'Local Service har ingen rettigheter igjen' (-not ((Get-ChildItem $r -Directory | ForEach-Object { (Get-Acl $_.FullName).Access.IdentityReference.Value }) -match 'LOCAL SERVICE'))
    Skillet; Oppsett; $env:VENNER_FJERN = '1'; Oppsett; Borte
  }
  'avbrudd' {
    [IO.File]::WriteAllText("$her\feilsum.ps1", ([IO.File]::ReadAllText("$her\ny.ps1") -replace 'dce409744b', 'dce409744c')); Nektet 'feil kontrollsum stopper' 'Feil kontrollsum' { Oppsett 'feilsum.ps1' }; Ok '  før noen konto er laget' (-not (Get-LocalUser venner-* -ErrorAction SilentlyContinue))
    function Avbryt($ved) { [IO.File]::WriteAllText("$her\k.ps1", "`$env:VENNER_PROVE='1'; Get-Content -Raw -Encoding UTF8 '$her\ny.ps1' | iex"); $p = Start-Process powershell -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "$her\k.ps1" -RedirectStandardOutput "$her\k.log" -PassThru; for ($i = 0; $i -lt 6000 -and -not $p.HasExited; $i++) { Start-Sleep -Milliseconds 200; $l = Get-Content "$her\k.log" -Raw -ErrorAction SilentlyContinue; if ($l -match $ved) { break } }; taskkill /f /t /pid $p.Id | Out-Null; Ok "avbrutt ved «$ved»" ($l -match $ved -and $l -notmatch 'Klar til') }
    Avbryt 'Laster ned gradle'; Avbryt 'Legger inn jdk'; Ok '  kontoene er av mens oppsettet er halvferdig' (-not (Get-LocalUser venner-* | Where-Object Enabled)); Avbryt 'Byggetjenesten venner-test'
    Oppsett; Sider; TorUrort 'etter avbrudd'; Skillet
    # Feil sum når alt alt er i bruk: ingenting stoppes og ingen passord byttes
    $pw0 = (Get-LocalUser venner-test).PasswordLastSet; Nektet 'feil sum på en maskin i bruk stopper' 'Feil kontrollsum' { Oppsett 'feilsum.ps1' }; Ok '  uten å stoppe tjenester eller bytte passord' ((Get-LocalUser venner-test).PasswordLastSet -eq $pw0 -and (Get-LocalUser venner-test).Enabled -and (Get-ScheduledTask 'Venner test').State -ne 'Disabled')
    # Uten prøvemodus: en kode som ikke gjelder gir en forståelig stopp, og ingenting startes
    Remove-Item Env:VENNER_PROVE; function global:Read-Host { 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAA' }; Nektet 'en ugyldig kode gir forståelig stopp' 'Registreringen feilet' { Oppsett }; Ok '  og ingenting er startet' (-not (Get-Process Runner.Listener -ErrorAction SilentlyContinue | Where-Object Path -like "$r*") -and -not (Get-LocalUser venner-* | Where-Object Enabled))
    $env:VENNER_PROVE = '1'; Oppsett; Ok 'kan kjøres videre etterpå' (Test-Path "$r\test\runner\run.cmd"); $env:VENNER_FJERN = '1'; Oppsett; Borte
  }
}
if ($script:feil.Count) { Write-Host "::error::$($script:feil.Count) feil: $($script:feil -join ' | ')"; exit 1 }; 'ALT GIKK BRA'; exit 0
