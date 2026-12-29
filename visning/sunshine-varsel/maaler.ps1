# Måler skjermkort og minne for tjeneste.mjs. Går som én varig prosess:
# får en linje inn på stdin, svarer med én JSON-linje, og slutter når stdin lukkes.
# Med -Rydd stopper den bare språkmotorer som ble hengende igjen under -Program, og slutter.
param([string]$Program = (Join-Path $PSScriptRoot 'program'), [switch]$Rydd)
$ErrorActionPreference = 'Stop'
$egen = [IO.Path]::GetFullPath($Program).TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
$motorer = 'llama-server', 'whisper-server'
function Egne {
  @(Get-CimInstance Win32_Process -Filter "Name='llama-server.exe' OR Name='whisper-server.exe'" | Where-Object { $_.ExecutablePath -and $_.ExecutablePath.StartsWith($egen, [StringComparison]::OrdinalIgnoreCase) })
}
if ($Rydd) {
  Egne | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  exit 0
}
$utf8 = New-Object Text.UTF8Encoding $false
$inn = New-Object IO.StreamReader ([Console]::OpenStandardInput()), $utf8
$ut = New-Object IO.StreamWriter ([Console]::OpenStandardOutput()), $utf8
$ut.AutoFlush = $true
$windows = 'dwm','explorer','csrss','svchost','System','MsMpEng','Memory Compression','ShellExperienceHost','StartMenuExperienceHost','SearchHost','SearchApp','SearchIndexer','TextInputHost','ApplicationFrameHost','SystemSettings','sihost','taskhostw','RuntimeBroker','lsass','services','winlogon','wininit','Registry','fontdrvhost','LockApp','ctfmon','spoolsv','WmiPrvSE','dllhost','conhost','Idle','smss','audiodg'
$visnavn = @{}
function Navn($p) {
  $n = $p.ProcessName
  if (-not $visnavn.ContainsKey($n)) {
    $v = $n; $t = 'annet'
    if ($windows -contains $n) { $v = 'Windows'; $t = 'windows' }
    elseif ($n -like 'HD-*' -or $n -like 'Bstk*' -or $n -like 'BlueStacks*') { $v = 'BlueStacks'; $t = 'bluestacks' }
    elseif ($n -like 'vmmem*') { $v = 'Virtuell maskin' }
    else { try { if ($p.Description) { $v = $p.Description } } catch { } }
    $visnavn[$n] = @{ navn = $v; type = $t }
  }
  return $visnavn[$n]
}
$kjent = @{}
# Starttid og exe-sti slås opp én gang per prosess. Tomt betyr at vi ikke har lov til å se det.
function Detalj($p) {
  $k = [string]$p.Id
  if (-not $kjent.ContainsKey($k) -or $kjent[$k].navn -ne $p.ProcessName) {
    $s = $null; $f = $null
    try { $s = $p.StartTime.ToUniversalTime().Ticks.ToString() } catch { }
    try { $f = $p.Path } catch { }
    $kjent[$k] = @{ pid = $p.Id; navn = $p.ProcessName; start = $s; sti = $f; okt = $p.SessionId }
  }
  return $kjent[$k]
}
# Vibepollo har bilde- og kontrollporten (UDP) åpne bare mens minst én er koblet til. Samme prøve som musaks. $null = vet ikke
function Strom {
  try {
    $p = @([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveUdpListeners() | ForEach-Object { $_.Port })
    return (($p -contains 47998) -and ($p -contains 47999))
  } catch { return $null }
}
function Maal {
  $egne = @{}; $motor = @{}
  foreach ($e in Egne) {
    $alias = $null
    if ($e.CommandLine -match '--alias\s+"?([A-Za-z0-9._-]+)') { $alias = $Matches[1] }
    $egne[[string]$e.ProcessId] = $true
    $motor[[string]$e.ProcessId] = @{ navn = ($e.Name -replace '\.exe$', ''); alias = $alias; gpu = [double]0; delt = [double]0; ws = [double]0 }
  }
  $prog = @{}; $hvem = @{}
  foreach ($p in Get-Process) {
    $id = [string]$p.Id
    if ($egne.ContainsKey($id)) { $motor[$id].ws = [double]$p.WorkingSet64; continue }
    $i = Navn $p; $k = $i.navn; $hvem[$id] = $k
    if (-not $prog.ContainsKey($k)) { $prog[$k] = @{ type = $i.type; navn = $k; gpu = [double]0; ram = [double]0; prosesser = (New-Object Collections.ArrayList) } }
    $prog[$k].ram += [double]$p.WorkingSet64
    if ($i.type -ne 'windows') { [void]$prog[$k].prosesser.Add((Detalj $p)) }
  }
  foreach ($k in @($kjent.Keys)) { if (-not $hvem.ContainsKey($k)) { $kjent.Remove($k) } }
  foreach ($r in Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUProcessMemory) {
    if ($r.Name -match '^pid_(\d+)_') {
      $id = $Matches[1]
      if ($motor.ContainsKey($id)) { $motor[$id].gpu += [double]$r.DedicatedUsage; $motor[$id].delt += [double]$r.SharedUsage }
      elseif ($hvem.ContainsKey($id)) { $prog[$hvem[$id]].gpu += [double]$r.DedicatedUsage }
    }
  }
  $os = Get-CimInstance Win32_OperatingSystem
  $smi = ([string]@(& nvidia-smi.exe --query-gpu=memory.used,memory.total,utilization.gpu --format=csv,noheader,nounits)[0]) -split ','
  # Windows sin egen teller for dwm viser feil. Tjenesten regner Windows som det som er igjen etter de andre.
  if ($prog.ContainsKey('Windows')) { $prog['Windows'].gpu = [double]0 }
  $liste = @($prog.Values | Where-Object { $_.gpu -gt 1MB -or $_.ram -gt 20MB })
  $last = $null; try { $last = [double]$smi[2] } catch { }
  $d = @{ strom = (Strom); vLast = $last; vBrukt = [double]$smi[0] * 1MB; vTotalt = [double]$smi[1] * 1MB; rTotalt = [double]$os.TotalVisibleMemorySize * 1KB; rLedig = [double]$os.FreePhysicalMemory * 1KB; programmer = $liste; motor = @($motor.Values) }
  return (ConvertTo-Json $d -Depth 6 -Compress)
}
while ($null -ne ($linje = $inn.ReadLine())) {
  try { if ($linje -eq 'p') { $svar = ConvertTo-Json @{ strom = (Strom) } -Compress } else { $svar = Maal } } catch { $svar = ConvertTo-Json @{ feil = [string]$_.Exception.Message } -Compress }
  $ut.WriteLine($svar)
}
