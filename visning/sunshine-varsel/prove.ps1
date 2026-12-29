# Prøver skriptene på en Windows-maskin hos GitHub, med en liksom-Vibepollo og en liksom-Lokal KI
$ErrorActionPreference = 'Stop'; $her = $PSScriptRoot; $feil = 0
function Sjekk($navn, $ok) { if ($ok) { Write-Host "OK   $navn" } else { Write-Host "FEIL $navn"; $script:feil++ } }
$v = 'C:\Liksom Vibepollo'; New-Item -ItemType Directory -Force "$v\tools", "$v\config" | Out-Null; Set-Content "$v\config\sunshine.conf" 'upnp = enabled'
Add-Type -OutputAssembly "$v\tools\svc.exe" -OutputType ConsoleApplication -ReferencedAssemblies System.ServiceProcess -TypeDefinition 'public class S : System.ServiceProcess.ServiceBase { static void Main() { Run(new S()); } }'
New-Service ApolloService -BinaryPathName "`"$v\tools\svc.exe`"" | Out-Null; Start-Service ApolloService
function Nr { (Get-CimInstance Win32_Service -Filter "Name='ApolloService'").ProcessId }
function Maal { 'p' | powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$her\maaler.ps1" }
Sjekk 'måler: ikke tilkoblet' ((Maal) -match '"strom":\s*false')
$a = New-Object Net.Sockets.UdpClient 47998; $b = New-Object Net.Sockets.UdpClient 47999
Sjekk 'måler: tilkoblet' ((Maal) -match '"strom":\s*true')
# Hele installasjonen mot en liksom-tjeneste
$r = 'C:\LiksomKI'; $p = "$r\sunshine-varsel"; New-Item -ItemType Directory -Force "$p\filer" | Out-Null
Copy-Item "$her\legg-inn.ps1", "$her\oppgave.ps1" $p; Set-Content "$r\tjeneste.ps1" 'x'; Set-Content "$r\a.txt" 'gammel'; Set-Content "$p\filer\a.txt" 'ny'; Set-Content "$p\filer\b.txt" 'helt ny'
$h = { param($f) (Get-FileHash $f -Algorithm SHA256).Hash }
ConvertTo-Json @(@{ fil = 'a.txt'; ny = (& $h "$p\filer\a.txt"); gammel = (& $h "$r\a.txt") }, @{ fil = 'b.txt'; ny = (& $h "$p\filer\b.txt"); gammel = '' }) | Set-Content "$p\liste.json" -Encoding UTF8
Set-Content "$r\s.js" 'const fs=require("fs"),d=!process.argv[2];require("http").createServer((q,s)=>{s.setHeader("content-type","application/json");s.end(JSON.stringify(d&&fs.readFileSync(__dirname+"/a.txt","utf8").trim()==="ny"?{lastet:[],flere:null,strom:{}}:{lastet:[],flere:null}))}).listen(9932)'
$n = Start-Process node "$r\s.js" -PassThru -WindowStyle Hidden; Start-Sleep 3
Write-Host (powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$p\legg-inn.ps1" | Out-String)
Sjekk 'installasjon: nye filer inne' ((Get-Content "$r\a.txt") -eq 'ny' -and (Test-Path "$r\b.txt"))
Sjekk 'installasjon: kopi tatt' ((Get-Content "$r\backup\*\a.txt") -eq 'gammel')
$t = 'Lokal KI tøm Sunshine'; Sjekk 'oppgaven finnes' ($null -ne (Get-ScheduledTask $t -ErrorAction SilentlyContinue))
function Kjor { & schtasks.exe /Run /TN $t | Out-Null; Start-Sleep 3; foreach ($i in 1..40) { if ((Get-ScheduledTask $t).State -ne 'Running') { break }; Start-Sleep 1 }; (Get-ScheduledTaskInfo $t).LastTaskResult }
$f = Nr; $k = Kjor; Sjekk "tilkoblet: Vibepollo får være i fred (svar $k)" ((Nr) -eq $f -and $k -eq 4)
$a.Close(); $b.Close(); $k = Kjor; Sjekk "frakoblet: Vibepollo startet på nytt (svar $k)" ((Nr) -ne $f -and (Nr) -ne 0 -and $k -eq 0)
# Vanlig bruker uten administrator: starte ja, endre nei
$o = New-Object -ComObject Schedule.Service; $o.Connect(); $sd = $o.GetFolder('\').GetTask($t).GetSecurityDescriptor(4); Write-Host "Rettigheter: $sd"
Sjekk 'installasjon: endret fil stoppes' $(Set-Content "$r\a.txt" 'noe annet'; $x = powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$p\legg-inn.ps1" | Out-String; $x -match 'endret av en annen chat' -and (Get-Content "$r\a.txt") -eq 'noe annet')
# Varselet: vises det når det startes skjult, og blir det borte?
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$i = New-Object Diagnostics.ProcessStartInfo 'powershell.exe', "-NoProfile -NonInteractive -STA -ExecutionPolicy Bypass -File `"$her\varsel.ps1`""
$i.UseShellExecute = $false; $i.CreateNoWindow = $true; $i.WindowStyle = 'Hidden'; $i.RedirectStandardInput = $true; $i.RedirectStandardError = $true
$q = [Diagnostics.Process]::Start($i); $j = [Text.Encoding]::UTF8.GetBytes('{"modell":"Qwen 4 35B 2-bit på prøve","gb":0.9}'); $q.StandardInput.BaseStream.Write($j, 0, $j.Length); $q.StandardInput.Close()
Start-Sleep 7; $s = [Windows.Forms.Screen]::PrimaryScreen.Bounds; $bm = New-Object Drawing.Bitmap $s.Width, $s.Height
[Drawing.Graphics]::FromImage($bm).CopyFromScreen(0, 0, 0, 0, $bm.Size); $bm.Save("$her\varsel.png")
$gul = 0; for ($x = 0; $x -lt $s.Width; $x += 8) { for ($y = 0; $y -lt $s.Height; $y += 8) { $c = $bm.GetPixel($x, $y); if ($c.R -gt 225 -and $c.G -gt 175 -and $c.B -lt 110) { $gul++ } } }
Sjekk "varselet synes ($gul gule punkter)" ($gul -gt 200); Sjekk 'varselet forsvinner selv' ($q.WaitForExit(15000)); Sjekk 'varselet uten feil' ($q.ExitCode -eq 0); Write-Host $q.StandardError.ReadToEnd()
Stop-Process $n.Id -Force; Write-Host "Feil: $feil"; exit $feil
