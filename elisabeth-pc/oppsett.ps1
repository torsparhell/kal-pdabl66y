# Setter opp denne Windows-PC-en som byggemaskin for Elisabeths apper (22.12.2026). Kjøres én gang, i PowerShell som administrator:
#   irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/elisabeth-pc/oppsett.ps1 | iex
# (Samme fil ligger i elisabeth-apper/pc/oppsett.ps1. Den er åpen fordi PC-en ellers måtte logge inn for å hente den. Ingen nøkler her.)
#
# Alt havner i én mappe på N: (eller F:), også verktøy, mellomlager og midlertidige filer. Byggetjenesten til Brev røres ikke.
# Kjører som Windows' innebygde «Local Service»: ingen passord, og den når ikke Tors egne filer. Lav prioritet, så spill ikke hakker.
# Kan kjøres på nytt når som helst (reparerer). Flytte til en annen disk: $env:ELISABETH_ROT='F:\elisabeth-bygg' først, og kjør igjen.
# Fjerne: $env:ELISABETH_FJERN='1' først.
& {
  $ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $Oppgave = 'Elisabeth bygg'; $Repo = 'https://github.com/torsparhell/elisabeth-apper'; $Prove = [bool]$env:ELISABETH_PROVE
  $Runner = '2.339.1'; $Git = '2.56.1.2'; $GitMerke = 'v2.56.1.windows.2'; $Gh = '2.108.0'; $Jq = '1.8.2'; $AndroidVerktoy = '13114758'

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
  $Rot = $env:ELISABETH_ROT
  if (-not $Rot) {
    $gml = Get-ScheduledTask -TaskName $Oppgave -ErrorAction SilentlyContinue
    if ($gml) { $Rot = Split-Path $gml.Actions[0].WorkingDirectory }
  }
  if (-not $Rot) {
    foreach ($b in 'N', 'F') {
      $d = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='${b}:'"
      if ($d -and $d.DriveType -eq 3 -and $d.FileSystem -eq 'NTFS' -and $d.FreeSpace -gt 40GB) { $Rot = "${b}:\elisabeth-bygg"; break }
      Skriv "${b}: passer ikke (finnes ikke, er en nettverksdisk eller har for lite plass)."
    }
  }
  if (-not $Rot) { throw 'Verken N: eller F: passer. Ingenting er installert.' }

  if (Get-ScheduledTask -TaskName $Oppgave -ErrorAction SilentlyContinue) {
    Stop-ScheduledTask -TaskName $Oppgave
    # Bare prosesser som kjører fra vår egen mappe
    Get-CimInstance Win32_Process | Where-Object { $_.ExecutablePath -like "$Rot\*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  }
  if ($env:ELISABETH_FJERN) {
    Unregister-ScheduledTask -TaskName $Oppgave -Confirm:$false -ErrorAction SilentlyContinue
    Skriv "Byggetjenesten er slått av. Mappa $Rot kan slettes."; return
  }

  Skriv "Alt legges i $Rot. Skriptet godtar Googles lisens for Android SDK. Tar ca. 5–15 minutter."
  foreach ($m in '', '\tmp', '\verktoy', '\lager\gradle', '\lager\npm', '\lager\hjem', '\runner') { New-Item -ItemType Directory -Force "$Rot$m" | Out-Null }
  # Bare administratorer, Windows og Local Service (S-1-5-19) kommer inn i mappa
  Kjor icacls @($Rot, '/inheritance:r', '/grant:r', '*S-1-5-32-544:(OI)(CI)F', '*S-1-5-18:(OI)(CI)F', '*S-1-5-19:(OI)(CI)M', '/Q')
  $V = "$Rot\verktoy"

  if (-not (Test-Path "$V\git\bin\bash.exe")) {
    Skriv 'Git'; $f = HentGithub 'git-for-windows/git' $GitMerke "PortableGit-$Git-64-bit.7z.exe"
    $p = Start-Process $f -ArgumentList "-o`"$V\git`"", '-y' -Wait -PassThru; if ($p.ExitCode -ne 0) { throw "Git lot seg ikke pakke ut ($($p.ExitCode))" }
    Remove-Item $f -Force
  }
  Kjor "$V\git\cmd\git.exe" @('config', '--system', 'core.longpaths', 'true')
  if (-not (Test-Path "$V\bin\jq.exe")) { Skriv 'jq'; New-Item -ItemType Directory -Force "$V\bin" | Out-Null; Move-Item (HentGithub 'jqlang/jq' "jq-$Jq" 'jq-windows-amd64.exe') "$V\bin\jq.exe" -Force }
  if (-not (Test-Path "$V\gh\bin\gh.exe")) { Skriv 'GitHub CLI'; PakkUt (HentGithub 'cli/cli' "v$Gh" "gh_${Gh}_windows_amd64.zip") "$V\gh" }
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

  # --- Mellomlager og prioritet: halvparten av kjernene, og filer i lager\, aldri på C:
  $R = "$Rot\runner"; $s = { param($p) $p -replace '\\', '/' }
  $kjerner = [Math]::Max(2, [int][Math]::Floor([Environment]::ProcessorCount / 2))
  [IO.File]::WriteAllText("$Rot\lager\gradle\gradle.properties", "org.gradle.workers.max=$kjerner`norg.gradle.priority=low`n")
  if (-not (Test-Path "$R\config.cmd")) {
    Skriv 'Byggetjenesten'; $z = HentGithub 'actions/runner' "v$Runner" "actions-runner-win-x64-$Runner.zip"; PakkUt $z $R
  }
  $env_ = [ordered]@{
    ELISABETH_BYGG = '1'; ANDROID_HOME = "$V\android"; ANDROID_SDK_ROOT = "$V\android"; ANDROID_USER_HOME = "$Rot\lager\hjem\.android"; JAVA_HOME = "$V\jdk"
    GRADLE_USER_HOME = "$Rot\lager\gradle"; npm_config_cache = "$Rot\lager\npm"; TEMP = "$Rot\tmp"; TMP = "$Rot\tmp"; HOME = (& $s "$Rot\lager\hjem"); USERPROFILE = "$Rot\lager\hjem"
    APPDATA = "$Rot\lager\hjem"; LOCALAPPDATA = "$Rot\lager\hjem"; JAVA_TOOL_OPTIONS = "-Duser.home=$(& $s "$Rot\lager\hjem")"; PYTHONUTF8 = '1'
  }
  [IO.File]::WriteAllText("$R\.env", (($env_.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join "`n") + "`n")
  $sti = @("$V\git\bin", "$V\git\cmd", "$V\bin", "$V\gh\bin", "$V\node", "$V\python\tools", "$V\jdk\bin", "$V\android\platform-tools", "$env:windir\system32", $env:windir, "$env:windir\System32\WindowsPowerShell\v1.0") -join ';'
  [IO.File]::WriteAllText("$R\.path", $sti)
  # Det tjenesten starter. run.cmd oppdaterer seg selv og starter på nytt av seg selv.
  $start = "@echo off`r`n" + (($env_.GetEnumerator() | ForEach-Object { "set `"$($_.Key)=$($_.Value)`"" }) -join "`r`n") + "`r`nset `"PATH=$sti`"`r`ncd /d `"$R`"`r`ncall run.cmd`r`n"
  [IO.File]::WriteAllText("$Rot\start.cmd", $start)

  if (-not $Prove -and -not (Test-Path "$R\.runner")) {
    Start-Process "$Repo/settings/actions/runners/new"
    Write-Host ''
    Skriv 'Nettsiden som åpnet seg, viser en linje under «Configure» som slutter med --token og en kode på rundt 29 tegn.'
    $kode = (Read-Host 'Lim inn koden (eller hele linja) her og trykk Enter').Trim() -replace '.*--token\s+', ''
    Push-Location $R
    try { & "$R\config.cmd" --unattended --url $Repo --token $kode --name "$env:COMPUTERNAME-elisabeth" --labels elisabeth-bygg --work _work --replace | Out-Host; if ($LASTEXITCODE -ne 0) { throw 'Registreringen feilet. Last nettsiden på nytt, kopier den nye koden og kjør linja en gang til – resten er alt på plass.' } }
    finally { Pop-Location }
  }

  $kommando = if ($Prove) { "/c `"`"$Rot\prove.cmd`" > `"$Rot\prove.log`" 2>&1`"" } else { "/c `"$Rot\start.cmd`"" }
  $a = New-ScheduledTaskAction -Execute "$env:windir\System32\cmd.exe" -Argument $kommando -WorkingDirectory $R
  $hvem = New-ScheduledTaskPrincipal -UserId 'S-1-5-19' -LogonType ServiceAccount -RunLevel Limited
  $valg = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -RestartCount 99 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -Priority 7
  Register-ScheduledTask -TaskName $Oppgave -Action $a -Principal $hvem -Settings $valg -Trigger (New-ScheduledTaskTrigger -AtStartup) -Force | Out-Null
  if ($Prove) { Skriv "Klar til prøve i $Rot"; return }
  Start-ScheduledTask -TaskName $Oppgave
  for ($i = 0; $i -lt 30; $i++) {
    Start-Sleep 2
    if (Get-CimInstance Win32_Process -Filter "Name='Runner.Listener.exe'" | Where-Object { $_.ExecutablePath -like "$R\*" }) { Write-Host "`nFERDIG. Byggetjenesten kjører og starter av seg selv sammen med PC-en." -ForegroundColor Green; return }
  }
  throw "Byggetjenesten startet ikke. Se nyeste fil i $R\_diag"
}
