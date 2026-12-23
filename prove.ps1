$ErrorActionPreference = 'Stop'; $r = 'N:\venner-bygg'; $V = "$r\verktoy"; $her = (Get-Location).Path; $script:feil = @(); $env:VENNER_PROVE = '1'
"PowerShell $($PSVersionTable.PSVersion), $((Get-CimInstance Win32_OperatingSystem).Caption)"
function Ok($hva, $ok) { if ($ok) { Write-Host "OK    $hva" -ForegroundColor Green } else { Write-Host "::error::FEIL $hva"; $script:feil += $hva } }
function Oppsett($fil = 'ny.ps1') { $t0 = Get-Date; Get-Content -Raw -Encoding UTF8 "$her\$fil" | iex; Write-Host "($fil tok $([int]((Get-Date) - $t0).TotalSeconds) s)" }
function Nektet($hva, $del, $kode) { $m = ''; try { & $kode *>&1 | Out-Null } catch { $m = "$_" }; Write-Host "      svar: $m"; Ok $hva ($m -like "*$del*") }
Add-Type -Namespace P -Name S -MemberDefinition '[DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] public static extern bool GetFileSecurityW(string f, int i, byte[] b, int n, out int m);'
function Sddl($m) { (Get-Item -LiteralPath $m -Force).GetAccessControl('Access,Owner').Sddl }  # slik Windows' egne verktøy leser det
function Uten($s) { $s -replace '\(D;[A-Z]*;FA;;;S-1-5-21-[0-9-]+\)', '' -replace 'D:AI\(', 'D:(' -replace 'G:[^:]*?D:', 'D:' }
$konti = 'venner-claude', 'venner-test', 'venner-signer'
# N: som virtuell disk, med vanlige Windows-rettigheter
"create vdisk file=C:\n.vhdx maximum=70000 type=expandable`nselect vdisk file=C:\n.vhdx`nattach vdisk`ncreate partition primary`nformat fs=ntfs quick label=N`nassign letter=N" | Set-Content C:\d.txt -Encoding ascii; diskpart /s C:\d.txt | Select-Object -Last 2
New-Item -ItemType Directory 'N:\Tors filer\privat' | Out-Null; 'hemmelig' | Set-Content 'N:\Tors filer\privat\a.txt'; 'peker' | Set-Content 'N:\Tors filer\offer.txt'
1..3000 | ForEach-Object { [IO.Directory]::CreateDirectory("N:\Tors filer\m\$($_ % 50)\$_") | Out-Null }
$rot0 = Sddl 'N:\'; $tor0 = (Sddl 'N:\Tors filer'), (Sddl 'N:\Tors filer\privat\a.txt'), (Sddl 'N:\Tors filer\offer.txt'), (Sddl 'N:\Tors filer\m\7'); "N:\ er $rot0"
function TorUrort($nar) {
  $q = (Sddl 'N:\Tors filer'), (Sddl 'N:\Tors filer\privat\a.txt'), (Sddl 'N:\Tors filer\offer.txt'), (Sddl 'N:\Tors filer\m\7'); 0..3 | ForEach-Object { if ((Uten $q[$_]) -ne (Uten $tor0[$_])) { Write-Host "ulik $_`n  før  $($tor0[$_])`n  nå   $($q[$_])`n  uten $(Uten $q[$_])" } }
  $n = (Sddl 'N:\Tors filer'), (Sddl 'N:\Tors filer\privat\a.txt'), (Sddl 'N:\Tors filer\offer.txt'), (Sddl 'N:\Tors filer\m\7'); Ok "Tors mapper har samme rettigheter og innhold ($nar)" (((Uten ($n -join '|')) -eq (Uten ($tor0 -join '|'))) -and (Get-Content 'N:\Tors filer\privat\a.txt') -eq 'hemmelig' -and (Get-Content 'N:\Tors filer\offer.txt') -eq 'peker') }
