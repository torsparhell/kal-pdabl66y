# Setter opp denne Windows-PC-en som byggemaskin for venneappene (23.12.2026). Kjøres én gang, i PowerShell som administrator:
#   irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/venner-pc/oppsett.ps1 | iex
# (Samme fil som pc/oppsett.ps1 i venneapper. Den er åpen fordi PC-en ellers måtte logge inn for å hente den. Ingen nøkler her.)
#
# To byggetjenester på hver sin Windows-konto, så koden som testes, aldri når innloggingen til Claude:
#   venner-claude  Windows' innebygde «Local Service». Claude, kontroll og pakking. Kjører aldri koden til appene.
#   venner-test    en egen konto uten rettigheter og uten passord noen kjenner. Kjører testene, uten nøkler.
# Ingen av dem er administrator, og ingen av dem når brukermappa til Tor. Mappene tømmes før og etter hver jobb (tom.ps1).
# Alt havner i én mappe på N: (eller F:). Andre byggetjenester på PC-en røres ikke. Lav prioritet, så spill ikke hakker.
# Kan kjøres på nytt når som helst (reparerer). Annen disk: $env:VENNER_ROT='F:\venner-bygg' først. Fjerne: $env:VENNER_FJERN='1' først.
& {
  $ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $Repo = 'https://github.com/torsparhell/venneapper'; $Prove = [bool]$env:VENNER_PROVE; $TestKonto = 'venner-test'; $Tjenester = 'claude', 'test'
  $Runner = '2.339.1'; $Git = '2.56.1.2'; $GitMerke = 'v2.56.1.windows.2'; $Jq = '1.8.2'; $AndroidVerktoy = '13114758'; $Gradle = '8.14.3'

  function Skriv($t) { Write-Host $t -ForegroundColor Cyan }
  function Kjor($fil, [string[]]$arg) {  # kjører et program og stopper hvis det feiler
    $gml = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    & $fil @arg 2>&1 | ForEach-Object { "$_" } | Out-File "$Rot\oppsett.log" -Append -Encoding utf8
    $k = $LASTEXITCODE; $ErrorActionPreference = $gml
    if ($k -ne 0) { Get-Content "$Rot\oppsett.log" -Tail 15 | Out-Host; throw "$fil feilet (kode $k). Se $Rot\oppsett.log" }
  }
  function Hent($url, $sha) {
    $f = "$Rot\tmp\" + ($url -split '/')[-1]
    for ($i = 1; ; $i++) { try { Invoke-WebRequest $url -OutFile $f -UseBasicParsing; break } catch { if ($i -ge 4) { throw "Fikk ikke lastet ned $url : $_" }; Start-Sleep 5 } }
    if ($sha -and (Get-FileHash $f -Algorithm SHA256).Hash -ne $sha.ToUpper()) { throw "Feil kontrollsum for $url" }
    $f
  }
  function HentGithub($eier, $merke, $navn) {  # kontrollsummen kommer fra GitHub når den er til å få tak i
    $sha = $null
    try {
      $h = @{}; if ($env:GH_TOKEN) { $h.Authorization = "Bearer $env:GH_TOKEN" }
      $a = (Invoke-RestMethod "https://api.github.com/repos/$eier/releases/tags/$merke" -Headers $h).assets | Where-Object name -eq $navn
      if ($a.digest -like 'sha256:*') { $sha = $a.digest.Substring(7) }
    } catch { }
    Hent "https://github.com/$eier/releases/download/$merke/$navn" $sha
  }
  function PakkUt($zip, $til) {  # innholdet i zip-ens ene toppmappe (eller alt) legges i $til
    $t = "$Rot\tmp\pakk"; if (Test-Path $t) { Remove-Item $t -Recurse -Force }
    Add-Type -AssemblyName System.IO.Compression.FileSystem; [IO.Compression.ZipFile]::ExtractToDirectory($zip, $t)
    $inn = @(Get-ChildItem $t -Force); $fra = if ($inn.Count -eq 1 -and $inn[0].PSIsContainer) { $inn[0].FullName } else { $t }
    if (Test-Path $til) { Remove-Item $til -Recurse -Force }
    Move-Item $fra $til; if (Test-Path $t) { Remove-Item $t -Recurse -Force }; Remove-Item $zip -Force
  }

  if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')) {
    throw 'Åpne PowerShell med «Run as administrator» og lim inn linja på nytt.'
  }
  # --- Disken: N:, ellers F:. Må være en fast NTFS-disk i PC-en (nettverksdisker ser ikke tjenesten) med minst 40 GB ledig.
  $Rot = $env:VENNER_ROT
  if (-not $Rot) {
    $gml = Get-ScheduledTask -TaskName 'Venner claude' -ErrorAction SilentlyContinue
    if ($gml) { $Rot = Split-Path (Split-Path $gml.Actions[0].WorkingDirectory) }
  }
  if (-not $Rot) {
    foreach ($b in 'N', 'F') {
      $d = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='${b}:'"
      if ($d -and $d.DriveType -eq 3 -and $d.FileSystem -eq 'NTFS' -and $d.FreeSpace -gt 40GB) { $Rot = "${b}:\venner-bygg"; break }
      Skriv "${b}: passer ikke (finnes ikke, er en nettverksdisk eller har for lite plass)."
    }
  }
  if (-not $Rot) { throw 'Verken N: eller F: passer. Ingenting er installert.' }

  foreach ($t in $Tjenester) { Get-ScheduledTask -TaskName "Venner $t" -ErrorAction SilentlyContinue | Stop-ScheduledTask }
  # Bare prosesser som kjører fra vår egen mappe
  Get-CimInstance Win32_Process | Where-Object { $_.ExecutablePath -like "$Rot\*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  if ($env:VENNER_FJERN) {
    foreach ($t in $Tjenester) { Unregister-ScheduledTask -TaskName "Venner $t" -Confirm:$false -ErrorAction SilentlyContinue }
    Remove-LocalUser $TestKonto -ErrorAction SilentlyContinue
    Skriv "Byggetjenestene er slått av og kontoen $TestKonto er fjernet. Mappa $Rot kan slettes."; return
  }

  Skriv "Alt legges i $Rot. Skriptet godtar Googles lisens for Android SDK. Tar ca. 5–15 minutter."
  foreach ($m in '', '\tmp', '\verktoy', '\lager\grunnlag', '\claude\bruk', '\claude\runner', '\test\bruk', '\test\runner') { New-Item -ItemType Directory -Force "$Rot$m" | Out-Null }
  # --- Kontoen testene kjører som: nytt tilfeldig passord hver gang skriptet kjøres. Det vises aldri, og bare Windows' oppgaveplanlegger har det
  $tegn = [char[]](48..57 + 65..90 + 97..122); $rng = [Security.Cryptography.RandomNumberGenerator]::Create(); $byte = New-Object byte[] 40; $rng.GetBytes($byte)
  $pwT = (-join ($byte | ForEach-Object { $tegn[$_ % $tegn.Length] })) + 'aA1!'; $pw = ConvertTo-SecureString $pwT -AsPlainText -Force
  if (Get-LocalUser $TestKonto -ErrorAction SilentlyContinue) { Set-LocalUser $TestKonto -Password $pw } else { New-LocalUser $TestKonto -Password $pw -PasswordNeverExpires -UserMayNotChangePassword -Description 'Tester venneappene. Ingen rettigheter.' | Out-Null }
  $TestSid = (Get-LocalUser $TestKonto).SID.Value
  # Retten til å kjøre planlagte oppgaver kommer av denne innebygde gruppa (Performance Log Users). Kontoen kan ikke logge inn på skjermen.
  if (-not (Get-LocalGroupMember -SID 'S-1-5-32-559' -ErrorAction SilentlyContinue | Where-Object { $_.SID.Value -eq $TestSid })) { Add-LocalGroupMember -SID 'S-1-5-32-559' -Member $TestKonto }
  # Hvem som når hva: verktøyene kan ingen av tjenestene endre, lageret fylles bare av «claude», og de ser aldri mappene til hverandre
  $adm = '*S-1-5-32-544:(OI)(CI)F', '*S-1-5-18:(OI)(CI)F'; $ls = '*S-1-5-19'; $te = "*$TestSid"
  Kjor icacls (@($Rot, '/inheritance:r', '/grant:r') + $adm + @("${ls}:(RX)", "${te}:(RX)", '/Q'))
  Kjor icacls (@("$Rot\tmp", '/inheritance:r', '/grant:r') + $adm + @('/Q'))
  Kjor icacls (@("$Rot\verktoy", '/inheritance:r', '/grant:r') + $adm + @("${ls}:(OI)(CI)RX", "${te}:(OI)(CI)RX", '/Q'))
  Kjor icacls (@("$Rot\lager", '/inheritance:r', '/grant:r') + $adm + @("${ls}:(OI)(CI)M", "${te}:(OI)(CI)RX", '/Q'))
  Kjor icacls (@("$Rot\claude", '/inheritance:r', '/grant:r') + $adm + @("${ls}:(OI)(CI)M", '/Q'))
  Kjor icacls (@("$Rot\test", '/inheritance:r', '/grant:r') + $adm + @("${te}:(OI)(CI)M", '/Q'))
  $V = "$Rot\verktoy"

  if (-not (Test-Path "$V\git\bin\bash.exe")) {
    Skriv 'Git'; $f = HentGithub 'git-for-windows/git' $GitMerke "PortableGit-$Git-64-bit.7z.exe"
    $p = Start-Process $f -ArgumentList "-o`"$V\git`"", '-y' -Wait -PassThru; if ($p.ExitCode -ne 0) { throw "Git lot seg ikke pakke ut ($($p.ExitCode))" }
    Remove-Item $f -Force
  }
  Kjor "$V\git\cmd\git.exe" @('config', '--system', 'core.longpaths', 'true')
  if (-not (Test-Path "$V\bin\jq.exe")) { Skriv 'jq'; New-Item -ItemType Directory -Force "$V\bin" | Out-Null; Move-Item (HentGithub 'jqlang/jq' "jq-$Jq" 'jq-windows-amd64.exe') "$V\bin\jq.exe" -Force }
  if (-not (Test-Path "$V\node\node.exe")) {
    Skriv 'Node'; $n = (Invoke-RestMethod 'https://nodejs.org/dist/index.json' | Where-Object { $_.version -like 'v22.*' })[0].version
    $sum = ((Invoke-WebRequest "https://nodejs.org/dist/$n/SHASUMS256.txt" -UseBasicParsing).Content -split "`n" | Where-Object { $_ -like "*node-$n-win-x64.zip" }) -split '\s+'
    PakkUt (Hent "https://nodejs.org/dist/$n/node-$n-win-x64.zip" $sum[0]) "$V\node"
  }
  if (-not (Test-Path "$V\python\tools\python3.exe")) {
    Skriv 'Python'; $n = (Invoke-RestMethod 'https://api.nuget.org/v3-flatcontainer/python/index.json').versions | Where-Object { $_ -match '^3\.13\.\d+$' } | Select-Object -Last 1
    PakkUt (Hent "https://api.nuget.org/v3-flatcontainer/python/$n/python.$n.nupkg" $null) "$V\python"
    Copy-Item "$V\python\tools\python.exe" "$V\python\tools\python3.exe"
  }
  if (-not (Test-Path "$V\jdk\bin\java.exe")) {
    Skriv 'Java 17'; $j = (Invoke-RestMethod 'https://api.adoptium.net/v3/assets/latest/17/hotspot?os=windows&architecture=x64&image_type=jdk')[0].binary.package
    PakkUt (Hent $j.link $j.checksum) "$V\jdk"
  }
  $env:JAVA_HOME = "$V\jdk"
  if (-not (Test-Path "$V\android\platforms\android-36")) {
    Skriv 'Android SDK'
    if (-not (Test-Path "$V\android\cmdline-tools\latest\bin\sdkmanager.bat")) {
      $z = Hent "https://dl.google.com/android/repository/commandlinetools-win-${AndroidVerktoy}_latest.zip" $null
      New-Item -ItemType Directory -Force "$V\android\cmdline-tools" | Out-Null; PakkUt $z "$V\android\cmdline-tools\latest"
    }
    $sdk = "$V\android\cmdline-tools\latest\bin\sdkmanager.bat"
    [IO.File]::WriteAllText("$Rot\tmp\ja.txt", "y`r`n" * 60)  # svarene på lisensspørsmålene
    # Egen .cmd-fil: PowerShell og cmd ødelegger ellers semikolon og anførselstegn på hver sin måte
    [IO.File]::WriteAllText("$Rot\tmp\sdk.cmd", "@call `"$sdk`" --licenses < `"$Rot\tmp\ja.txt`"`r`n@call `"$sdk`" platform-tools `"platforms;android-36`" `"build-tools;35.0.0`" < `"$Rot\tmp\ja.txt`"`r`n")
    Kjor "$Rot\tmp\sdk.cmd" @()
    if (-not (Test-Path "$V\android\platforms\android-36") -or -not (Test-Path "$V\android\licenses\android-sdk-license")) { Get-Content "$Rot\oppsett.log" -Tail 15 | Out-Host; throw "Android SDK ble ikke lagt inn. Se $Rot\oppsett.log" }
  }

  if (-not (Test-Path "$V\gradle\bin\gradle.bat")) {
    Skriv 'Gradle'; $sum = (Invoke-RestMethod "https://services.gradle.org/distributions/gradle-$Gradle-bin.zip.sha256").Trim()
    PakkUt (Hent "https://services.gradle.org/distributions/gradle-$Gradle-bin.zip" $sum) "$V\gradle"
  }

  # Filene ble flyttet hit fra tmp og har rettighetene derfra. Nå arver de rettighetene til verktoy: tjenestene kan lese og kjøre, ikke endre.
  Kjor icacls @("$V\*", '/reset', '/T', '/C', '/Q')

  # --- Tømmes før og etter hver jobb, så ett bygg aldri ser et annet. Før jobben legges de nedlastede bibliotekene inn på nytt fra lageret.
  [IO.File]::WriteAllText("$V\tom.ps1", @'
$ErrorActionPreference = 'Continue'; $b = $env:VENNER_BRUK; $f = "$env:VENNER_LAGER\grunnlag"
if (-not $b -or -not (Test-Path $b)) { Write-Host 'Fant ikke bruksmappa'; exit 1 }
$v = Split-Path $PSCommandPath
Get-CimInstance Win32_Process | Where-Object { $_.ExecutablePath -like "$v\*" -and $_.Name -in 'java.exe', 'node.exe', 'python3.exe', 'python.exe' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
function Tom($m) { if ($m -and (Test-Path -LiteralPath $m)) { Get-ChildItem -LiteralPath $m -Force | ForEach-Object { if ($_.PSIsContainer) { cmd /c rd /s /q "\\?\$($_.FullName)" 2>$null } else { cmd /c del /f /q /a "\\?\$($_.FullName)" 2>$null } } } }
Tom $env:GITHUB_WORKSPACE
foreach ($m in 'gradle', 'hjem') { Tom "$b\$m" }; Tom "$b\tmp"
$igjen = @(Get-ChildItem "$b\gradle", "$b\hjem" -Force -ErrorAction SilentlyContinue) + @(if ($env:GITHUB_WORKSPACE) { Get-ChildItem -LiteralPath $env:GITHUB_WORKSPACE -Force -ErrorAction SilentlyContinue })
if ($igjen.Count) { Write-Host "Fikk ikke tømt mappene: $($igjen.Count) igjen"; exit 1 }
foreach ($m in 'gradle', 'hjem', 'tmp') { New-Item -ItemType Directory -Force "$b\$m" | Out-Null }
if ($env:VENNER_TOM -ne 'etter' -and $PSCommandPath -notlike '*etter*') { foreach ($m in 'gradle', 'hjem') { if (Test-Path "$f\$m") { robocopy "$f\$m" "$b\$m" /E /MT:16 /NFL /NDL /NJH /NJS /NP | Out-Null } } }
[IO.File]::WriteAllText("$b\gradle\gradle.properties", "org.gradle.workers.max=$env:VENNER_KJERNER`norg.gradle.priority=low`n")
Write-Host "Mappene er tømt."; exit 0
'@, (New-Object Text.UTF8Encoding $true))
  Copy-Item "$V\tom.ps1" "$V\tom-etter.ps1" -Force

  $s = { param($p) $p -replace '\\', '/' }; $kjerner = [Math]::Max(2, [int][Math]::Floor([Environment]::ProcessorCount / 2))
  $sti = @("$V\git\bin", "$V\git\cmd", "$V\git\usr\bin", "$V\bin", "$V\node", "$V\python\tools", "$V\jdk\bin", "$V\gradle\bin", "$env:windir\system32", $env:windir, "$env:windir\System32\WindowsPowerShell\v1.0") -join ';'
  foreach ($t in $Tjenester) {
    $R = "$Rot\$t\runner"; $B = "$Rot\$t\bruk"
    if (-not (Test-Path "$R\config.cmd")) {
      Skriv "Byggetjenesten venner-$t"; PakkUt (HentGithub 'actions/runner' "v$Runner" "actions-runner-win-x64-$Runner.zip") $R
    }
    Kjor icacls @($R, '/reset', '/T', '/C', '/Q') # rettighetene arves fra mappa over, ikke fra tmp. Hver gang, så et avbrutt oppsett repareres
    $env_ = [ordered]@{
      VENNER_PC = $t; VENNER_BRUK = $B; VENNER_LAGER = "$Rot\lager"; VENNER_KJERNER = "$kjerner"; ANDROID_HOME = "$V\android"; ANDROID_SDK_ROOT = "$V\android"; ANDROID_USER_HOME = "$B\hjem\.android"; JAVA_HOME = "$V\jdk"
      GRADLE_USER_HOME = "$B\gradle"; npm_config_cache = "$B\tmp\npm"; TEMP = "$B\tmp"; TMP = "$B\tmp"; HOME = (& $s "$B\hjem"); USERPROFILE = "$B\hjem"
      APPDATA = "$B\hjem"; LOCALAPPDATA = "$B\hjem"; JAVA_TOOL_OPTIONS = "-Duser.home=$(& $s "$B\hjem")"; PYTHONUTF8 = '1'
      PSExecutionPolicyPreference = 'Bypass' # vanlig Windows nekter ellers å kjøre skript, også tømmingen av mappene
      ACTIONS_RUNNER_HOOK_JOB_STARTED = "$V\tom.ps1"; ACTIONS_RUNNER_HOOK_JOB_COMPLETED = "$V\tom-etter.ps1"
    }
    foreach ($m in 'gradle', 'hjem', 'tmp') { New-Item -ItemType Directory -Force "$B\$m" | Out-Null }
    [IO.File]::WriteAllText("$R\.env", (($env_.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join "`n") + "`n")
    [IO.File]::WriteAllText("$R\.path", $sti)
    # Det tjenesten starter. run.cmd oppdaterer seg selv og starter på nytt av seg selv.
    $start = "@echo off`r`nchcp 65001 >nul`r`n" + (($env_.GetEnumerator() | ForEach-Object { "set `"$($_.Key)=$($_.Value)`"" }) -join "`r`n") + "`r`nset `"PATH=$sti`"`r`ncd /d `"$R`"`r`ncall run.cmd`r`n"
    [IO.File]::WriteAllText("$Rot\$t\start.cmd", $start, (New-Object Text.UTF8Encoding $false))
  }

  if (-not $Prove) {
    $mangler = @($Tjenester | Where-Object { -not (Test-Path "$Rot\$_\runner\.runner") })
    if ($mangler.Count) {
      Start-Process "$Repo/settings/actions/runners/new"
      Write-Host ''
      Skriv 'Alt er installert. Én ting igjen: nettsiden som åpnet seg, viser en linje under «Configure» som slutter med --token og en kode på rundt 29 tegn.'
      $kode = (Read-Host 'Lim inn koden (eller hele linja) her og trykk Enter').Trim() -replace '.*--token\s+', ''
      foreach ($t in $mangler) {
        Push-Location "$Rot\$t\runner"
        try { & .\config.cmd --unattended --url $Repo --token $kode --name "$env:COMPUTERNAME-venner-$t" --labels "venner-$t" --work _work --replace | Out-Host; if ($LASTEXITCODE -ne 0) { throw 'Registreringen feilet. Last nettsiden på nytt, kopier den nye koden og kjør linja en gang til – resten er alt på plass.' } }
        finally { Pop-Location }
      }
    }
  }

  foreach ($t in $Tjenester) {
    $R = "$Rot\$t\runner"; $kommando = if ($Prove) { "/c `"`"$Rot\$t\prove.cmd`" > `"$Rot\$t\prove.log`" 2>&1`"" } else { "/c `"$Rot\$t\start.cmd`"" }
    $a = New-ScheduledTaskAction -Execute "$env:windir\System32\cmd.exe" -Argument $kommando -WorkingDirectory $R
    $hvem = if ($t -eq 'claude') { @{ Principal = New-ScheduledTaskPrincipal -UserId 'S-1-5-19' -LogonType ServiceAccount -RunLevel Limited } } else { @{ User = "$env:COMPUTERNAME\$TestKonto"; Password = $pwT; RunLevel = 'Limited' } }
    $valg = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -RestartCount 99 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -Priority 7
    Register-ScheduledTask -TaskName "Venner $t" -Action $a @hvem -Settings $valg -Trigger (New-ScheduledTaskTrigger -AtStartup) -Force | Out-Null
  }
  if ($Prove) { Skriv "Klar til prøve i $Rot"; return }
  foreach ($t in $Tjenester) { Start-ScheduledTask -TaskName "Venner $t" }
  for ($i = 0; $i -lt 30; $i++) {
    Start-Sleep 2
    $oppe = @($Tjenester | Where-Object { $m = "$Rot\$_\runner\*"; Get-CimInstance Win32_Process -Filter "Name='Runner.Listener.exe'" | Where-Object { $_.ExecutablePath -like $m } })
    if ($oppe.Count -eq 2) { Write-Host "`nFERDIG. Begge byggetjenestene kjører og starter av seg selv sammen med PC-en." -ForegroundColor Green; return }
  }
  throw "Bare $($oppe.Count) av 2 byggetjenester startet. Se nyeste fil i $Rot\claude\runner\_diag og $Rot\test\runner\_diag"
}
