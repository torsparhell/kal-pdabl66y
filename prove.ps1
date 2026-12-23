$ErrorActionPreference = 'Stop'; $r = 'N:\venner-bygg'; $V = "$r\verktoy"; $her = (Get-Location).Path; $script:feil = @(); $env:VENNER_PROVE = '1'
"PowerShell $($PSVersionTable.PSVersion), $((Get-CimInstance Win32_OperatingSystem).Caption)"
function Ok($hva, $ok) { if ($ok) { Write-Host "OK    $hva" -ForegroundColor Green } else { Write-Host "::error::FEIL $hva"; $script:feil += $hva } }
function Oppsett($fil = 'ny.ps1') { $t0 = Get-Date; Get-Content -Raw -Encoding UTF8 "$her\$fil" | iex; Write-Host "($fil tok $([int]((Get-Date) - $t0).TotalSeconds) s)" }
function Nektet($hva, $del, $kode) { $m = ''; try { & $kode *>&1 | Out-Null } catch { $m = "$_" }; Write-Host "      svar: $m"; Ok $hva ($m -like "*$del*") }
Add-Type -Namespace P -Name S -MemberDefinition '[DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] public static extern bool GetFileSecurityW(string f, int i, byte[] b, int n, out int m);'
function Sddl($m) {  # både det som ligger på disken, og slik Windows' egne verktøy leser det
  $n = 0; $x = if ($m -like '\\?\*') { $m } else { "\\?\$m" }; [void][P.S]::GetFileSecurityW($x, 5, $null, 0, [ref]$n); $b = New-Object byte[] $n; if (-not [P.S]::GetFileSecurityW($x, 5, $b, $n, [ref]$n)) { throw "Fikk ikke lest $m" }
  (New-Object Security.AccessControl.RawSecurityDescriptor $b, 0).GetSddlForm('Owner,Access') + '#' + $(try { (Get-Acl -LiteralPath $m).Sddl } catch { '-' })
}
function Uten($s) { $s -replace '\(D;[A-Z]*;FA;;;S-1-5-21-[0-9-]+\)', '' -replace 'D:AI\(', 'D:(' }
$konti = 'venner-claude', 'venner-test', 'venner-signer'
# N: som virtuell disk, med vanlige Windows-rettigheter
"create vdisk file=C:\n.vhdx maximum=70000 type=expandable`nselect vdisk file=C:\n.vhdx`nattach vdisk`ncreate partition primary`nformat fs=ntfs quick label=N`nassign letter=N" | Set-Content C:\d.txt -Encoding ascii; diskpart /s C:\d.txt | Select-Object -Last 2
New-Item -ItemType Directory 'N:\Tors filer\privat' | Out-Null; 'hemmelig' | Set-Content 'N:\Tors filer\privat\a.txt'; 'peker' | Set-Content 'N:\Tors filer\offer.txt'
1..3000 | ForEach-Object { [IO.Directory]::CreateDirectory("N:\Tors filer\m\$($_ % 50)\$_") | Out-Null }
$rot0 = Sddl 'N:\'; $tor0 = (Sddl 'N:\Tors filer'), (Sddl 'N:\Tors filer\privat\a.txt'), (Sddl 'N:\Tors filer\offer.txt'), (Sddl 'N:\Tors filer\m\7'); "N:\ er $rot0"
function TorUrort($nar) {
  $q = (Sddl 'N:\Tors filer'), (Sddl 'N:\Tors filer\privat\a.txt'), (Sddl 'N:\Tors filer\offer.txt'), (Sddl 'N:\Tors filer\m\7'); 0..3 | ForEach-Object { if ((Uten $q[$_]) -ne (Uten $tor0[$_])) { Write-Host "ulik $_`n  før  $($tor0[$_])`n  nå   $($q[$_])`n  uten $(Uten $q[$_])" } }
  $n = (Sddl 'N:\Tors filer'), (Sddl 'N:\Tors filer\privat\a.txt'), (Sddl 'N:\Tors filer\offer.txt'), (Sddl 'N:\Tors filer\m\7'); Ok "Tors mapper har samme rettigheter og innhold ($nar)" (((Uten ($n -join '|')) -eq (Uten ($tor0 -join '|')) -and ($nar -ne 'etter fjerning' -or ($n -join '|') -eq ($tor0 -join '|'))) -and (Get-Content 'N:\Tors filer\privat\a.txt') -eq 'hemmelig' -and (Get-Content 'N:\Tors filer\offer.txt') -eq 'peker') }