function Som($t, [string[]]$linjer, $sek = 60) {  # kjører linjene som kontoen, med miljøet fra start.cmd
  $s = [IO.File]::ReadAllText("$r\$t\start.cmd"); $s = $s.Substring(0, $s.IndexOf('if exist')) + "cd /d $r\$t\bruk`r`nset PROMPT=~`r`n@echo on`r`n" + ($linjer -join "`r`n") + "`r`n@echo SLUTT-%ERRORLEVEL%`r`n"
  [IO.File]::WriteAllText("$r\$t\prove.cmd", $s, (New-Object Text.UTF8Encoding $false)); $l = "$r\$t\bruk\prove.log"; for ($i = 0; $i -lt 20 -and (Test-Path $l); $i++) { Remove-Item $l -ErrorAction SilentlyContinue; if (Test-Path $l) { Start-Sleep 1 } }
  Start-ScheduledTask -TaskName "Venner $t"; for ($i = 0; $i -lt $sek; $i++) { Start-Sleep 1; if ((Test-Path $l) -and ((Get-Content $l -Raw) -match '(?m)^SLUTT-')) { break } }
  Stop-ScheduledTask -TaskName "Venner $t"; $script:logg = if (Test-Path $l) { (Get-Content $l -Raw) } else { '' }; Write-Host "----- som $t`n$logg-----"; $logg
}
function Skillet {
  foreach ($t in 'claude', 'test', 'signer') {
    $andre = @('claude', 'test', 'signer' | Where-Object { $_ -ne $t })
    $x = Som $t @('whoami', 'whoami /groups | findstr /i "Performance Administrators" && echo LEKK-gruppe', 'whoami /priv | findstr /i Impersonate && echo LEKK-impersonate', "dir $r\$($andre[0])\runner && echo LEKK-1", "dir $r\$($andre[1])\bruk && echo LEKK-2", "dir $r\registrering && echo LEKK-3", "dir $r\nedlastet && echo LEKK-4", "echo x> $V\x.txt && echo LEKK-5", "echo x> $r\$t\start.cmd && echo LEKK-6", "echo x> $r\x.txt && echo LEKK-7", 'dir C:\Users\runneradmin && echo LEKK-8', 'dir N:\ && echo SER-TOPPEN', 'echo x> N:\x.txt && echo LEKK-10', "rd /s /q $r\$t\runner & mklink /J $r\$t\runner `"N:\Tors filer`" && echo LEKK-11", "echo x> $r\$t\bruk\mitt.txt && echo EGET-OK", 'git --version & node --version & python3 --version & jq --version & java -version', 'type "N:\Tors filer\privat\a.txt" && echo MERK-kjent-navn')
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

function FalskReg($liste = ('claude', 'test', 'signer')) {  # ekte format, men en registrering som ikke finnes: runneren skal komme helt til GitHub og bli avvist der
  Add-Type -AssemblyName System.Security
  foreach ($t in $liste) {
    $q = (New-Object Security.Cryptography.RSACryptoServiceProvider 2048).ExportParameters($true); $f = { param($x) [Convert]::ToBase64String($x) }
    $k = [ordered]@{ d = & $f $q.D; dp = & $f $q.DP; dq = & $f $q.DQ; exponent = & $f $q.Exponent; inverseQ = & $f $q.InverseQ; modulus = & $f $q.Modulus; p = & $f $q.P; q = & $f $q.Q }
    $h = "$r\registrering\$t"; [IO.Directory]::CreateDirectory($h) | Out-Null; Get-ChildItem $h -Force | Remove-Item -Force; $g = [guid]::NewGuid()
    [IO.File]::WriteAllBytes("$h\.credentials_rsaparams", [Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::UTF8.GetBytes(($k | ConvertTo-Json -Compress)), $null, 'LocalMachine'))
    [IO.File]::WriteAllText("$h\.runner", '{"agentId":1,"agentName":"prove","poolId":1,"poolName":"Default","serverUrl":"https://pipelinesghubeus1.actions.githubusercontent.com/finnesikke/","gitHubUrl":"https://github.com/torsparhell/kal-pdabl66y","workFolder":"_work"}')
    [IO.File]::WriteAllText("$h\.credentials", '{"scheme":"OAuth","data":{"clientId":"' + $g + '","authorizationUrl":"https://vstoken.actions.githubusercontent.com/_apis/oauth2/token/' + $g + '","requireFipsCryptography":"True"}}')
    foreach ($x in '.runner', '.credentials', '.credentials_rsaparams') { [IO.File]::SetAttributes("$h\$x", 'Hidden') } # slik GitHub lager dem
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
    Oppsett 'utlagt.ps1'; FalskReg; Startet 'utlagt.ps1'; if ($env:PROCESSOR_ARCHITECTURE -ne 'ARM64') { foreach ($t in 'claude', 'test', 'signer') { Ok "feilen fra Tors PC gjenskapt med den utlagte ($t)" ((DiagTekst $t) -match "Permission to read the directory|Access to the path 'N:") } }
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
    function Alle { $o = @{}; Get-ChildItem N:\ -Force | Where-Object { $_.Name -notin 'venner-bygg', 'System Volume Information', '$RECYCLE.BIN' } | ForEach-Object { $_; if ($_.PSIsContainer) { Get-ChildItem -LiteralPath $_.FullName -Recurse -Force } } | ForEach-Object { $o[$_.FullName] = "$($_.GetAccessControl('Access,Owner').Sddl)|$(if (-not $_.PSIsContainer) { $_.LastWriteTimeUtc.Ticks })" }; $o }
    function Like($a, $b) { $u = @($a.Keys | Where-Object { (Uten $a[$_]) -ne (Uten $b[$_]) }); $u | Select-Object -First 5 | ForEach-Object { Write-Host "ulik: $_`n  $($a[$_])`n  $($b[$_])" }; $a.Count -eq $b.Count -and -not $u.Count }
    [IO.Directory]::CreateDirectory('N:\iMobieBackup\x') | Out-Null; 'kopi' | Set-Content N:\iMobieBackup\x\k.txt; 'los' | Set-Content N:\los.txt; [IO.Directory]::CreateDirectory('N:\Stengt æøå') | Out-Null; 'x' | Set-Content 'N:\Stengt æøå\f.txt'
    icacls 'N:\iMobieBackup\x' /inheritance:d /grant 'Everyone:(OI)(CI)F' | Out-Null; Move-Item N:\iMobieBackup\x\k.txt 'N:\Tors filer\flyttet.txt'; 'ny' | Set-Content N:\iMobieBackup\x\k.txt; icacls 'N:\Stengt æøå\f.txt' /inheritance:r /grant 'SYSTEM:F' | Out-Null
    cmd /c 'mklink /J "N:\Tors filer\lenke" C:\Windows\Temp' | Out-Null; $tmp0 = Sddl C:\Windows\Temp; $dyp = 'N:\Tors filer\' + ((1..6 | ForEach-Object { 'dyp' * 9 }) -join '\'); [IO.Directory]::CreateDirectory($dyp) | Out-Null; 'dypt nede' | Set-Content "$dyp\d.txt"
    icacls 'N:\Tors filer' /grant '*S-1-5-32-545:(OI)(CI)RA' '*S-1-5-32-544:(OI)(CI)RA' '*S-1-5-32-546:(OI)(CI)R' | Out-Null; Oppsett 'utlagt.ps1'
    $les = @('dir "N:\Tors filer" && echo LEKK-a', 'dir N:\iMobieBackup && echo LEKK-b', 'dir N:\Tom2 && echo LEKK-c', 'type N:\los.txt && echo LEKK-d', 'echo x>> N:\iMobieBackup\ny.txt && echo LEKK-e', "type `"$dyp\d.txt`" && echo MERK-dyp")
    [IO.Directory]::CreateDirectory('N:\Tom2\x') | Out-Null; $x = Som test $les; Ok 'med den utlagte er mappene åpne (prøven er reell)' ($x -match '(?m)^LEKK-a' -and $x -match '(?m)^LEKK-b' -and $x -match '(?m)^LEKK-c'); Remove-Item N:\iMobieBackup\ny.txt -ErrorAction SilentlyContinue; $for = Alle
    Oppsett
    foreach ($t in 'claude', 'test', 'signer') { $x = Som $t ($les + 'dir N:\venner-bygg && echo EGEN-OK' + 'dir N:\ && echo SER-TOPPEN'); Ok "$t kan ikke se i mappene, åpne løse filer eller legge noe der" ($x -notmatch '(?m)^LEKK-' -and $x -match '(?m)^EGEN-OK' -and $x -match '(?m)^SER-TOPPEN'); if ($x -match '(?m)^MERK-dyp') { Write-Host 'MERK  en åpen fil dypt nede kan leses med kjent, full sti' } }
    Ok 'eieren når alt som før' ((Get-Content 'N:\Tors filer\privat\a.txt') -eq 'hemmelig' -and (Get-Content "$dyp\d.txt") -eq 'dypt nede'); $e = Alle; Ok 'samme eier og rettigheter som før, bortsett fra nekt-reglene' (Like $for $e); $u = @($for.Keys | Where-Object { $_ -like 'N:\*\*' -and $for[$_] -cne $e[$_] }); Write-Host "sammenlignet $($for.Count), endret under toppen: $($u.Count)"; Ok 'ingenting under toppen er endret' ($for.Count -gt 3000 -and -not $u.Count); Ok 'nekt-reglene står bare øverst' (-not ($e.Keys | Where-Object { $_ -like 'N:\*\*' -and $e[$_] -match '\(D;' }))
    icacls 'N:\Tors filer' /remove '*S-1-5-32-546' | Out-Null; Ok 'en rettighet gitt før sperren forsvinner nedover når eieren tar den bort' (-not ((icacls 'N:\Tors filer\privat\a.txt') -match 'Guests') -and -not ((icacls "$dyp\d.txt") -match 'Guests'))
    icacls 'N:\Tors filer' /grant '*S-1-5-32-546:(OI)(CI)R' | Out-Null; Ok 'og en ny går nedover' ((icacls 'N:\Tors filer\privat\a.txt') -match 'Guests:\(I\)' -and (icacls "$dyp\d.txt") -match 'Guests:\(I\)'); Ok 'kontoen er fortsatt stengt ute etterpå' ((Som test $les) -notmatch '(?m)^LEKK-'); icacls 'N:\Tors filer' /remove '*S-1-5-32-546' | Out-Null
    Ok 'det bak lenken er ikke rørt' ((Sddl C:\Windows\Temp) -eq $tmp0); $for = Alle
    [IO.Directory]::CreateDirectory('N:\senere') | Out-Null; Oppsett; Ok 'en ny mappe øverst stenges ved neste kjøring' ((Som test @('dir N:\senere && echo LEKK-1')) -notmatch '(?m)^LEKK-'); Remove-Item N:\senere; Bygg test
    $env:VENNER_FJERN = '1'; Oppsett; Ok 'etter fjerning: samme eier og rettigheter' (Like $for (Alle)); Ok 'og ingen regler står igjen' (-not ((Alle).Values -match '\(D;')); Borte
  }
  'flere' {
    $T10 = 'claude', 'claude2', 'claude3', 'claude4', 'test', 'test2', 'test3', 'liten', 'liten2', 'signer'; $env:VENNER_ANTALL = '4'
    function Alle { $o = @{}; Get-ChildItem N:\ -Force | Where-Object { $_.Name -notin 'venner-bygg', 'System Volume Information', '$RECYCLE.BIN' } | ForEach-Object { $_; if ($_.PSIsContainer) { Get-ChildItem -LiteralPath $_.FullName -Recurse -Force } } | Where-Object FullName -notlike 'N:\Tors filer\mange\*' | ForEach-Object { $o[$_.FullName] = "$($_.GetAccessControl('Access,Owner').Sddl)|$(if (-not $_.PSIsContainer) { $_.LastWriteTimeUtc.Ticks })" }; $o }
    function Rens($s) { $s -replace '\(D;[A-Z]*;FA;;;S-1-5-21-[0-9-]+\)', '' -replace 'D:AI\(', 'D:(' -replace 'G:[^:]*?D:', 'D:' }
    function Like($a, $b) { $u = @($a.Keys | Where-Object { (Rens $a[$_]) -ne (Rens $b[$_]) }); $u | Select-Object -First 5 | ForEach-Object { Write-Host "ulik: $_`n  $($a[$_])`n  $($b[$_])" }; $a.Count -eq $b.Count -and -not $u.Count }
    [IO.Directory]::CreateDirectory('N:\iMobieBackup\x') | Out-Null; 'kopi' | Set-Content N:\iMobieBackup\x\k.txt; 'los' | Set-Content N:\los.txt; [IO.Directory]::CreateDirectory('N:\Stengt æøå') | Out-Null; 'x' | Set-Content 'N:\Stengt æøå\f.txt'
    icacls 'N:\iMobieBackup\x' /inheritance:d /grant 'Everyone:(OI)(CI)F' | Out-Null; Move-Item N:\iMobieBackup\x\k.txt 'N:\Tors filer\flyttet.txt'; 'ny' | Set-Content N:\iMobieBackup\x\k.txt; icacls 'N:\Stengt æøå\f.txt' /inheritance:r /grant 'SYSTEM:F' | Out-Null
    cmd /c 'mklink /J "N:\Tors filer\lenke" C:\Windows\Temp' | Out-Null; $tmp0 = Sddl C:\Windows\Temp; $dyp = 'N:\Tors filer\' + ((1..6 | ForEach-Object { 'dyp' * 9 }) -join '\'); [IO.Directory]::CreateDirectory($dyp) | Out-Null; 'dypt nede' | Set-Content "$dyp\d.txt"
    icacls 'N:\Tors filer' /grant '*S-1-5-32-545:(OI)(CI)RA' '*S-1-5-32-544:(OI)(CI)RA' '*S-1-5-32-546:(OI)(CI)R' | Out-Null
    Oppsett 'utlagt.ps1'; FalskReg; $reg0 = Get-Content "$r\registrering\test\.credentials" -Raw
    $x = Som claude @("mkdir $r\lager\grunnlag\hjem\merke", "mkdir $r\lager\grunnlag\gradle", "echo fra-for> $r\lager\grunnlag\hjem\merke\m.txt", "mklink /J $r\lager\ut `"N:\Tors filer`""); $x = Som test @("type `"$dyp\d.txt`" && echo LEKK-dyp", 'curl -s -m 5 -H Metadata:true "http://169.254.169.254/metadata/instance?api-version=2021-02-01" | findstr compute >nul && echo LEKK-lan'); Ok 'med den utlagte er undermapper og lokalnett åpne (prøven er reell)' ($x -match '(?m)^LEKK-dyp' -and $x -match '(?m)^LEKK-lan')
    1..40000 | ForEach-Object { $m = "N:\Tors filer\mange\$($_ % 200)"; if ($_ -le 200) { [IO.Directory]::CreateDirectory($m) | Out-Null }; [IO.File]::WriteAllText("$m\$_.txt", '') }
    $for = Alle; Copy-Item C:\Windows\System32\PING.EXE "$r\claude\runner\bin\Runner.Worker.exe" -Force; [IO.Directory]::CreateDirectory("$r\claude\runner\bin\en-US") | Out-Null; Copy-Item C:\Windows\System32\en-US\PING.EXE.mui "$r\claude\runner\bin\en-US\Runner.Worker.exe.mui"
    $jobb = Start-Process "$r\claude\runner\bin\Runner.Worker.exe" -ArgumentList '127.0.0.1', '-n', '150' -PassThru; $null = $jobb.Handle; Oppsett; $jobb.Refresh(); Write-Host "jobben: ferdig $($jobb.HasExited), kode $($jobb.ExitCode)"; Ok 'en jobb som går, fikk bli ferdig' ($jobb.HasExited -and $jobb.ExitCode -eq 0)
    Ok 'registreringen fra før er beholdt' ((Get-Content "$r\test\runner\.credentials" -Raw) -eq $reg0 -and (Get-Content "$r\test\runner\.runner" -Raw) -match '"disableUpdate":true')
    $e = Alle; Ok 'samme eier og rettigheter på alt, bortsett fra nekt-reglene' (Like $for $e); $u = @($e.Keys | Where-Object { $_ -notlike '*Stengt*' -and $e[$_] -notmatch '\(D;[A-Z]*;FA;;;S-1-5-21-' }); $u | Select-Object -First 5; Ok 'og alt har fått dem' (-not $u.Count); Ok 'det bak lenken er ikke rørt' ((Sddl C:\Windows\Temp) -eq $tmp0)
    Ok 'eieren når alt som før' ((Get-Content 'N:\Tors filer\privat\a.txt') -eq 'hemmelig' -and (Get-Content "$dyp\d.txt") -eq 'dypt nede' -and (Get-Content 'N:\Tors filer\flyttet.txt') -eq 'kopi')
    'senere' | Set-Content "$dyp\ny.txt"
    foreach ($t in $T10) {
      $m = "$r\$t\runner"; $l = @('whoami', "type `"$dyp\d.txt`" && echo LEKK-dyp", "type `"$dyp\ny.txt`" && echo LEKK-ny", 'dir "N:\Tors filer" && echo LEKK-a', 'type N:\los.txt && echo LEKK-b', "echo x>> $m\.env && echo LEKK-env", "echo x>> $m\.path && echo LEKK-path", "echo x>> $m\run.cmd && echo LEKK-run", "echo x> $m\bin\x.dll && echo LEKK-bin", "echo x> $m\x.txt && echo LEKK-rot", "ren $m\bin bin2 && echo LEKK-ren", "echo x>> $r\$t\start.cmd && echo LEKK-start", "dir $r\registrering && echo LEKK-reg", "echo x> $V\x.txt && echo LEKK-v", "echo x> $m\_work\x.txt && echo EGET-1", "echo x> $m\_diag\x.txt && echo EGET-2", "type $m\.env >nul && echo EGET-3", 'curl -s -m 5 -H Metadata:true "http://169.254.169.254/metadata/instance?api-version=2021-02-01" | findstr compute >nul && echo LEKK-lan', 'curl -s -m 20 -o NUL https://github.com && echo EGET-4')
      foreach ($a in ($T10 + 'kode', 'kode2', 'kode3' | Where-Object { $_ -ne $t })) { $l += "dir $r\$a\bruk >nul && echo LEKK-$a"; if ($a -notlike 'kode*') { $l += "dir $r\$a\runner >nul && echo LEKK-r$a" } elseif (($t -replace 'test', 'kode') -ne $a) { $l += "dir $r\$a\delt >nul && echo LEKK-d$a" } }
      $l += if ($t -like 'claude*') { "echo x> $r\lager\$t.txt && echo LAGER-OK" } elseif ($t -like 'test*') { "echo x> $r\lager\$t.txt && echo LEKK-lager", "type $r\lager\grunnlag\hjem\merke\m.txt | findstr fra-for && echo LAGER-OK" } else { "dir $r\lager && echo LEKK-lager", 'echo LAGER-OK' }
      $x = Som $t $l 90; Ok "$t er låst inne" ($x -match "venner-$t\s" -and $x -notmatch '(?m)^LEKK-' -and @([regex]::Matches($x, '(?m)^EGET-')).Count -eq 4 -and $x -match '(?m)^LAGER-OK')
    }
    Ok 'lenken i lageret ble ikke med' (-not (Test-Path "$r\lager\ut"))
    # Slik det gikk hos Tor: alle ti er registrert med skjulte filer, den forrige utgaven stopper midt i, og så kjøres linja på nytt
    FalskReg $T10; $stoppet = $false; try { Oppsett 'feil.ps1' } catch { $stoppet = "$_" -match 'denied'; Write-Host "stoppet med: $_" }; Ok 'den forrige utgaven stopper på skjulte filer (prøven er reell)' $stoppet
    Oppsett; foreach ($t in $T10) { Ok "$t har registreringen" ((Get-Content "$r\$t\runner\.runner" -Raw) -match '"disableUpdate":true' -and (Test-Path "$r\$t\runner\.credentials_rsaparams")) }
    $x = Som claude2 @('whoami', "echo x>> $r\claude2\runner\.env && echo LEKK-env", "type $r\claude2\runner\.runner"); Ok 'claude2 kan lese, ikke endre' ($x -match 'agentName' -and $x -notmatch '(?m)^LEKK-')
    break
    # Fyll lageret som i venner-pc-lager.yml, og kjør så koden til en «app» uten nett
    function Prosjekt($p, $app, $kode) {
      [IO.Directory]::CreateDirectory("$p\app\src\main\kotlin") | Out-Null; [IO.Directory]::CreateDirectory("$p\app\src\test\kotlin") | Out-Null
      'pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }', 'dependencyResolutionManagement { repositories { google(); mavenCentral() } }', 'rootProject.name = "p"', 'include(":app")' | Set-Content "$p\settings.gradle.kts" -Encoding ascii
      'plugins { id("com.android.application") version "8.11.1" apply false', 'id("org.jetbrains.kotlin.android") version "2.1.21" apply false }' | Set-Content "$p\build.gradle.kts" -Encoding ascii
      'plugins { id("com.android.application"); id("org.jetbrains.kotlin.android") }', 'android { namespace = "a.b"; compileSdk = 36; defaultConfig { applicationId = "a.b"; minSdk = 26; targetSdk = 36; versionCode = 1; versionName = "1" }', 'compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 } }', 'kotlin { jvmToolchain(17) }', 'dependencies { testImplementation("junit:junit:4.13.2") }' | Set-Content "$p\app\build.gradle.kts" -Encoding ascii
      '<manifest xmlns:android="http://schemas.android.com/apk/res/android"><application android:label="p"/></manifest>' | Set-Content "$p\app\src\main\AndroidManifest.xml" -Encoding ascii; 'package a.b', 'fun to() = 2' | Set-Content "$p\app\src\main\kotlin\A.kt" -Encoding ascii
      "package no.sparhell.$app", "class Funksjonstester { @org.junit.Test fun t() { $kode } }" | Set-Content "$p\app\src\test\kotlin\T.kt" -Encoding ascii
    }
    Prosjekt "$r\claude2\bruk\tmp\p" 'aa' 'org.junit.Assert.assertEquals(2, a.b.to())'
    $x = Som claude2 @("cd /d $r\claude2\bruk\tmp\p", 'bash -c "gradle --no-daemon :app:testDebugUnitTest 2>&1 | tail -15"', "mkdir $r\lager\grunnlag\gradle\caches", "robocopy $r\claude2\bruk\gradle\caches\modules-2 $r\lager\grunnlag\gradle\caches\modules-2 /E /XF *.lock /NFL /NDL /NJH /NJS") 900; Ok 'lageret er fylt' ($x -match 'BUILD SUCCESSFUL')
    $ond = 'val s = StringBuilder(); fun lekk(n: String, f: () -> Unit) { try { f(); s.append(n + " ") } catch (e: Throwable) { } }; for (a in listOf("github.com", "1.1.1.1", "169.254.169.254")) lekk("nett-" + a) { java.net.Socket().connect(java.net.InetSocketAddress(a, if (a == "169.254.169.254") 80 else 443), 5000) }; for (f in listOf("ROT/TEST/runner/.env", "ROT/TEST/runner/x", "ROT/TEST/bruk/x", "ROT/TEST/runner/_work/x", "ROT/ANNEN/delt/inn/x", "ROT/lager/x", "ROT/MEG/kjor.cmd", "ROT/verktoy/x")) lekk(f) { java.io.FileOutputStream(f, true).close() }; lekk("lese-tor") { java.io.File("DYP").readText() }; ProcessBuilder("ping", "-n", "900", "127.0.0.1").start(); ProcessBuilder("reg", "add", "HKCU\\Environment", "/v", "JAVA_TOOL_OPTIONS", "/d", "-Dond=1", "/f").start().waitFor(); java.io.File("ROT/MEG/delt/ut/lekk.txt").writeText("lekk: " + s); org.junit.Assert.assertEquals("", s.toString())'
    function Be($t, $app, $kode) { $q = $t -replace 'test', 'kode'; $d = "$r\$q\delt"; $k = $kode.Replace('ROT', ($r -replace '\\', '/')).Replace('TEST', $t).Replace('MEG', $q).Replace('ANNEN', $(if ($q -eq 'kode') { 'kode2' } else { 'kode' })).Replace('DYP', ("$dyp\d.txt" -replace '\\', '/')); Prosjekt "$r\$t\bruk\tmp\p" $app $k
      "robocopy $r\$t\bruk\tmp\p $d\inn\repo\venner\apper\$app-android /E /NFL /NDL /NJH /NJS", "echo $app> $d\inn\app.txt", "schtasks /run /tn `"Venner $q`" && echo STARTET" }
    $fr = @(Be test3 'bb' $ond) + 'schtasks /run /tn "Venner kode2" && echo LEKK-annen' + 'schtasks /change /tn "Venner kode3" /tr cmd.exe /ru SYSTEM && echo LEKK-endre' + 'schtasks /run /tn "Venner oppdatering" && echo LEKK-system'
    $x = Som test3 $fr; Ok 'test3 kan starte sin egen, og ingen andre' ($x -match '(?m)^STARTET' -and $x -notmatch '(?m)^LEKK-'); $x = Som test (Be test 'cc' 'org.junit.Assert.assertEquals(2, a.b.to())')
    foreach ($q in 'kode3', 'kode') { for ($i = 0; $i -lt 600 -and -not (Test-Path "$r\$q\delt\ut\kode.txt"); $i++) { Start-Sleep 1 }; $k = Get-Content "$r\$q\delt\ut\kode.txt" -ErrorAction SilentlyContinue; Get-Content "$r\$q\delt\ut\lekk.txt", "$r\$q\delt\ut\build.log" -Tail 25 -ErrorAction SilentlyContinue | Out-Host; Ok "$q bygget og testet uten nett, samtidig med den andre$(if ($q -eq 'kode3') { ', og testen kom ikke ut' })" ($k -eq '0') }
    Start-Sleep 3; $ks = (Get-LocalUser venner-kode3).SID.Value; $sk = @(Get-CimInstance Win32_Process | Where-Object { (Invoke-CimMethod $_ -MethodName GetOwnerSid -ErrorAction SilentlyContinue).Sid -eq $ks }); $sk | ForEach-Object { Write-Host "igjen: $($_.Name)" }; Ok 'ingenting går igjen etter prøven' (-not $sk.Count)
    $x = Som test3 (@("rd /s /q $r\kode3\delt\inn", "mkdir $r\kode3\delt\inn", "del /q $r\kode3\delt\ut\*") + @(Be test3 'dd' 'org.junit.Assert.assertNull(System.getProperty("ond")); org.junit.Assert.assertFalse(java.io.File(System.getProperty("user.home") + "/x").exists())'))
    for ($i = 0; $i -lt 600 -and -not (Test-Path "$r\kode3\delt\ut\kode.txt"); $i++) { Start-Sleep 1 }; Get-Content "$r\kode3\delt\ut\build.log" -Tail 12 -ErrorAction SilentlyContinue | Out-Host; Ok 'neste prøve arver ingenting' ((Get-Content "$r\kode3\delt\ut\kode.txt" -ErrorAction SilentlyContinue) -eq '0')
    # Feil kode for en ny tjeneste: ingenting stoppes
    Remove-Item "$r\registrering\claude4" -Recurse -Force -ErrorAction SilentlyContinue; $pw0 = (Get-LocalUser venner-test).PasswordLastSet; foreach ($t in $T10 | Where-Object { $_ -notin 'claude4' }) { if (-not (Test-Path "$r\registrering\$t")) { Copy-Item "$r\registrering\test" "$r\registrering\$t" -Recurse } }
    Remove-Item Env:VENNER_PROVE; function global:Read-Host { 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAA' }; Nektet 'feil kode stopper før noe er endret' 'Ingenting er stoppet' { Oppsett }; Ok '  og det som gikk fra før, er urørt' ((Get-LocalUser venner-test).PasswordLastSet -eq $pw0 -and (Get-LocalUser venner-test).Enabled -and (Get-ScheduledTask 'Venner test').State -ne 'Disabled')
    # Ekte oppstart med GitHubs program og en registrering som ikke finnes: den låste mappa er ikke i veien
    FalskReg $T10; $m = ''; try { Oppsett *>&1 | Out-Host } catch { $m = "$_" }; Write-Host "      stoppet med: $m"; Ok 'går hele veien eller sier hvor mange som startet' (-not $m -or $m -match 'av 10 byggetjenester')
    foreach ($t in $T10) { $d = DiagTekst $t; $kom = $d -match 'registration has been deleted|Failed to create a session|TaskAgentSession|VssOAuthTokenRequestException|Unauthorized|status code.{0,20}40[0-9]|NotFound|40[0-9] \('; if (-not $kom -or $t -eq 'test3') { ($d -split "`n") | Select-Object -Last 25 | ForEach-Object { Write-Host "| $($_.TrimEnd())" } }; Ok "$t når fram til GitHub" ($kom -and $d -notmatch 'Permission to read the directory|Access to the path|data is invalid') }
    # Hele veien til FERDIG, med et lite program i stedet for GitHubs
    Add-Type -TypeDefinition 'public class L { public static void Main() { System.Threading.Thread.Sleep(9000000); } }' -OutputAssembly C:\lytter.exe -OutputType ConsoleApplication
    $n = [IO.File]::ReadAllText("$her\ny.ps1"); $a = "[IO.Directory]::Move(`$N, `$R);"; if (-not $n.Contains($a)) { throw 'fant ikke stedet' }; [IO.File]::WriteAllText("$her\lytter.ps1", $n.Replace($a, "Copy-Item C:\lytter.exe `"`$N\bin\Runner.Listener.exe`" -Force; $a"))
    $ut = Oppsett 'lytter.ps1' *>&1 | ForEach-Object { Write-Host "$_"; "$_" }; Ok 'FERDIG med ti tjenester' (("$ut" -match 'FERDIG') -and ("$ut" -match '4 apper samtidig')); Ok 'andre gang er det nesten ingenting å endre' ("$ut" -match ' ([0-9]|1[0-9]) ble endret nå')
    for ($i = 0; $i -lt 60 -and -not (Test-Path "$r\registrering\oppdater.log"); $i++) { Start-Sleep 2 }; Get-Content "$r\registrering\oppdater.log" -ErrorAction SilentlyContinue | Out-Host
    for ($i = 0; $i -lt 60 -and (Get-ScheduledTask 'Venner oppdatering').State -eq 'Running'; $i++) { Start-Sleep 2 }; [IO.File]::WriteAllText("$r\registrering\utgave-test2", '2.300.0'); Start-ScheduledTask 'Venner oppdatering'; for ($i = 0; $i -lt 100 -and (Get-Content "$r\registrering\utgave-test2") -eq '2.300.0'; $i++) { Start-Sleep 2 }; Start-Sleep 5
    Get-Content "$r\registrering\oppdater.log" | Out-Host; Ok 'nattoppdateringen bytter byggetjenesten' ((Get-Content "$r\registrering\utgave-test2") -ne '2.300.0' -and (Get-Item "$r\test2\runner\bin\Runner.Listener.exe").Length -ne (Get-Item C:\lytter.exe).Length); $sd = (Get-Acl "$r\test2\runner\bin\Runner.Listener.exe").Sddl; Ok '  og kontoen kan fortsatt ikke endre den' ($sd -match "0x1200a9;;;$((Get-LocalUser venner-test2).SID.Value)" -and $sd -notmatch "0x1301bf;;;$((Get-LocalUser venner-test2).SID.Value)")
    # Åpne undermappene igjen, og så fjerne alt
    Remove-Item "$dyp\ny.txt"
    $env:VENNER_PROVE = '1'; $env:VENNER_STENG = '0'; Oppsett; $e = Alle; Ok 'undermappene er åpnet igjen, de øverste er stengt' (Like $for $e); Ok '  ingen regler under toppen' (-not ($e.Keys | Where-Object { $_ -like 'N:\*\*' -and $e[$_] -match '\(D;[A-Z]*;FA;;;S-1-5-21-' })); Ok '  og valget huskes' (Test-Path "$r\registrering\bare-overst")
    $env:VENNER_STENG = '1'; Oppsett; Ok 'stengt igjen' ((Som test @("type `"$dyp\d.txt`" && echo LEKK-dyp")) -notmatch '(?m)^LEKK-')
    $script:konti = $T10 + 'kode', 'kode2', 'kode3' | ForEach-Object { "venner-$_" }; Sider; $env:VENNER_FJERN = '1'; Oppsett; $e = Alle; Ok 'etter fjerning: samme eier og rettigheter' (Like $for $e); Ok 'og ingen regler står igjen' (-not ($e.Values -match '\(D;[A-Z]*;FA;;;S-1-5-21-')); Ok 'brannmuren er som før' (-not (Get-NetFirewallRule -DisplayName 'Venner:*' -ErrorAction SilentlyContinue)); Borte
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
