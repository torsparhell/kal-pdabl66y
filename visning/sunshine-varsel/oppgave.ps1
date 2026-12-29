# Kjøres som administrator av legg-inn.ps1. Lager Windows-oppgaven som tømmer Sunshine: starter tjenesten på nytt, aldri mens noen
# er koblet til. Kommandoen ligger i selve oppgaven, ikke i en fil andre programmer kan bytte. Tor får starte den, ikke endre den.
param([Parameter(Mandatory)][string]$Sid, [Parameter(Mandatory)][string]$Svar)
$ErrorActionPreference = 'Stop'
try {
  if ($Sid -notmatch '^S-1-5-21-[\d-]+$') { throw 'Ugyldig bruker' }
  if (-not (Get-Service ApolloService -ErrorAction SilentlyContinue)) { throw 'Finner ikke Vibepollo (tjenesten ApolloService)' }
  $kode = @'
$ErrorActionPreference='Stop'
$s=Get-CimInstance Win32_Service -Filter "Name='ApolloService'"
if($s.State -ne 'Running'){exit 2}
if($s.PathName -notmatch '^\s*(?:"([^"]+)"|(\S.*?\.exe))'){exit 3}
$x=if($Matches[1]){$Matches[1]}else{$Matches[2]}
$t=[IO.File]::ReadAllText((Join-Path (Split-Path (Split-Path $x)) 'config\sunshine.conf'))
$p=47989;if($t -match '(?m)^[ \t]*port[ \t]*=[ \t]*(\d+)'){$p=[int]$Matches[1]}
$u=@([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveUdpListeners()|ForEach-Object{$_.Port})
if(($u -contains ($p+9)) -or ($u -contains ($p+10))){exit 4}
try{Restart-Service ApolloService -Force}catch{}
foreach($i in 1..10){if((Get-Service ApolloService).Status -eq 'Running'){exit 0};try{Start-Service ApolloService}catch{};Start-Sleep 3}
exit 5
'@
  $b64 = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($kode))
  $navn = 'Lokal KI tøm Sunshine'
  $hva = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $b64"
  $valg = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Minutes 3) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew
  $som = New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest
  Register-ScheduledTask -TaskName $navn -Action $hva -Settings $valg -Principal $som -Force | Out-Null
  $o = New-Object -ComObject Schedule.Service; $o.Connect()
  $o.GetFolder('\').GetTask($navn).SetSecurityDescriptor("D:P(A;;FA;;;SY)(A;;FA;;;BA)(A;;GRGX;;;$Sid)", 0)
  [IO.File]::WriteAllText($Svar, 'ok')
} catch { [IO.File]::WriteAllText($Svar, [string]$_.Exception.Message); exit 1 }
