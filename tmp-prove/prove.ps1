$ErrorActionPreference="Stop"
$feil=0; function Sjekk($navn,$ok){ if($ok){"OK   $navn"}else{"FEIL $navn"; $script:feil++} }
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class U {
 [DllImport("user32.dll",EntryPoint="SystemParametersInfoW")] static extern bool S(uint a,uint b,int[] v,uint f);
 [DllImport("user32.dll")] static extern bool GetCursorPos(out P p); public struct P{public int x,y;}
 [DllImport("user32.dll")] static extern bool SetCursorPos(int x,int y);
 [StructLayout(LayoutKind.Sequential)] struct I{public uint t;public M m;} [StructLayout(LayoutKind.Sequential)] struct M{public int dx,dy;public uint d,f,ti;public IntPtr e;}
 [DllImport("user32.dll",SetLastError=true)] static extern uint SendInput(uint n,I[] i,int s);
 public static string Les(){var v=new int[3];S(3,0,v,0);return v[0]+" "+v[1]+" "+v[2];}
 public static void Sett(int a,int b,int c){S(4,0,new[]{a,b,c},0);}
 public static double Maal(int n,int ganger){SetCursorPos(100,300);System.Threading.Thread.Sleep(50);P a,b;GetCursorPos(out a);for(int k=0;k<ganger;k++){var i=new I[1];i[0].m.dx=n;i[0].m.f=1;SendInput(1,i,Marshal.SizeOf(typeof(I)));System.Threading.Thread.Sleep(8);}System.Threading.Thread.Sleep(50);GetCursorPos(out b);return (b.x-a.x)/(double)(n*ganger);}
}
'@
New-Item -ItemType Directory -Force C:\fdisk | Out-Null; subst F: C:\fdisk
# Liten falsk tjeneste der Vibepollo ligger
$rot="C:\Program Files\Apollo"; New-Item -ItemType Directory -Force "$rot\tools","$rot\config" | Out-Null
Add-Type -TypeDefinition 'using System.ServiceProcess; class S:ServiceBase{static void Main(){Run(new S());}}' -ReferencedAssemblies System.ServiceProcess.dll -OutputAssembly "$rot\tools\sunshinesvc.exe" -OutputType WindowsApplication
New-Service ApolloService -BinaryPathName "`"$rot\tools\sunshinesvc.exe`"" | Out-Null; Start-Service ApolloService
$conf="$rot\config\sunshine.conf"
$orig="sunshine_name = Visning ÆØÅ`r`nport = 48100`r`nglobal_prep_cmd = [{`"do`":`"a.exe`",`"undo`":`"b.exe`"}]`r`nglobal_state_cmd = [{`"do`":`"C:\\x\\annen.exe -a \`"b c\`"`",`"undo`":`"`",`"elevated`":`"false`"}]`r`nmin_log_level = 2`r`n"
[IO.File]::WriteAllText($conf,$orig,(New-Object Text.UTF8Encoding($false)))
$inst=(Invoke-RestMethod "$env:RAA/visning/musaks/installer.ps1").Replace("kal-pdabl66y/main/","kal-pdabl66y/$env:GREN/")
"Før: $([U]::Les())"; [U]::Sett(6,10,1); "Satt: $([U]::Les())"; $reg=(Get-ItemProperty "HKCU:\Control Panel\Mouse"); $regf="$($reg.MouseSpeed) $($reg.MouseThreshold1) $($reg.MouseThreshold2)"
Invoke-Expression $inst; Invoke-Expression $inst
"--- conf"; $t=[IO.File]::ReadAllText($conf); $t
$rad=([regex]::Match($t,'global_state_cmd = (.*?)\r?\n')).Groups[1].Value; $l=@(ConvertFrom-Json $rad | % {$_})
Sjekk "vår kommando én gang, den andre beholdt" ($l.Count -eq 2 -and $l[0].do -eq 'C:\x\annen.exe -a "b c"' -and $l[1].do -eq 'F:\Musaks\musaks.exe --start 48100')
Sjekk "resten av fila lik" (($t -replace '(?m)^global_state_cmd.*\r?\n','') -eq ($orig -replace '(?m)^global_state_cmd.*\r?\n',''))
Sjekk "tjenesten går" ((Get-Service ApolloService).Status -eq "Running")
Sjekk "akselerasjonen urørt av installasjonen" ([U]::Les() -eq "6 10 1")
$do=$l[1].do; function Kjor($k){ $d=$k.Split(' ',2); $p=[Diagnostics.Process]::Start($d[0],$d[1]); if(-not $p.WaitForExit(10000)){"FEIL kommandoen henger: $k"; $script:feil++} }
function Port { $script:s=@(48109,48110)|%{New-Object Net.Sockets.UdpClient $_} } function Lukk { $script:s|%{$_.Close()} }
"--- vanlig økt"
Port; Kjor $do; sleep 3; Sjekk "av under strømming" ([U]::Les() -like "* 0"); Kjor $do; sleep 1; Sjekk "bare én vakt etter 16 s ved dobbel start" ($(sleep 16;@(Get-Process musaks).Count) -eq 1)
Lukk; sleep 2; Port; sleep 8; Sjekk "kort hull ved gjenopptak: fortsatt av" ([U]::Les() -like "* 0"); Lukk; sleep 10
Sjekk "tilbake nøyaktig" ([U]::Les() -eq "6 10 1"); Sjekk "vakta avsluttet" (-not (Get-Process musaks -ea 0)); Sjekk "ingen fil igjen" (-not (Test-Path F:\Musaks\gammel-innstilling.txt))
"--- vakta blir borte"
Port; Kjor $do; sleep 3; Get-Process musaks | Stop-Process -Force; Lukk; sleep 1; Sjekk "står av" ([U]::Les() -like "* 0"); Kjor $l[1].undo; Sjekk "undo setter tilbake" ([U]::Les() -eq "6 10 1")
Port; Kjor $do; sleep 3; Get-Process musaks | Stop-Process -Force; Kjor $do; sleep 3; Lukk; sleep 10; Sjekk "ny vakt husker den gamle" ([U]::Les() -eq "6 10 1")
Kjor $do; sleep 24; Sjekk "start uten strøm gjør ingenting" ([U]::Les() -eq "6 10 1" -and -not (Get-Process musaks -ea 0))
"--- av fra før"
[U]::Sett(0,0,0); Port; Kjor $do; sleep 3; Lukk; sleep 8; Sjekk "av fra før forblir av" ([U]::Les() -eq "0 0 0"); [U]::Sett(4,9,1)
Port; Kjor $do; sleep 3; [U]::Sett(6,10,1); Lukk; sleep 10; Sjekk "slått på underveis av brukeren beholdes" ([U]::Les() -eq "6 10 1")
$reg=(Get-ItemProperty "HKCU:\Control Panel\Mouse"); Sjekk "registeret urørt" ("$($reg.MouseSpeed) $($reg.MouseThreshold1) $($reg.MouseThreshold2)" -eq $regf)
"--- måling (piksler per musepunkt), fart $($reg.MouseSensitivity)"
foreach($n in 1,2,6,15,30,60){ [U]::Sett(6,10,1); $p=[U]::Maal($n,[Math]::Max(1,[int](200/$n))); [U]::Sett(0,0,0); $a=[U]::Maal($n,[Math]::Max(1,[int](200/$n))); "{0,3} punkter: på {1:N2}  av {2:N2}" -f $n,$p,$a }
[U]::Sett(6,10,1)
"--- fjerning"
$env:MUSAKS="fjern"; Invoke-Expression $inst; $t=[IO.File]::ReadAllText($conf); $t
Sjekk "vår kommando borte, den andre igjen" ($t -notmatch "musaks" -and $t -match "annen.exe"); Sjekk "mappa borte" (-not (Test-Path F:\Musaks)); Sjekk "oppstart borte" (-not (Get-ItemProperty HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run).Musaks)
if($feil){throw "$feil feil"}; "ALT OK"