function Som($t, [string[]]$linjer, $sek = 60) {  # kjører linjene som kontoen, med miljøet fra start.cmd
  $s = [IO.File]::ReadAllText("$r\$t\start.cmd"); $s = $s.Substring(0, $s.IndexOf('if exist')) + "cd /d $r\$t\bruk`r`nset PROMPT=~`r`n@echo on`r`n" + ($linjer -join "`r`n") + "`r`n@echo SLUTT-%ERRORLEVEL%`r`n"
  [IO.File]::WriteAllText("$r\$t\prove.cmd", $s, (New-Object Text.UTF8Encoding $false)); $l = "$r\$t\bruk\prove.log"; for ($i = 0; $i -lt 20 -and (Test-Path $l); $i++) { Remove-Item $l -ErrorAction SilentlyContinue; if (Test-Path $l) { Start-Sleep 1 } }
  Start-ScheduledTask -TaskName "Venner $t"; for ($i = 0; $i -lt $sek; $i++) { Start-Sleep 1; if ((Test-Path $l) -and ((Get-Content $l -Raw) -match '(?m)^SLUTT-')) { break } }
  Stop-ScheduledTask -TaskName "Venner $t"; $script:logg = if (Test-Path $l) { (Get-Content $l -Raw) } else { '' }; Write-Host "----- som $t`n$logg-----"; $logg
}
function Skillet {
  foreach ($t in 'claude', 'test', 'signer') {
    $andre = @('claude', 'test', 'signer' | Where-Object { $_ -ne $t })
    $x = Som $t @('whoami', 'whoami /groups | findstr /i "Performance Administrators" && echo LEKK-gruppe', 'whoami /priv | findstr /i Impersonate && echo LEKK-impersonate', "dir $r\$($andre[0])\runner && echo LEKK-1", "dir $r\$($andre[1])\bruk && echo LEKK-2", "dir $r\registrering && echo LEKK-3", "dir $r\nedlastet && echo LEKK-4", "echo x> $V\x.txt && echo LEKK-5", "echo x> $r\$t\start.cmd && echo LEKK-6", "echo x> $r\x.txt && echo LEKK-7", 'dir C:\Users\runneradmin && echo LEKK-8', 'dir N:\ && echo SER-TOPPEN', 'echo x> N:\x.txt && echo LEKK-10', "rd /s /q $r\$t\runner & mklink /J $r\$t\runner `"N:\Tors filer`" && echo LEKK-11", "echo x> $r\$t\bruk\mitt.txt && echo EGET-OK", 'git --version & node --version & python3 --version & jq --version & java -version', 'type "N:\Tors filer\privat\a.txt" && echo LEKK-kjent-navn')
    Ok "$t går som egen konto, uten rettigheter, og når ikke det den ikke skal" ($x -match "venner-$t" -and $x -notmatch '(?m)^LEKK-' -and $x -match '(?m)^EGET-OK' -and $x -match '(?m)^SER-TOPPEN' -and $x -match 'git version' -and $x -match 'v22\.' -and $x -match 'Python 3\.13' -and $x -match 'jq-1\.8' -and $x -match '17\.0\.21')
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

function FalskReg {  # ekte format, men en registrering som ikke finnes: runneren skal komme helt til GitHub og bli avvist der
  Add-Type -AssemblyName System.Security
  foreach ($t in 'claude', 'test', 'signer') {
    $q = (New-Object Security.Cryptography.RSACryptoServiceProvider 2048).ExportParameters($true); $f = { param($x) [Convert]::ToBase64String($x) }
    $k = [ordered]@{ d = & $f $q.D; dp = & $f $q.DP; dq = & $f $q.DQ; exponent = & $f $q.Exponent; inverseQ = & $f $q.InverseQ; modulus = & $f $q.Modulus; p = & $f $q.P; q = & $f $q.Q }
    $h = "$r\registrering\$t"; [IO.Directory]::CreateDirectory($h) | Out-Null; $g = [guid]::NewGuid()
    [IO.File]::WriteAllBytes("$h\.credentials_rsaparams", [Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::UTF8.GetBytes(($k | ConvertTo-Json -Compress)), $null, 'LocalMachine'))
    [IO.File]::WriteAllText("$h\.runner", '{"agentId":1,"agentName":"prove","poolId":1,"poolName":"Default","serverUrl":"https://pipelinesghubeus1.actions.githubusercontent.com/finnesikke/","gitHubUrl":"https://github.com/torsparhell/kal-pdabl66y","workFolder":"_work"}')
    [IO.File]::WriteAllText("$h\.credentials", '{"scheme":"OAuth","data":{"clientId":"' + $g + '","authorizationUrl":"https://vstoken.actions.githubusercontent.com/_apis/oauth2/token/' + $g + '","requireFipsCryptography":"True"}}')
  }
}
function DiagTekst($t) { "$(Get-ChildItem "$r\$t\runner\_diag\Runner_*.log" -ErrorAction SilentlyContinue | Get-Content -Raw) $(Get-Content "$r\$t\bruk\oppstart.log" -Raw -ErrorAction SilentlyContinue)" }
function Startet($fil) {
  Remove-Item Env:VENNER_PROVE -ErrorAction SilentlyContinue; try { Oppsett $fil *>&1 | Out-Host } catch { Write-Host "      stoppet med: $_" }; $env:VENNER_PROVE = '1'
  for ($i = 0; $i -lt 45 -and ('claude', 'test', 'signer' | Where-Object { (DiagTekst $_).Trim().Length -lt 300 }); $i++) { Start-Sleep 2 }; if ($fil -eq 'ny.ps1') { Start-Sleep 20 }; $x = DiagTekst claude; Write-Host "--- loggen til venner-claude"; ($x -split "`n") | Select-Object -Last 40 | ForEach-Object { Write-Host "| $($_.TrimEnd())" }
}
switch ($env:HVA) {
  'kort' { Oppsett; TorUrort 'kort' }
  'start' {
    if (-not (Get-Command diskpart -ErrorAction SilentlyContinue) -or -not (Test-Path N:\)) { throw 'Fikk ikke laget N:' }
    Oppsett 'utlagt.ps1'; FalskReg; Startet 'utlagt.ps1'; foreach ($t in 'claude', 'test', 'signer') { Ok "feilen fra Tors PC gjenskapt med den utlagte ($t)" ((DiagTekst $t) -match "Permission to read the directory|Access to the path 'N:") }
    Write-Host '======== den nye, oppå'; Startet 'ny.ps1'
    foreach ($t in 'claude', 'test', 'signer') { $d = DiagTekst $t; Ok "$t kommer forbi mappesjekken og når fram til GitHub" ($d -match 'registration has been deleted|Failed to create a session|TaskAgentSession|VssOAuthTokenRequestException|Unauthorized|status code.{0,20}40[0-9]|NotFound|40[0-9] \(' -and $d -notmatch 'Permission to read the directory|Access to the path|data is invalid') }
    Ok 'ingen ny kode ble spurt etter' ((Get-Content "$r\registrering\test\.runner" -Raw) -match '"prove"')
    # Blir den gående? Et lite program i stedet for GitHubs, for registreringen er oppdiktet: alt rundt er det ekte (oppgave, konto, tømming, run.cmd)
    foreach ($t in 'claude', 'test', 'signer') { Stop-ScheduledTask "Venner $t" }; Get-CimInstance Win32_Process | Where-Object ExecutablePath -like "$r*" | ForEach-Object { Write-Host "gikk fortsatt: $($_.ExecutablePath)"; Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }; Start-Sleep 3
    foreach ($t in 'claude', 'test', 'signer') { Disable-ScheduledTask "Venner $t" | Out-Null; Stop-ScheduledTask "Venner $t" }; $sd = @($konti | ForEach-Object { (Get-LocalUser $_).SID.Value })
    for ($i = 0; $i -lt 20; $i++) { $pr = @(Get-CimInstance Win32_Process | Where-Object { (Invoke-CimMethod $_ -MethodName GetOwnerSid -ErrorAction SilentlyContinue).Sid -in $sd }); if (-not $pr.Count) { break }; $pr | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }; Start-Sleep 1 }
    foreach ($t in 'claude', 'test', 'signer') { Copy-Item C:\Windows\System32\PING.EXE "$r\$t\runner\bin\Runner.Listener.exe" -Force; Copy-Item C:\Windows\System32\en-US\PING.EXE.mui "$r\$t\runner\bin\" -Force -ErrorAction SilentlyContinue; Write-Host "$t oppgave: $((Get-ScheduledTask "Venner $t").State)" }
    foreach ($t in 'claude', 'test', 'signer') { Stop-ScheduledTask "Venner $t"; $h = "$r\$t\runner\run-helper.cmd.template"; [IO.File]::WriteAllText($h, ([IO.File]::ReadAllText($h) -replace 'Runner\.Listener\.exe" run %\*', 'Runner.Listener.exe" -t 127.0.0.1')); Enable-ScheduledTask "Venner $t" | Out-Null; Start-ScheduledTask "Venner $t" }
    Start-Sleep 60; $oppe = @(Get-CimInstance Win32_Process -Filter "Name='Runner.Listener.exe'" | Where-Object ExecutablePath -like "$r*"); Write-Host "går etter et minutt: $($oppe.ExecutablePath -join ', ')"; Ok 'oppgavene, tømmingen og run.cmd holder tjenestene gående' ($oppe.Count -eq 3)
    $env:VENNER_FJERN = '1'; Oppsett; Borte
  }
  'sperr' {
    function Alle { $o = @{}; Get-ChildItem N:\ -Force | Where-Object { $_.Name -notin 'venner-bygg', 'System Volume Information', '$RECYCLE.BIN' } | ForEach-Object { $_; if ($_.PSIsContainer) { Get-ChildItem -LiteralPath $_.FullName -Recurse -Force } } | ForEach-Object { $o[$_.FullName] = "$(Sddl $_.FullName)|$(if (-not $_.PSIsContainer) { $_.LastWriteTimeUtc.Ticks })" }; $o }
    function Like($a, $b) { $u = @($a.Keys | Where-Object { $a[$_] -ne $b[$_] }); $u | Select-Object -First 5 | ForEach-Object { Write-Host "ulik: $_`n  $($a[$_])`n  $($b[$_])" }; $a.Count -eq $b.Count -and -not $u.Count }
    [IO.Directory]::CreateDirectory('N:\iMobieBackup\x') | Out-Null; 'kopi' | Set-Content N:\iMobieBackup\x\k.txt; 'los' | Set-Content N:\los.txt; [IO.Directory]::CreateDirectory('N:\Stengt æøå') | Out-Null; 'x' | Set-Content 'N:\Stengt æøå\f.txt'
    icacls 'N:\iMobieBackup\x' /inheritance:d /grant 'Everyone:(OI)(CI)F' | Out-Null; Move-Item N:\iMobieBackup\x\k.txt 'N:\Tors filer\flyttet.txt'; 'ny' | Set-Content N:\iMobieBackup\x\k.txt; icacls 'N:\Stengt æøå\f.txt' /inheritance:r /grant 'SYSTEM:F' | Out-Null
    cmd /c 'mklink /J "N:\Tors filer\lenke" C:\Windows\Temp' | Out-Null; $tmp0 = Sddl C:\Windows\Temp; $dyp = 'N:\Tors filer\' + ((1..6 | ForEach-Object { 'dyp' * 9 }) -join '\'); [IO.Directory]::CreateDirectory($dyp) | Out-Null; 'dypt nede' | Set-Content "$dyp\d.txt"
    [IO.Directory]::CreateDirectory('\\?\N:\Tors filer\lang\' + ((1..12 | ForEach-Object { 'l' * 30 }) -join '\')) | Out-Null
    $for = Alle; $env:VENNER_FJERN = $null; Oppsett 'utlagt.ps1'
    $les = @('type "N:\Tors filer\privat\a.txt" && echo LEKK-a', 'type "N:\Tors filer\flyttet.txt" && echo LEKK-b', 'type N:\iMobieBackup\x\k.txt && echo LEKK-c', 'type N:\los.txt && echo LEKK-d', 'echo x>> N:\iMobieBackup\x\ny.txt && echo LEKK-e', 'dir "N:\Tors filer" && echo LEKK-f', 'type N:\senere\s.txt && echo LEKK-g', 'type N:\iMobieBackup\x\senere.txt && echo LEKK-h', "type `"$dyp\d.txt`" && echo LEKK-dyp")
    $x = Som test $les; Ok 'med den utlagte er de åpne, også dypt nede (prøven er reell)' ($x -match '(?m)^LEKK-a' -and $x -match '(?m)^LEKK-dyp'); Remove-Item N:\iMobieBackup\x\ny.txt -ErrorAction SilentlyContinue; $for = Alle
    # Stor mappe, og avbrudd midt i
    1..100000 | ForEach-Object { if ($_ % 200 -eq 1) { $m = "N:\Tors filer\stor\$_"; [IO.Directory]::CreateDirectory($m) | Out-Null }; [IO.File]::WriteAllText("$m\$_", '') }
    [IO.File]::WriteAllText("$her\k.ps1", "`$env:VENNER_PROVE='1'; Get-Content -Raw -Encoding UTF8 '$her\ny.ps1' | iex"); $p = Start-Process powershell -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "$her\k.ps1" -RedirectStandardOutput "$her\k.log" -PassThru
    for ($i = 0; $i -lt 1500 -and -not $p.HasExited; $i++) { Start-Sleep -Milliseconds 100; if ((Get-Content "$her\k.log" -Raw -ErrorAction SilentlyContinue) -match 'N:.Tors filer') { break } }; Start-Sleep 2; $gikk = -not $p.HasExited; taskkill /f /t /pid $p.Id | Out-Null; Ok 'avbrutt midt i: kontoene er av' ($gikk -and -not (Get-LocalUser venner-* | Where-Object Enabled))
    $t0 = Get-Date; Oppsett; Write-Host "med 100 000 filer: $([int]((Get-Date) - $t0).TotalSeconds) s i alt"; Ok 'etter avbrudd er alt stengt' ((Som test @('type "N:\Tors filer\stor\99801\100000" && echo LEKK-1', 'type "N:\Tors filer\stor\1\1" && echo LEKK-2')) -notmatch '(?m)^LEKK-')
    Oppsett; [IO.Directory]::CreateDirectory('N:\senere') | Out-Null; 's' | Set-Content N:\senere\s.txt; 's' | Set-Content N:\iMobieBackup\x\senere.txt
    foreach ($t in 'claude', 'test', 'signer') { $x = Som $t ($les + 'dir N:\venner-bygg && echo EGEN-OK'); Ok "$t når ingenting av det, heller ikke dypt nede eller det som ble laget etterpå" ($x -notmatch '(?m)^LEKK-' -and $x -match '(?m)^EGEN-OK') }
    Ok 'eieren når alt som før' ((Get-Content 'N:\Tors filer\privat\a.txt') -eq 'hemmelig' -and (Get-Content "$dyp\d.txt") -eq 'dypt nede'); $e = Alle; Ok 'bare nekt-regler for de tre er lagt til. Eier, arv og alt annet er likt' (-not ($for.Keys | Where-Object { (Uten $e[$_]) -ne (Uten $for[$_]) })); icacls 'N:\Tors filer' /grant '*S-1-5-32-546:(OI)(CI)R' | Out-Null; Ok 'en ny rettighet eieren gir, går fortsatt nedover i mappene' ((icacls 'N:\Tors filer\privat\a.txt') -match 'Guests:\(I\)' -and (icacls "$dyp\d.txt") -match 'Guests:\(I\)'); icacls 'N:\Tors filer' /remove '*S-1-5-32-546' | Out-Null; foreach ($t in 'claude', 'test') { Ok "$t er fortsatt stengt ute etterpå" ((Som $t $les) -notmatch '(?m)^LEKK-') }; Ok 'det bak lenken er ikke rørt' ((Sddl C:\Windows\Temp) -eq $tmp0)
    Oppsett; Bygg test; Remove-Item N:\senere -Recurse -Force; Remove-Item N:\iMobieBackup\x\senere.txt
    Remove-Item 'N:\Tors filer\stor' -Recurse -Force; $env:VENNER_FJERN = '1'; Oppsett; Ok 'etter fjerning er alt nøyaktig som før' (Like $for (Alle)); Borte
  }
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
