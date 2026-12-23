# Setter opp denne Windows-PC-en som byggemaskin for venneappene (23.12.2026). Kjøres i PowerShell som administrator:
#   irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/venner-pc/oppsett.ps1 | iex
# (Samme fil som pc/oppsett.ps1 i venneapper. Den er åpen fordi PC-en ellers måtte logge inn for å hente den. Ingen nøkler her.)
#
# Byggetjenestene, hver på sin egen Windows-konto, så koden som testes, aldri når innloggingen til Claude. Hvor mange avhenger av PC-en
# (16 kjerner og 64 GB: fire apper om gangen, tre tester). Overstyr med $env:VENNER_ANTALL først.
#   venner-claude  (1–4) Claude, kontroll og pakking. Kjører aldri koden til appene.
#   venner-test    (1–3) henter det som skal testes, og gir det til venner-kode med samme nummer.
#   venner-kode    (1–3) ingen byggetjeneste: kontoen koden til appene kjører på. Ingen nett, ingen nøkler, og når ikke byggetjenesten som startet den.
#   venner-liten   (1–2) småjobbene som tar sekunder, så de aldri venter bak en lang.
#   venner-signer  signerer den ferdige pakken og sender den til Google Play. Tar bare imot den ene signeringsjobben fra main (vokter.ps1) og
#                  kjører aldri noe av det den signerer. Nøklene kommer fra GitHub for hver jobb.
# Kontoene er ikke administratorer, kan ikke logge inn på skjermen eller over nettet, og passordene lages her og vises aldri. De når ikke
# hjemmenettet, og nektes alt på de andre datadiskene og i de andre mappene på disken vår, også i undermappene.
# Kontoene kan ikke endre sin egen byggetjeneste. Den oppdateres hver natt av oppdater.ps1, som bare administratorer kan endre.
# Reparasjon stoler aldri på filer en konto kan ha endret: runneren pakkes ut på nytt fra en kontrollert fil, og registreringen hentes fra en
# kopi bare administratorer når. Alle nedlastinger har fast SHA-256, og alt er kontrollert og koblet til før noe stoppes. Jobber som går, får bli ferdige.
# Alt havner i én mappe på N: (eller F:). Andre byggetjenester på PC-en røres ikke. Lav prioritet, så spill ikke hakker.
# Kan kjøres på nytt når som helst (reparerer). Annen mappe: $env:VENNER_ROT='F:\venner-bygg' først. Fjerne: $env:VENNER_FJERN='1' først.
# Koble til GitHub på nytt: $env:VENNER_NY='1' først. Åpne undermappene igjen: $env:VENNER_STENG='0' først. Ikke vente på jobber: $env:VENNER_STRAKS='1' først.
& {
  $ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $Fjern = [bool]$env:VENNER_FJERN; $NyKobling = [bool]$env:VENNER_NY; $Steng = $env:VENNER_STENG; $Straks = [bool]$env:VENNER_STRAKS; Remove-Item Env:VENNER_FJERN, Env:VENNER_NY, Env:VENNER_STENG, Env:VENNER_STRAKS -ErrorAction SilentlyContinue # gjelder bare denne ene gangen
  $Repo = 'https://github.com/torsparhell/venneapper'; $Prove = [bool]$env:VENNER_PROVE
  $Kontoer = [ordered]@{}; foreach ($t in 'claude', 'claude2', 'claude3', 'claude4', 'test', 'test2', 'test3', 'liten', 'liten2', 'signer', 'kode', 'kode2', 'kode3') { $Kontoer[$t] = "venner-$t" }
  # Hvor mange apper samtidig: målt til rundt 5 GB for hver som bygger eller testes. Halvparten av minnet og kjernene er da igjen til alt annet
  $cs = Get-CimInstance Win32_ComputerSystem; $Antall = [int][Math]::Max(1, [Math]::Min(4, [Math]::Floor([Math]::Min($cs.NumberOfLogicalProcessors / 6, $cs.TotalPhysicalMemory / 14GB))))
  if ($env:VENNER_ANTALL -match '^[1-4]$') { $Antall = [int]$env:VENNER_ANTALL }; $AntTest = [Math]::Min(3, $Antall)
  function Slag($t) { $t -replace '\d$' }; function Nr($t) { if ($t -match '(\d)$') { [int]$Matches[1] } else { 1 } }
  $Konti = @($Kontoer.Keys | Where-Object { (Nr $_) -le $(switch (Slag $_) { 'claude' { $Antall } 'liten' { [Math]::Min(2, $Antall) } 'signer' { 1 } default { $AntTest } }) }); $Tjenester = @($Konti | Where-Object { (Slag $_) -ne 'kode' })
  $Gh = 'https://github.com'; $Goog = 'https://dl.google.com/android/repository'
  # Adresse og SHA-256 for alt som lastes ned. Sammenlignet med summene utgiverne selv oppgir, 23.12.2026. Bytt aldri den ene uten den andre.
  $Filer = [ordered]@{
    runner  = "$Gh/actions/runner/releases/download/v2.339.1/actions-runner-win-x64-2.339.1.zip", 'f9db00513c1fd98332b2a58c3a4ddc9598074e90f729f465c71a3057048ec54d'
    git     = "$Gh/git-for-windows/git/releases/download/v2.56.1.windows.2/PortableGit-2.56.1.2-64-bit.7z.exe", '61c3b2828a05e801c8b0f70abfd6df3d8af8c25dfd117d96aadb28f6f326f391'
    jq      = "$Gh/jqlang/jq/releases/download/jq-1.8.2/jq-windows-amd64.exe", 'a6fc67fedaf9128a3309a1e2ebb8b986aeccf70122ee46d2cb4849e423f0c627'
    node    = 'https://nodejs.org/dist/v22.24.0/node-v22.24.0-win-x64.zip', '4263b6f719b291ceec663d4416100e745429f3981e76eb97d362409e635e3366'
    python  = 'https://api.nuget.org/v3-flatcontainer/python/3.13.17/python.3.13.17.nupkg', 'dce409744b088f94c6e37ba41f8100c384c27e029e843237364c602d30d475e5'
    jdk     = "$Gh/adoptium/temurin17-binaries/releases/download/jdk-17.0.21.1%2B2/OpenJDK17U-jdk_x64_windows_hotspot_17.0.21.1_2.zip", 'eafba0944f777abdc74d5aad16049c9b5a1275b6ce99e2939ba9f7f3e6f08c87'
    gradle  = 'https://services.gradle.org/distributions/gradle-8.14.3-bin.zip', 'bd71102213493060956ec229d946beee57158dbd89d0e62b91bca0fa2c5f3531'
    'android\platforms\android-36' = "$Goog/platform-36_r02.zip", '37607369a28c5b640b3a7998868d45898ebcb777565a0e85f9acf36f29631d2e'
    'android\build-tools\35.0.0'   = "$Goog/build-tools_r35_windows.zip", '5753c679a1b90bcf6fbc9945a2ce39dfb9e74f1df0831a1e1866ae5b594326f0'
    'android\platform-tools'       = "$Goog/platform-tools_r37.0.3-win.zip", '89d108360a3bf2924d3bea837239edaccc22fd6ff5befd3787c4348a9fe4f09d'
  }

  function Skriv($t) { Write-Host $t -ForegroundColor Cyan }
  function Kjor($fil, [string[]]$arg) {  # kjører et program og stopper hvis det feiler
    $gml = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    & $fil @arg 2>&1 | ForEach-Object { "$_" } | Out-File "$Rot\oppsett.log" -Append -Encoding utf8
    $k = $LASTEXITCODE; $ErrorActionPreference = $gml
    if ($k -ne 0) { Get-Content "$Rot\oppsett.log" -Tail 15 | Out-Host; throw "$fil feilet (kode $k). Se $Rot\oppsett.log" }
  }
  function ErLenke($m) { $i = Get-Item -LiteralPath $m -Force -ErrorAction SilentlyContinue; [bool]($i -and ($i.Attributes -band [IO.FileAttributes]::ReparsePoint)) }
  function Mappe($m, [string[]]$ekstra) {  # mappa finnes, eies av administratorene og har nøyaktig disse rettighetene fra første øyeblikk
    $sd = New-Object Security.AccessControl.DirectorySecurity
    $sd.SetSecurityDescriptorSddlForm('O:BAG:BAD:P(A;OICI;FA;;;BA)(A;OICI;FA;;;SY)' + (-join $ekstra)); $ny = $PSVersionTable.PSVersion.Major -ge 6
    if (ErLenke $m) { throw "$m er en lenke. Stopper." }
    if (-not (Test-Path -LiteralPath $m)) { if ($ny) { [IO.FileSystemAclExtensions]::CreateDirectory($sd, $m) | Out-Null } else { [IO.Directory]::CreateDirectory($m, $sd) | Out-Null } }
    else { $d = New-Object IO.DirectoryInfo $m; if ($ny) { [IO.FileSystemAclExtensions]::SetAccessControl($d, $sd) } else { $d.SetAccessControl($sd) } }
  }
  function Slett($m) {  # følger aldri lenker: «rd» fjerner lenken, ikke det den peker på
    if (-not (Test-Path -LiteralPath $m)) { return }
    if ((Get-Item -LiteralPath $m -Force).PSIsContainer) { cmd /c "rd /s /q `"\\?\$m`" 2>nul" } else { Remove-Item -LiteralPath $m -Force }
    if (Test-Path -LiteralPath $m) {  # noe i mappa er låst eller stengt for oss: legg den til side, så ingenting i den blir brukt
      $g = "$Rot\gammelt-" + [guid]::NewGuid().ToString('N').Substring(0, 8); [IO.Directory]::Move($m, $g); Write-Host "Merk: $g lot seg ikke slette helt. Den er ikke i bruk."
    }
  }
  function Hent($navn) {  # til en mappe bare administratorer når. Gir fila bare når summen stemmer
    $url, $sha = $Filer[$navn]; $f = "$Rot\nedlastet\" + ([Uri]::UnescapeDataString($url) -split '/')[-1]
    if ($sha -notmatch '^[0-9a-f]{64}$') { throw "Kontrollsummen for $navn mangler" }
    if ((Test-Path -LiteralPath $f) -and (Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash -eq $sha) { return $f }
    Skriv "Laster ned $navn"
    for ($i = 1; ; $i++) { try { Invoke-WebRequest $url -OutFile "$f.ny" -UseBasicParsing; break } catch { if ($i -ge 4) { throw "Fikk ikke lastet ned $url : $_" }; Start-Sleep 5 } }
    if ((Get-FileHash -LiteralPath "$f.ny" -Algorithm SHA256).Hash -ne $sha) { Remove-Item -LiteralPath "$f.ny" -Force; throw "Feil kontrollsum for $url. Ingenting er endret." }
    Move-Item -LiteralPath "$f.ny" $f -Force; $f
  }
  function PakkUt($zip, $til) {  # innholdet i zip-ens ene toppmappe (eller alt) legges i $til
    $t = "$Rot\tmp\pakk"; Slett $t; Add-Type -AssemblyName System.IO.Compression.FileSystem; [IO.Compression.ZipFile]::ExtractToDirectory($zip, $t)
    $inn = @(Get-ChildItem $t -Force); $fra = if ($inn.Count -eq 1 -and $inn[0].PSIsContainer) { $inn[0].FullName } else { $t }
    Slett $til; [IO.Directory]::CreateDirectory((Split-Path $til)) | Out-Null; [IO.Directory]::Move($fra, $til); Slett $t
  }
  function JobbGaar { @(Get-CimInstance Win32_Process -Filter "Name='Runner.Worker.exe'" | Where-Object { $_.ExecutablePath -like "$Rot\*" }).Count }
  function StansAlt {  # våre oppgaver, og alt som går som kontoene våre eller fra mappa vår
    foreach ($t in @('oppdatering') + @($Kontoer.Keys)) { Get-ScheduledTask -TaskName "Venner $t" -ErrorAction SilentlyContinue | ForEach-Object { $_ | Disable-ScheduledTask | Out-Null; $_ | Stop-ScheduledTask } }
    $sider = @(foreach ($k in $Kontoer.Values) { $u = Get-LocalUser $k -ErrorAction SilentlyContinue; if ($u) { $u | Disable-LocalUser; $u.SID.Value } })
    for ($i = 0; $i -lt 15; $i++) {
      $p = @(Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -ne $PID } | Where-Object {
        $o = (Invoke-CimMethod -InputObject $_ -MethodName GetOwnerSid -ErrorAction SilentlyContinue).Sid
        ($o -and $sider -contains $o) -or $_.ExecutablePath -like "$Rot\*" -or ($o -eq 'S-1-5-19' -and $_.CommandLine -like "*$Rot\*") }) # S-1-5-19: den første utgaven av oppsettet
      if (-not $p.Count) { return }
      $p | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }; Start-Sleep 1
    }
    throw 'Fikk ikke stoppet byggetjenestene. Start PC-en på nytt og kjør linja igjen.'
  }
  function Datadisker { @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | Where-Object { $_.DeviceID -ne $env:SystemDrive -and $_.FileSystem }) }

  if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Åpne PowerShell med «Run as administrator» og lim inn linja på nytt.'
  }
  if (-not ('Venner.Sikring3' -as [type])) { Add-Type -TypeDefinition @'
using System; using System.ComponentModel; using System.Runtime.InteropServices; using System.Security.AccessControl; using System.Security.Principal;
namespace Venner { public static class Sikring3 {
  [StructLayout(LayoutKind.Sequential)] struct US { public ushort L, M; public IntPtr B; }
  [StructLayout(LayoutKind.Sequential)] struct OA { public int L; public IntPtr R, N; public int A; public IntPtr S, Q; }
  [DllImport("advapi32.dll")] static extern int LsaOpenPolicy(IntPtr s, ref OA o, int a, out IntPtr h);
  [DllImport("advapi32.dll")] static extern int LsaAddAccountRights(IntPtr h, byte[] sid, US[] r, int n);
  [DllImport("advapi32.dll")] static extern int LsaRemoveAccountRights(IntPtr h, byte[] sid, bool alle, US[] r, int n);
  [DllImport("advapi32.dll")] static extern int LsaClose(IntPtr h);
  [DllImport("advapi32.dll")] static extern int LsaNtStatusToWinError(int s);
  [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool LogonUserW(string u, string d, string p, int t, int l, out IntPtr h);
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool ImpersonateLoggedOnUser(IntPtr h);
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool RevertToSelf();
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr CreateFileW(string f, uint a, uint s, IntPtr p, uint d, uint x, IntPtr t);
  [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool GetFileSecurityW(string f, int i, byte[] b, int n, out int m);
  [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool SetFileSecurityW(string f, int i, byte[] b);
  static byte[] Sid(string s) { var x = new SecurityIdentifier(s); var b = new byte[x.BinaryLength]; x.GetBinaryForm(b, 0); return b; }
  static void Sjekk(int s) { int e = LsaNtStatusToWinError(s); if (e != 0) throw new Win32Exception(e); }
  // Rettigheter til selve kontoen. Tom liste: fjern alle
  public static void Rett(string sid, string[] navn) {
    var o = new OA(); o.L = Marshal.SizeOf(typeof(OA)); IntPtr h; Sjekk(LsaOpenPolicy(IntPtr.Zero, ref o, 0x811, out h));
    try {
      int e = LsaNtStatusToWinError(LsaRemoveAccountRights(h, Sid(sid), true, null, 0)); if (e != 0 && e != 2) throw new Win32Exception(e);
      foreach (var n in navn) { var u = new US[1]; u[0].B = Marshal.StringToHGlobalUni(n); u[0].L = (ushort)(n.Length * 2); u[0].M = (ushort)(n.Length * 2 + 2); try { Sjekk(LsaAddAccountRights(h, Sid(sid), u, 1)); } finally { Marshal.FreeHGlobal(u[0].B); } }
    } finally { LsaClose(h); }
  }
  // Toppen av en disk: nekter kontoen å legge noe der, og å se hva som ligger der. På disken med mappa vår må den få se navnene (vis = true), for
  // GitHubs byggetjeneste starter ikke uten å kunne lese alle mappene oppover (IOUtil.ValidateExecutePermission). SetFileSecurity går aldri nedover.
  public static void Topp(string rot, string sid, bool paa, bool vis) {
    int n; GetFileSecurityW(rot, 4, null, 0, out n); var b = new byte[n]; if (!GetFileSecurityW(rot, 4, b, n, out n)) throw new Win32Exception();
    var sd = new RawSecurityDescriptor(b, 0); var a = sd.DiscretionaryAcl; var s = new SecurityIdentifier(sid); if (a == null) return;
    for (int i = a.Count - 1; i >= 0; i--) { var q = a[i] as CommonAce; if (q != null && q.SecurityIdentifier == s && q.AceFlags == AceFlags.None) a.RemoveAce(i); }
    if (paa) { a.InsertAce(0, new CommonAce(AceFlags.None, AceQualifier.AccessDenied, vis ? 0x46 : 0x47, s, false, null)); if (vis) a.InsertAce(1, new CommonAce(AceFlags.None, AceQualifier.AccessAllowed, 0x100081, s, false, null)); }
    if ((sd.ControlFlags & ControlFlags.DiscretionaryAclAutoInherited) != 0) sd.SetFlags(sd.ControlFlags | ControlFlags.DiscretionaryAclAutoInheritRequired); 
    b = new byte[sd.BinaryLength]; sd.GetBinaryForm(b, 0); if (!SetFileSecurityW(rot, 4, b)) throw new Win32Exception();
  }
  // Prøver som kontoen selv: 1 kan se innholdet, 2 kan legge noe der, 3 begge, 0 nektet, -1 annen feil. Leser og skriver ingenting
  public static int[] Prov(string bruker, string passord, string[] stier) {
    IntPtr h; if (!LogonUserW(bruker, ".", passord, 4, 0, out h)) throw new Win32Exception(); var ut = new int[stier.Length];
    try { if (!ImpersonateLoggedOnUser(h)) throw new Win32Exception();
      try { for (int i = 0; i < stier.Length; i++) for (int k = 1; k <= 2; k++) { var f = CreateFileW(stier[i], (uint)k, 7, IntPtr.Zero, 3, 0x02000000, IntPtr.Zero); int e = Marshal.GetLastWin32Error();
        if (f != new IntPtr(-1)) { CloseHandle(f); if (ut[i] >= 0) ut[i] |= k; } else if (e != 5) ut[i] = -1; } }
      finally { if (!RevertToSelf()) Environment.FailFast("RevertToSelf"); }
    } finally { CloseHandle(h); } return ut;
  }
} }
'@ }
  if (-not ('Venner.Sperr6' -as [type])) { Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.ComponentModel; using System.IO; using System.Runtime.InteropServices; using System.Security.AccessControl; using System.Security.Principal; using System.Text;
// Én nekt-regel for hver av kontoene våre på en mappe eller fil, eller bort med dem igjen. Eieren, arven og hvem andre som har tilgang til hva, er som før.
// Hver fil får sin egen regel, i stedet for å la Windows arve den nedover: da ville Windows også regnet ut på nytt hva andre har tilgang til.
namespace Venner { public static class Sperr6 {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct FD { public uint A; public long C, L, W; public uint H, S, R0, R1; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string N; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 14)] public string K; }
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr FindFirstFileExW(string f, int i, out FD d, int s, IntPtr x, int fl);
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool FindNextFileW(IntPtr h, out FD d);
  [DllImport("kernel32.dll")] static extern bool FindClose(IntPtr h);
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr CreateFileW(string f, uint a, uint s, IntPtr p, uint d, uint x, IntPtr t);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
  [DllImport("kernel32.dll")] static extern IntPtr LocalFree(IntPtr p);
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool GetKernelObjectSecurity(IntPtr h, int i, byte[] b, int n, out int m);
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool SetKernelObjectSecurity(IntPtr h, int i, byte[] b);
  [DllImport("advapi32.dll", CharSet = CharSet.Unicode)] static extern int GetNamedSecurityInfoW(string f, int t, int i, IntPtr o, IntPtr g, out IntPtr d, IntPtr s, out IntPtr sd);
  [DllImport("advapi32.dll")] static extern int GetSecurityDescriptorLength(IntPtr sd);
  const int ALT = 0x1F01FF; const ControlFlags ARV = ControlFlags.DiscretionaryAclAutoInherited; const AceFlags NED = AceFlags.ContainerInherit | AceFlags.ObjectInherit;
  static bool Vaar(GenericAce x, string[] sider) { var q = x as CommonAce; return q != null && q.AceQualifier == AceQualifier.AccessDenied && q.AccessMask == ALT && Array.IndexOf(sider, q.SecurityIdentifier.Value) >= 0; }
  static string Feil() { return new Win32Exception(Marshal.GetLastWin32Error()).Message; }
  static RawSecurityDescriptor Vist(string sti, int hva) { IntPtr l, p; if (GetNamedSecurityInfoW(sti, 1, hva, IntPtr.Zero, IntPtr.Zero, out l, IntPtr.Zero, out p) != 0) return null; try { var v = new byte[GetSecurityDescriptorLength(p)]; Marshal.Copy(p, v, 0, v.Length); return new RawSecurityDescriptor(v, 0); } finally { LocalFree(p); } }
  // Alt som ikke er vårt: eieren, om arven er på, og alle andres regler i rekkefølge
  static string Andre(string sti, string[] sider) {
    var sd = Vist(sti, 5); if (sd == null) return null; var t = new StringBuilder(sd.Owner == null ? "" : sd.Owner.Value); t.Append((sd.ControlFlags & ControlFlags.DiscretionaryAclProtected) != 0 ? "|P" : "|");
    if (sd.DiscretionaryAcl != null) foreach (var x in sd.DiscretionaryAcl) if (!Vaar(x, sider)) { var b = new byte[x.BinaryLength]; x.GetBinaryForm(b, 0); t.Append('|').Append(Convert.ToBase64String(b)); }
    return t.ToString();
  }
  // Svarer med tom tekst når det gikk, ellers hvorfor ikke. Er stien en lenke, gjelder det lenken, aldri det den peker på. ned: gjelder også det som senere lages i mappa
  public static string Sett(string sti, string[] sider, bool legg, bool ned) { bool e; return Sett(sti, sider, legg, ned, out e); }
  static string Sett(string sti, string[] sider, bool legg, bool ned, out bool endret) {
    endret = false; if (!sti.StartsWith(@"\\?\")) sti = @"\\?\" + sti; var fl = ned ? NED : AceFlags.None;
    var h = CreateFileW(sti, 0x60000, 7, IntPtr.Zero, 3, 0x02200000, IntPtr.Zero); if (h == new IntPtr(-1)) return Feil();
    try {
      int n; GetKernelObjectSecurity(h, 4, null, 0, out n); var b = new byte[n]; if (!GetKernelObjectSecurity(h, 4, b, n, out n)) return Feil();
      var sd = new RawSecurityDescriptor(b, 0); var a = sd.DiscretionaryAcl; if (a == null) return legg ? "har ingen liste over rettigheter, ikke rørt" : "";
      int har = 0, rett = 0; foreach (var x in a) if (Vaar(x, sider)) { har++; if ((x.AceFlags & ~AceFlags.Inherited) == fl) rett++; } if (har == (legg ? sider.Length : 0) && rett == har) return "";
      // Eldre mapper mangler merking av hvilke regler som er arvet, og Windows regner det ut hver gang. Med en ny regel går ikke regnestykket opp, og arven ser
      // brutt ut. Derfor lagres Windows' eget svar sammen med regelen. Tilgangen er den samme.
      if (legg && har == 0 && (sd.ControlFlags & (ARV | ControlFlags.DiscretionaryAclProtected)) == 0) {
        var vist = Vist(sti, 4); if (vist != null && vist.DiscretionaryAcl != null && (vist.ControlFlags & ControlFlags.DiscretionaryAclProtected) == 0) { sd = vist; a = sd.DiscretionaryAcl; sd.SetFlags(sd.ControlFlags | ARV); }
      }
      for (int i = a.Count - 1; i >= 0; i--) if (Vaar(a[i], sider)) a.RemoveAce(i);
      if (legg) foreach (var s in sider) a.InsertAce(0, new CommonAce(fl, AceQualifier.AccessDenied, ALT, new SecurityIdentifier(s), false, null));
      if ((sd.ControlFlags & ARV) != 0) sd.SetFlags(sd.ControlFlags | ControlFlags.DiscretionaryAclAutoInheritRequired); // ellers glemmer Windows merket
      b = new byte[sd.BinaryLength]; sd.GetBinaryForm(b, 0); if (!SetKernelObjectSecurity(h, 4, b)) return Feil(); endret = true; return "";
    } catch (Exception x) { return x.Message; } finally { CloseHandle(h); }
  }
  public static long Sett_, Ulike, Endret; public static List<string> Ikke = new List<string>(); static int sist;
  public static void Null() { Sett_ = Ulike = Endret = 0; Ikke.Clear(); sist = Environment.TickCount; }
  static void Ta(string sti, bool mappe, string[] sider, bool legg) {
    Sett_++; bool e; var f = Andre(sti, sider); var g = Sett(sti, sider, legg, mappe, out e);
    if (g != "") { Ikke.Add(sti.Substring(4) + ": " + g); return; } if (!e) return; Endret++;
    if (f == null || f != Andre(sti, sider)) { Ulike++; if (Ulike <= 20) Ikke.Add(sti.Substring(4) + ": noe annet enn regelen vår ser endret ut"); }
    if (Environment.TickCount - sist > 5000) { sist = Environment.TickCount; Console.WriteLine("    " + Sett_ + " filer og mapper så langt"); }
  }
  // Mappa og alt som ligger i den. Går aldri gjennom lenker. Det som alt er i orden, hoppes over, så den kan avbrytes og kjøres igjen
  public static void Dypt(string rot, string[] sider, bool legg) {
    rot = @"\\?\" + rot; var at = new FileInfo(rot.Substring(4)).Attributes; bool m = (at & FileAttributes.Directory) != 0; Ta(rot, m, sider, legg); if (!m || (at & FileAttributes.ReparsePoint) != 0) return;
    var ko = new Stack<string>(); ko.Push(rot);
    while (ko.Count > 0) {
      var d = ko.Pop(); FD x; var h = FindFirstFileExW(d + @"\*", 1, out x, 0, IntPtr.Zero, 2); if (h == new IntPtr(-1)) { Ikke.Add(d.Substring(4) + ": får ikke se hva som ligger her (" + Feil() + ")"); continue; }
      try { do { if (x.N == "." || x.N == "..") continue; var s = d + "\\" + x.N; bool dm = (x.A & 16) != 0; Ta(s, dm, sider, legg); if (dm && (x.A & 1024) == 0) ko.Push(s); } while (FindNextFileW(h, out x)); } finally { FindClose(h); }
    }
  }
} }
'@ }
  function Oppe {  # det som ligger øverst på datadiskene, utenom vår egen mappe
    foreach ($d in Datadisker) {
      $disk = "$($d.DeviceID)\"; if ($d.FileSystem -notin 'NTFS', 'ReFS') { Write-Host "  $disk har filsystemet $($d.FileSystem) og kan ikke stenges." -ForegroundColor Yellow; continue }
      Get-ChildItem -LiteralPath $disk -Force | Where-Object { "$Rot\" -notlike "$($_.FullName)\*" -and $_.Name -notin 'System Volume Information', '$RECYCLE.BIN', 'pagefile.sys', 'swapfile.sys', 'hiberfil.sys', 'DumpStack.log.tmp' }
    }
  }
  function Sperr([string[]]$sider, [bool]$paa) {  # bare øverst, for bare disse kontoene. Tar et øyeblikk, og gjøres før kontoene slås på
    if (-not $sider.Count) { return }; $n = 0
    foreach ($x in Oppe) { $svar = [Venner.Sperr6]::Sett($x.FullName, $sider, $paa, ($Dypt -and $x.PSIsContainer)); if ($svar) { Write-Host "  $($x.FullName): $svar" -ForegroundColor Yellow } else { $n++ } }
    Write-Host "  $n mapper og filer øverst på datadiskene er $(if ($paa) { 'stengt for kontoene' } else { 'åpnet igjen' })."
  }
  function SperrDypt([string[]]$sider, [bool]$paa) {  # også alt som ligger inni
    if (-not $sider.Count) { return }; $T = [Venner.Sperr6]; $T::Null(); $t0 = Get-Date
    foreach ($x in Oppe) { $f = $T::Sett_; Write-Host "  $($x.FullName)"; $T::Dypt($x.FullName, $sider, $paa); if ($x.PSIsContainer) { Write-Host "    ferdig, $($T::Sett_ - $f) filer og mapper" } }
    Write-Host "  $($T::Sett_) filer og mapper er gått gjennom på $([int]((Get-Date) - $t0).TotalSeconds) sekunder. $($T::Endret) ble endret nå."
    Write-Host "  Kontrollert etterpå: eieren, arven og alle andres rettigheter er de samme på $($T::Endret - $T::Ulike) av $($T::Endret)." -ForegroundColor $(if ($T::Ulike) { 'Yellow' } else { 'Green' })
    if ($T::Ikke.Count) { Write-Host "  $($T::Ikke.Count) kunne ikke endres. De er som før:" -ForegroundColor Yellow; $T::Ikke | Select-Object -First 40 | ForEach-Object { Write-Host "    $_" }; if ($T::Ikke.Count -gt 40) { Write-Host "    og $($T::Ikke.Count - 40) til. Hele lista: $Rot\oppsett.log" }; $T::Ikke | Out-File "$Rot\oppsett.log" -Append -Encoding utf8 }
  }

  # --- Mappa: den som er i bruk, ellers N:, ellers F:. Må være en fast NTFS-disk i PC-en med minst 40 GB ledig.
  $gml = Get-ScheduledTask -TaskName 'Venner claude' -ErrorAction SilentlyContinue; $iBruk = if ($gml) { Split-Path (Split-Path $gml.Actions[0].WorkingDirectory) }
  $Rot = if ($env:VENNER_ROT) { $env:VENNER_ROT } else { $iBruk }
  if (-not $Rot) {
    foreach ($b in 'N', 'F') {
      $d = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='${b}:'"
      if ($d -and $d.DriveType -eq 3 -and $d.FileSystem -eq 'NTFS' -and $d.FreeSpace -gt 40GB) { $Rot = "${b}:\venner-bygg"; break }
      Skriv "${b}: passer ikke (finnes ikke, er en nettverksdisk eller har for lite plass)."
    }
  }
  if (-not $Rot) { throw 'Verken N: eller F: passer. Ingenting er installert.' }
  if ($Rot -notmatch '^[A-Za-z]:(\\[A-Za-z0-9_-][A-Za-z0-9._-]*)+\\?$') { throw "«$Rot» kan ikke brukes. Det må være en egen undermappe, for eksempel F:\venner-bygg, uten mellomrom." }
  $Rot = [IO.Path]::GetFullPath($Rot).TrimEnd('\')
  if ($iBruk -and $iBruk -ne $Rot) { throw "Byggetjenestene ligger alt i $iBruk. Fjern dem der først." }
  foreach ($x in $env:windir, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData, (Split-Path $env:PUBLIC)) { if ($x -and "$Rot\" -like "$x\*") { throw "$Rot ligger i en systemmappe. Velg en annen." } }
  $d = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$($Rot.Substring(0, 2))'"; if (-not $d -or $d.DriveType -ne 3 -or $d.FileSystem -ne 'NTFS') { throw "$Rot må ligge på en fast NTFS-disk i PC-en." }
  for ($x = $Rot; $x.Length -gt 3; $x = Split-Path $x) { if (ErLenke $x) { throw "$x er en lenke. Velg en vanlig mappe." } }
  if (Test-Path -LiteralPath $Rot) {
    $annet = @(Get-ChildItem -LiteralPath $Rot -Force | Where-Object { $_.Name -notin (@('tmp', 'verktoy', 'lager', 'registrering', 'nedlastet', 'oppsett.log') + @($Kontoer.Keys)) -and $_.Name -notlike 'gammelt-*' })
    if ($annet.Count) { throw "$Rot har annet innhold ($($annet[0].Name)). Velg en egen mappe." }
  }

  $Dypt = if ($Steng) { $Steng -ne '0' } else { -not (Test-Path "$Rot\registrering\bare-overst") } # valget huskes
  $Brann = 'Venner: '
  if ($Fjern) {
    $Dypt = $true; StansAlt; Unregister-ScheduledTask -TaskName 'Venner oppdatering' -Confirm:$false -ErrorAction SilentlyContinue; Get-NetFirewallRule -DisplayName "$Brann*" -ErrorAction SilentlyContinue | Remove-NetFirewallRule; Skriv 'Tar bort reglene for kontoene på de andre diskene.'
    $naa = @($Kontoer.Values | ForEach-Object { $u = Get-LocalUser $_ -ErrorAction SilentlyContinue; if ($u) { $u.SID.Value } })
    $gamle = @(if (Test-Path "$Rot\registrering\sider") { [IO.File]::ReadAllLines("$Rot\registrering\sider") | Where-Object { $_ -notin $naa } }); SperrDypt ([string[]]@($naa + $gamle)) $false
    foreach ($t in $Kontoer.Keys) {
      Unregister-ScheduledTask -TaskName "Venner $t" -Confirm:$false -ErrorAction SilentlyContinue; $u = Get-LocalUser $Kontoer[$t] -ErrorAction SilentlyContinue
      if ($u) {
        foreach ($d in Datadisker) { if ($d.FileSystem -in 'NTFS', 'ReFS') { [Venner.Sikring3]::Topp("$($d.DeviceID)\", $u.SID.Value, $false, $false) } }
        [Venner.Sikring3]::Rett($u.SID.Value, @()); $u | Remove-LocalUser
        # Profilmappa Windows laget til kontoen. Registerdelen må slippes først, og er ellers i bruk en stund etter siste oppgave
        $sd = $u.SID.Value; $feil = ''
        for ($i = 0; $i -lt 8; $i++) {
          $pr = Get-CimInstance Win32_UserProfile -Filter "SID='$sd'"; if (-not $pr) { break }; $pm = $pr.LocalPath
          foreach ($h in "${sd}_Classes", $sd) { cmd /c "reg unload HKU\$h >nul 2>nul" }
          try { $pr | Remove-CimInstance -ErrorAction Stop } catch { $feil = "$_"; Start-Sleep 2 }
        }
        if ($pr) { Write-Host "Merk: profilmappa $pm lot seg ikke fjerne ($feil). Den er ikke i bruk, og kan slettes etter at PC-en er startet på nytt." }
      }
      Slett "$Rot\$t"
    }
    Slett "$Rot\registrering"
    Skriv "Byggetjenestene, kontoene og sperrene på diskene er fjernet. Mappa $Rot kan slettes. Fjern maskinene i lista på $Repo/settings/actions/runners også."; return
  }

  # --- Først lastes alt ned og kontrolleres. Går noe galt her, er ingenting stoppet eller endret.
  Skriv "Alt legges i $Rot. Skriptet godtar Googles lisens for Android SDK. Tar ca. 5–15 minutter."
  if (-not (Test-Path -LiteralPath $Rot)) { Mappe $Rot }
  foreach ($m in 'tmp', 'nedlastet', 'registrering') { Mappe "$Rot\$m" }
  $V = "$Rot\verktoy"; $Reg = "$Rot\registrering"
  function Stempel($navn) { "$Reg\verktoy-" + ($navn -replace '[^a-z0-9]', '_') }
  $Mangler = @($Filer.Keys | Where-Object { $_ -ne 'runner' -and -not ((Test-Path -LiteralPath "$V\$_") -and (Test-Path -LiteralPath (Stempel $_)) -and [IO.File]::ReadAllText((Stempel $_)) -eq $Filer[$_][1]) })
  $RunnerZip = Hent 'runner'; $Lastet = @{}; foreach ($n in $Mangler) { $Lastet[$n] = Hent $n }
  foreach ($t in $Konti) { foreach ($m in $t, "$t\runner", "$t\bruk", "$t\delt") { if (ErLenke "$Rot\$m") { throw "$Rot\$m er byttet ut med en lenke. Ingenting er endret. Kjør skriptet med `$env:VENNER_FJERN='1' først, og si fra til Claude." } } }

  # Nye tjenester kobles til GitHub nå, i en mappe bare administratorer når. Er koden feil, går alt som før videre.
  $RegFiler = '.runner', '.credentials', '.credentials_rsaparams'; $RunnerNr = [regex]::Match($Filer['runner'][0], 'v(\d+\.\d+\.\d+)/').Groups[1].Value
  $Nye = @($Tjenester | Where-Object { $t = $_; $NyKobling -or @($RegFiler | Where-Object { Test-Path -LiteralPath "$Reg\$t\$_" }).Count -ne 3 })
  if ($Nye.Count -and -not $Prove) {
    Start-Process "$Repo/settings/actions/runners/new"; Write-Host ''
    Skriv 'Én ting trengs fra deg: nettsiden som åpnet seg, viser en linje under «Configure» som slutter med --token og en kode på rundt 29 tegn.'
    $kode = (Read-Host 'Lim inn koden (eller hele linja) her og trykk Enter').Trim() -replace '.*--token\s+', ''
    if ($kode -notmatch '^[A-Za-z0-9]{20,}$') { throw 'Det ser ikke ut som koden. Ingenting er stoppet. Kjør linja på nytt.' }
    $N = "$Rot\tmp\koble"; PakkUt $RunnerZip $N
    foreach ($t in $Nye) {
      Skriv "Kobler venner-$t til GitHub"; foreach ($x in $RegFiler) { if (Test-Path -LiteralPath "$N\$x") { Remove-Item -LiteralPath "$N\$x" -Force } }
      Push-Location $N
      $gmlE = $ErrorActionPreference; $ErrorActionPreference = 'Continue' # ellers skjuler PowerShell 5.1 meldingen under
      try { & .\config.cmd --unattended --url $Repo --token $kode --name "$env:COMPUTERNAME-venner-$t" --labels "venner-$(Slag $t)" --work _work --replace --disableupdate | Out-Host; if ($LASTEXITCODE -ne 0) { throw 'Registreringen feilet. Ingenting er stoppet. Last nettsiden på nytt, kopier den nye koden og kjør linja en gang til – resten er alt på plass.' } }
      finally { Pop-Location; $ErrorActionPreference = $gmlE }
      $K = "$Reg\$t"; Slett "$K.ny"; Mappe "$K.ny"; foreach ($x in $RegFiler) { [IO.File]::Copy("$N\$x", "$K.ny\$x", $true) }; Slett $K; [IO.Directory]::Move("$K.ny", $K)
    }
    Slett $N; Skriv 'Koblet til. Resten går av seg selv.'
  }
  if (-not $Straks -and (JobbGaar)) { Skriv 'Alt er lastet ned og kontrollert. En jobb går på PC-en nå. Venter til den er ferdig, så ingenting går tapt. Bare la vinduet stå.'; while (JobbGaar) { Start-Sleep -Milliseconds 300 } }
  Skriv 'Byggetjenestene er av til skriptet er ferdig.'
  StansAlt
  # --- Kontoene: nytt tilfeldig passord hver gang. Det vises aldri, og bare Windows' oppgaveplanlegger har det. Kontoene er av til alt er på plass.
  $tegn = [char[]](48..57 + 65..90 + 97..122); $rng = [Security.Cryptography.RandomNumberGenerator]::Create(); $PassordT = @{}; $Sid = @{}
  foreach ($t in $Konti) {
    $k = $Kontoer[$t]; $byte = New-Object byte[] 40; $rng.GetBytes($byte)
    $PassordT[$t] = (-join ($byte | ForEach-Object { $tegn[$_ % $tegn.Length] })) + 'aA1!'; $pw = ConvertTo-SecureString $PassordT[$t] -AsPlainText -Force
    if (Get-LocalUser $k -ErrorAction SilentlyContinue) { Set-LocalUser $k -Password $pw } else { New-LocalUser $k -Password $pw -Disabled -PasswordNeverExpires -UserMayNotChangePassword -Description 'Byggetjeneste for venneappene.' | Out-Null }
    $Sid[$t] = (Get-LocalUser $k).SID.Value
    foreach ($gr in 'S-1-5-32-544', 'S-1-5-32-545', 'S-1-5-32-559') { try { Remove-LocalGroupMember -SID $gr -Member $k -ErrorAction Stop } catch { } } # den første utgaven brukte en gruppe (559)
    # Bare retten til å gå som en planlagt oppgave
    [Venner.Sikring3]::Rett($Sid[$t], @('SeBatchLogonRight', 'SeDenyInteractiveLogonRight', 'SeDenyRemoteInteractiveLogonRight', 'SeDenyNetworkLogonRight', 'SeDenyServiceLogonRight'))
  }
  # Hvem som når hva. RX = lese og kjøre, M = også endre. Mappene til tjenestene eies av administratorene, så «runner» og «bruk» ikke kan byttes ut.
  $RX = '0x1200a9'; $M = '0x1301bf'
  Mappe $Rot @($Konti | ForEach-Object { "(A;;$RX;;;$($Sid[$_]))" })
  Mappe $V @($Konti | ForEach-Object { "(A;OICI;$RX;;;$($Sid[$_]))" })
  # Lageret kan Claude-kontoene skrive i. Det beholdes bare når det er laget av dem. Er det kommet nye kontoer til, kopieres filene, så de får nye rettigheter
  $skriver = @($Konti | Where-Object { (Slag $_) -eq 'claude' } | ForEach-Object { $Sid[$_] }); $leser = @($Konti | Where-Object { (Slag $_) -in 'test', 'kode' } | ForEach-Object { $Sid[$_] }); $eier = "3 $($skriver -join ' ') | $($leser -join ' ')"
  $for = if (Test-Path "$Reg\lager") { [IO.File]::ReadAllText("$Reg\lager") } else { '' }; $ferdigLager = (Test-Path -LiteralPath "$Rot\lager") -and $for -eq $eier
  if (-not $ferdigLager) {
    $gmlEier = @(if ($for -match '^2 (\S+) ') { $Matches[1] } elseif ($for -match '^3 ([^|]+) \|') { $Matches[1] -split ' ' }); $L = "$Rot\tmp\lager"; Slett $L
    Mappe $L (@($skriver | ForEach-Object { "(A;OICI;$M;;;$_)" }) + @($leser | ForEach-Object { "(A;OICI;$RX;;;$_)" }))
    if ((Test-Path -LiteralPath "$Rot\lager") -and -not (ErLenke "$Rot\lager") -and $gmlEier.Count -and -not @($gmlEier | Where-Object { $_ -notin $skriver }).Count) { Skriv 'Flytter lageret med biblioteker over til de nye kontoene'; robocopy "$Rot\lager" $L /E /XJ /COPY:DT /DCOPY:T /R:1 /W:1 /MT:16 /NFL /NDL /NJH /NJS /NP | Out-Null; if ($LASTEXITCODE -ge 8) { Slett $L; throw 'Fikk ikke kopiert lageret. Kjør linja på nytt.' } }
    Slett "$Rot\lager"; [IO.Directory]::Move($L, "$Rot\lager"); [IO.File]::WriteAllText("$Reg\lager", $eier)
  }

  # --- Verktøyene. Ingen av tjenestene kan endre dem
  foreach ($n in $Mangler) {
    Skriv "Legger inn $n"; $st = Stempel $n; if (Test-Path -LiteralPath $st) { Remove-Item -LiteralPath $st -Force }; $f = $Lastet[$n]
    if ($n -eq 'git') { Slett "$V\git"; $p = Start-Process $f -ArgumentList "-o`"$V\git`"", '-y' -Wait -PassThru; if ($p.ExitCode -ne 0) { throw "Git lot seg ikke pakke ut ($($p.ExitCode))" } }
    elseif ($n -eq 'jq') { Slett "$V\jq"; New-Item -ItemType Directory "$V\jq" | Out-Null; Copy-Item $f "$V\jq\jq.exe" }
    else { PakkUt $f "$V\$n" }
    if ($n -eq 'python') { Copy-Item "$V\python\tools\python.exe" "$V\python\tools\python3.exe" }
    [IO.File]::WriteAllText($st, $Filer[$n][1]); Remove-Item -LiteralPath $f -Force
  }
  foreach ($x in 'cmdline-tools', 'licenses') { Slett "$V\android\$x" }; Slett "$V\bin" # fra den første utgaven
  foreach ($x in 'git\bin\bash.exe', 'jq\jq.exe', 'node\node.exe', 'python\tools\python3.exe', 'jdk\bin\java.exe', 'gradle\bin\gradle.bat', 'android\platforms\android-36\android.jar', 'android\build-tools\35.0.0\aapt2.exe') { if (-not (Test-Path "$V\$x")) { throw "$x mangler i verktøyene. Kjør linja på nytt." } }
  Kjor "$V\git\cmd\git.exe" @('config', '--system', 'core.longpaths', 'true')

  # Når noe skal nektes før første steg, må hele jobben stoppes: steg med «if: always()» går også etter en hook som feiler.
  $Utf8 = New-Object Text.UTF8Encoding $true
  [IO.File]::WriteAllText("$V\stans.ps1", @'
function Stans($tekst) {
  Write-Host "$tekst Stopper hele jobben."; $alle = @{}; Get-CimInstance Win32_Process | ForEach-Object { $alle[[int]$_.ProcessId] = $_ }
  $p = $alle[$PID]; for ($i = 0; $p -and $i -lt 12; $i++) { $p = $alle[[int]$p.ParentProcessId]; if ($p -and $p.Name -eq 'Runner.Worker.exe') { Stop-Process -Id $p.ProcessId -Force; break } }
  Get-Process Runner.Worker -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue # hver konto når bare sine egne
  Start-Sleep 5; exit 1
}
'@, $Utf8)
  # --- Tømmes før og etter hver jobb, så ett bygg aldri ser et annet. Før jobben legges de nedlastede bibliotekene inn på nytt fra lageret.
  [IO.File]::WriteAllText("$V\tom.ps1", @'
$ErrorActionPreference = 'Continue'; . "$(Split-Path $PSCommandPath)\stans.ps1"; $etter = $PSCommandPath -like '*etter*'; $b = $env:VENNER_BRUK; $f = "$env:VENNER_LAGER\grunnlag"
if (-not $b -or -not (Test-Path $b)) { Stans 'Fant ikke bruksmappa.' }
# Alt som går som denne kontoen, stoppes, uansett hva det er. Unntatt byggetjenesten selv og det som startet dette skriptet
. "$(Split-Path $PSCommandPath)\rydd.ps1"
function Tom($m) { if ($m -and (Test-Path -LiteralPath $m)) { Get-ChildItem -LiteralPath $m -Force | ForEach-Object { if ($_.PSIsContainer) { cmd /c rd /s /q "\\?\$($_.FullName)" 2>$null } else { cmd /c del /f /q /a "\\?\$($_.FullName)" 2>$null } } } }
Tom $env:GITHUB_WORKSPACE; if (-not $env:GITHUB_WORKSPACE) { Tom "$(Split-Path $b)\runner\_work" } # før tjenesten starter
# Claude-kontoene kjører aldri koden til appene og beholder det Gradle har regnet ut, i høyst en uke og til lageret fylles på nytt
$merke = "$((Get-Item "$f\gradle" -ErrorAction SilentlyContinue).CreationTimeUtc.Ticks)"; $mf = "$b\beholdt"; $behold = $env:VENNER_SLAG -eq 'claude' -and (Test-Path $mf) -and (Get-Content $mf -TotalCount 1) -eq $merke -and (Get-Item $mf).LastWriteTime -gt (Get-Date).AddDays(-7)
$tomme = @("$b\hjem"); if (-not $behold) { $tomme += "$b\gradle"; if (Test-Path $mf) { Remove-Item $mf -Force } }
foreach ($m in $tomme) { Tom $m }; Tom "$b\tmp"
$igjen = @(Get-ChildItem $tomme -Force -ErrorAction SilentlyContinue) + @(if ($env:GITHUB_WORKSPACE) { Get-ChildItem -LiteralPath $env:GITHUB_WORKSPACE -Force -ErrorAction SilentlyContinue })
if ($igjen.Count) { $m = "Fikk ikke tømt mappene: $($igjen.Count) igjen."; if ($etter) { Write-Host $m; exit 1 } else { Stans $m } }
if ($etter -and $env:RUNNER_TEMP -and (Test-Path -LiteralPath $env:RUNNER_TEMP)) { foreach ($x in Get-ChildItem -LiteralPath $env:RUNNER_TEMP -Force | Where-Object Name -notlike '_*') { if ($x.PSIsContainer) { cmd /c rd /s /q "\\?\$($x.FullName)" 2>$null } else { cmd /c del /f /q /a "\\?\$($x.FullName)" 2>$null } } }
foreach ($m in 'gradle', 'hjem', 'tmp') { New-Item -ItemType Directory -Force "$b\$m" | Out-Null }
if (-not $etter -and $env:VENNER_SLAG -in 'claude', 'test') {
  foreach ($m in @('hjem') + $(if (-not $behold) { 'gradle' })) { if (Test-Path "$f\$m") { robocopy "$f\$m" "$b\$m" /E /MT:32 /NFL /NDL /NJH /NJS /NP | Out-Null } }
  if ($env:VENNER_SLAG -eq 'claude' -and -not $behold) { [IO.File]::WriteAllText($mf, $merke) }
}
[IO.File]::WriteAllText("$b\gradle\gradle.properties", (Get-Content "$(Split-Path $PSCommandPath)\gradle.properties" -Raw) + $(if ($env:VENNER_SLAG -eq 'claude') { "org.gradle.caching=true`n" }))
Write-Host "Mappene er tømt."; exit 0
'@, $Utf8)
  Copy-Item "$V\tom.ps1" "$V\tom-etter.ps1" -Force
  [IO.File]::WriteAllText("$V\rydd.ps1", @'
$jeg = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
for ($r = 0; $r -lt 5; $r++) {
  $alle = @{}; Get-CimInstance Win32_Process | ForEach-Object { $alle[[int]$_.ProcessId] = $_ }; $spar = @{}; $p = $alle[$PID]
  for ($i = 0; $p -and $i -lt 12; $i++) { $spar[[int]$p.ProcessId] = 1; $q = $alle[[int]$p.ParentProcessId]; $p = if ($q -and $q.CreationDate -le $p.CreationDate) { $q } } # et gjenbrukt nummer er ikke en forelder
  foreach ($x in $alle.Values) { if ($x.Name -eq 'conhost.exe' -and $spar[[int]$x.ParentProcessId]) { $spar[[int]$x.ProcessId] = 1 } }
  $n = 0; foreach ($x in $alle.Values) { if ($spar[[int]$x.ProcessId] -or -not $x.ExecutablePath -or $x.ProcessId -le 4) { continue }; if ((Invoke-CimMethod -InputObject $x -MethodName GetOwnerSid -ErrorAction SilentlyContinue).Sid -eq $jeg) { Stop-Process -Id $x.ProcessId -Force -ErrorAction SilentlyContinue; if ($?) { $n++ } } }
  if (-not $n) { break }; Start-Sleep -Milliseconds 300
}
'@, $Utf8)
  # --- Koden til appene. kjor.cmd startes av venner-test (oppgaven «Venner kode»), men går som venner-kode: uten nett, og uten å nå byggetjenesten.
  # Alt den forrige appen kan ha lagt igjen hos kontoen, tømmes før PowerShell eller Gradle starter. Bare appens navn kommer utenfra, resten er fast.
  [IO.File]::WriteAllText("$V\kode.ps1", @'
$ErrorActionPreference = 'Continue'; $v = Split-Path $PSCommandPath; . "$v\rydd.ps1"; $b = $env:VENNER_BRUK; $d = $env:VENNER_DELT; $f = "$env:VENNER_LAGER\grunnlag"; $svar = '90'
function Tom($m) { if (Test-Path -LiteralPath $m) { Get-ChildItem -LiteralPath $m -Force | ForEach-Object { if ($_.PSIsContainer) { cmd /d /c rd /s /q "\\?\$($_.FullName)" 2>$null } else { cmd /d /c del /f /q /a "\\?\$($_.FullName)" 2>$null } } } }
try {
  foreach ($m in 'gradle', 'hjem', 'tmp') { New-Item -ItemType Directory -Force "$b\$m" | Out-Null; Tom "$b\$m" }
  $app = "$(Get-Content -LiteralPath "$d\inn\app.txt" -TotalCount 1)".Trim()
  if ($app -ceq 'NETT') { # setter opp-skriptets prøve: når kontoen nett?
    $aapen = @(foreach ($m in 'github.com:443', '1.1.1.1:443', $env:VENNER_NABO) { if ($m) { $h, $q = $m -split ':'; $c = New-Object Net.Sockets.TcpClient; try { if ($c.ConnectAsync($h, [int]$q).Wait(5000)) { $m } } catch { } finally { $c.Close() } } })
    $svar = if ($aapen.Count) { "AAPENT $($aapen -join ' ')" } else { 'STENGT' }
  } elseif ($app -cnotmatch '^[a-z][a-z0-9]{1,20}$') { $svar = '91' } else {
    foreach ($m in 'gradle', 'hjem') { if (Test-Path "$f\$m") { robocopy "$f\$m" "$b\$m" /E /MT:32 /NFL /NDL /NJH /NJS /NP | Out-Null } }
    Copy-Item "$v\gradle.properties" "$b\gradle\gradle.properties" -Force
    Set-Location -LiteralPath "$d\inn\repo\venner\apper\$app-android"
    cmd /d /c "`"$v\gradle\bin\gradle.bat`" --offline --no-daemon :app:testDebugUnitTest --tests no.sparhell.$app.Funksjonstester > `"$d\ut\build.log`" 2>&1"; $svar = "$LASTEXITCODE"
  }
} catch { "$_" | Out-File "$d\ut\build.log" -Append -Encoding utf8 }
Set-Location $v; . "$v\rydd.ps1"; icacls "$d\*" /reset /T /C /Q *> $null
[IO.File]::WriteAllText("$d\ut\kode.tmp", $svar); [IO.File]::Move("$d\ut\kode.tmp", "$d\ut\kode.txt")
'@, $Utf8)
  # --- Ny utgave av GitHubs byggetjeneste, hver natt. Som SYSTEM, for kontoene kan ikke endre sin egen. Rører ingen som har en jobb.
  [IO.File]::WriteAllText("$Reg\oppdater.ps1", @'
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'; [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Reg = Split-Path $PSCommandPath; $Rot = Split-Path $Reg; function Logg($t) { "$(Get-Date -Format s) $t" | Out-File "$Reg\oppdater.log" -Append -Encoding utf8 }
function Bort($m) { if (Test-Path -LiteralPath $m) { cmd /d /c "rd /s /q `"\\?\$m`"" 2>$null } }
try {
  $r = Invoke-RestMethod 'https://api.github.com/repos/actions/runner/releases/latest' -UseBasicParsing -Headers @{ 'User-Agent' = 'venner' }; $nr = "$($r.tag_name)".TrimStart('v'); if ($nr -notmatch '^\d+\.\d+\.\d+$') { throw 'Uventet svar fra GitHub' }
  $bak = @(Get-ChildItem $Reg -Filter 'utgave-*' | Where-Object { [version][IO.File]::ReadAllText($_.FullName) -lt [version]$nr } | ForEach-Object { $_.Name -replace '^utgave-' }); if (-not $bak.Count) { Logg "Alle har $nr eller nyere"; exit 0 }
  $a = @($r.assets | Where-Object name -eq "actions-runner-win-x64-$nr.zip")[0]; $sha = "$($a.digest)" -replace '^sha256:'; if ($sha -notmatch '^[0-9a-f]{64}$' -or $a.browser_download_url -notlike 'https://github.com/actions/runner/releases/download/*') { throw 'Fant ikke fila eller summen' }
  $z = "$Rot\nedlastet\runner-ny.zip"; Invoke-WebRequest $a.browser_download_url -OutFile $z -UseBasicParsing; if ((Get-FileHash $z -Algorithm SHA256).Hash -ne $sha) { Remove-Item $z -Force; throw 'Feil kontrollsum' }
  Add-Type -AssemblyName System.IO.Compression.FileSystem; $slutt = (Get-Date).AddHours(8)
  while ($bak.Count -and (Get-Date) -lt $slutt) {
    foreach ($t in $bak) {
      $R = "$Rot\$t\runner"; $pr = { @(Get-CimInstance Win32_Process | Where-Object { $_.ExecutablePath -like "$R\*" }) }; $n = "$Rot\tmp\opp-$t"; Bort $n; [IO.Compression.ZipFile]::ExtractToDirectory($z, $n)
      if (@(& $pr | Where-Object Name -eq 'Runner.Worker.exe').Count) { continue }
      Stop-ScheduledTask "Venner $t"; for ($i = 0; $i -lt 20; $i++) { $p = @(& $pr); if (-not $p.Count) { break }; $p | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }; Start-Sleep 1 }
      foreach ($m in 'bin', 'externals') { [IO.Directory]::Move("$R\$m", "$n\gammel-$m"); [IO.Directory]::Move("$n\$m", "$R\$m"); icacls "$R\$m" /reset /T /C /Q | Out-Null }
      [IO.File]::WriteAllText("$Reg\utgave-$t", $nr); Start-ScheduledTask "Venner $t"; Bort $n; Logg "venner-$t har fått $nr"
    }
    $bak = @($bak | Where-Object { [IO.File]::ReadAllText("$Reg\utgave-$_") -ne $nr }); if ($bak.Count) { Start-Sleep 60 }
  }
  Remove-Item $z -Force
} catch { Logg "Gikk ikke: $_"; exit 1 }
'@, $Utf8)
  # Portvakten til venner-signer: slipper bare til signeringsjobben i de faste workflowene, fra main i dette ene repoet. Alt annet stoppes før første steg.
  [IO.File]::WriteAllText("$V\vokter.ps1", @'
. "$(Split-Path $PSCommandPath)\stans.ps1"
$w = "$env:GITHUB_WORKFLOW_REF"; $ok = $env:GITHUB_REPOSITORY -ceq 'torsparhell/venneapper' -and $env:GITHUB_REF -ceq 'refs/heads/main' -and $env:GITHUB_JOB -ceq 'signer' -and $w -cmatch '^torsparhell/venneapper/\.github/workflows/venner-(claude|android)\.yml@refs/heads/main$'
if (-not $ok) { Stans 'Denne tjenesten signerer bare ferdige pakker fra main.' }
. "$(Split-Path $PSCommandPath)\tom.ps1"
'@, $Utf8)
  # Filene er laget eller flyttet hit av administrator og arver nå rettighetene til verktoy
  Kjor icacls @("$V\*", '/reset', '/T', '/C', '/Q')

  # --- Byggetjenestene. Alt en konto har kunnet skrive i, slettes. Runneren pakkes ut på nytt og kobles til i en mappe bare administratorer når.
  $s = { param($p) $p -replace '\\', '/' }; $kjerner = if ($Antall -gt 1) { [int][Math]::Max(4, [Math]::Ceiling($cs.NumberOfLogicalProcessors / 2)) } else { $cs.NumberOfLogicalProcessors }; $minne = [int][Math]::Max(3, [Math]::Min(12, [Math]::Round($cs.TotalPhysicalMemory / 4GB / $Antall)))
  [IO.File]::WriteAllText("$V\gradle.properties", "org.gradle.workers.max=$kjerner`norg.gradle.priority=low`norg.gradle.parallel=true`norg.gradle.jvmargs=-Xmx$($minne)g -XX:MaxMetaspaceSize=1g -Dfile.encoding=UTF-8`nkotlin.daemon.jvmargs=-Xmx$($minne)g`n")
  $sti = @("$V\git\bin", "$V\git\cmd", "$V\git\usr\bin", "$V\jq", "$V\node", "$V\python\tools", "$V\jdk\bin", "$V\gradle\bin", "$env:windir\system32", $env:windir, "$env:windir\System32\WindowsPowerShell\v1.0") -join ';'
  foreach ($t in $Kontoer.Keys) { Slett "$Rot\$t" }
  foreach ($t in $Konti | Where-Object { (Slag $_) -eq 'kode' }) {
    Skriv "Kontoen venner-$t, som koden til appene kjører på"; $B = "$Rot\$t\bruk"; $D = "$Rot\$t\delt"; $x = $t -replace 'kode', 'test'; $min = "(A;OICIIO;$M;;;$($Sid[$t]))", "(A;;0x1201bf;;;$($Sid[$t]))"
    Mappe "$Rot\$t" @("(A;OICI;$RX;;;$($Sid[$t]))", "(A;;$RX;;;$($Sid[$x]))"); Mappe $B $min; Mappe $D ($min + "(A;OICIIO;$M;;;$($Sid[$x]))" + "(A;;0x1201bf;;;$($Sid[$x]))")
    foreach ($ny in "$B\gradle", "$B\hjem", "$B\tmp", "$D\inn", "$D\ut") { New-Item -ItemType Directory $ny | Out-Null }
    $w = $env:windir; $milj = [ordered]@{ SystemRoot = $w; windir = $w; SystemDrive = $env:SystemDrive; ComSpec = "$w\System32\cmd.exe"; OS = 'Windows_NT'; PATHEXT = '.COM;.EXE;.BAT;.CMD'; PATH = "$V\jdk\bin;$w\System32;$w;$w\System32\Wbem;$w\System32\WindowsPowerShell\v1.0"; ProgramData = $env:ProgramData; ProgramFiles = $env:ProgramFiles; NUMBER_OF_PROCESSORS = "$($cs.NumberOfLogicalProcessors)"; PROCESSOR_ARCHITECTURE = 'AMD64'; USERNAME = $Kontoer[$t]
      TEMP = "$B\tmp"; TMP = "$B\tmp"; HOME = (& $s "$B\hjem"); USERPROFILE = "$B\hjem"; APPDATA = "$B\hjem"; LOCALAPPDATA = "$B\hjem"; JAVA_TOOL_OPTIONS = "-Duser.home=$(& $s "$B\hjem")"; JAVA_HOME = "$V\jdk"; ANDROID_HOME = "$V\android"; ANDROID_SDK_ROOT = "$V\android"; ANDROID_USER_HOME = "$B\hjem\.android"; GRADLE_USER_HOME = "$B\gradle"
      PSModulePath = "$w\System32\WindowsPowerShell\v1.0\Modules"; VENNER_BRUK = $B; VENNER_DELT = $D; VENNER_LAGER = "$Rot\lager"; VENNER_NABO = '' }
    $nk = '"HKCU\Software\Microsoft\Command Processor"', '"HKCU\Software\Classes"', '"HKCU\Environment"', '"HKCU\Software\Microsoft\Windows\CurrentVersion\Run"', '"HKCU\Software\Policies"'
    [IO.File]::WriteAllText("$Rot\$t\kjor.cmd", "@echo off`r`n" + (($nk | ForEach-Object { "$w\System32\reg.exe delete $_ /f >nul 2>&1" }) -join "`r`n") + "`r`nset `"ComSpec=$w\System32\cmd.exe`"`r`nfor /f `"delims==`" %%v in ('set') do set `"%%v=`"`r`n" + (($milj.GetEnumerator() | ForEach-Object { "set `"$($_.Key)=$($_.Value)`"" }) -join "`r`n") + "`r`n`"$w\System32\WindowsPowerShell\v1.0\powershell.exe`" -NoProfile -ExecutionPolicy Bypass -File `"$V\kode.ps1`"`r`n", (New-Object Text.UTF8Encoding $false))
  }
  foreach ($t in $Tjenester) {
    Skriv "Byggetjenesten venner-$t"; $R = "$Rot\$t\runner"; $B = "$Rot\$t\bruk"; $N = "$Rot\tmp\runner-$t"; $K = "$Reg\$t"; PakkUt $RunnerZip $N
    if (@($RegFiler | Where-Object { Test-Path -LiteralPath "$K\$_" }).Count -eq 3) {
      foreach ($x in $RegFiler) { [IO.File]::Copy("$K\$x", "$N\$x", $true) }
      $j = Get-Content -LiteralPath "$N\.runner" -Raw -Encoding UTF8; if ($j -match '^\s*\{' -and $j -notmatch '"disableUpdate"') { [IO.File]::WriteAllText("$N\.runner", ($j -replace '^\s*\{', '{"disableUpdate":true,')) } # se oppdater.ps1
    }
    [IO.File]::WriteAllText("$Reg\utgave-$t", $RunnerNr)
    elseif (-not $Prove) {
      if (-not $kode) {
        Start-Process "$Repo/settings/actions/runners/new"; Write-Host ''
        Skriv 'Én ting trengs fra deg: nettsiden som åpnet seg, viser en linje under «Configure» som slutter med --token og en kode på rundt 29 tegn.'
        $kode = (Read-Host 'Lim inn koden (eller hele linja) her og trykk Enter').Trim() -replace '.*--token\s+', ''
        if ($kode -notmatch '^[A-Za-z0-9]{20,}$') { throw 'Det ser ikke ut som koden. Kjør linja på nytt.' }
      }
      Push-Location $N
      $gmlE = $ErrorActionPreference; $ErrorActionPreference = 'Continue' # ellers skjuler PowerShell 5.1 meldingen under
      try { & .\config.cmd --unattended --url $Repo --token $kode --name "$env:COMPUTERNAME-venner-$t" --labels "venner-$t" --work _work --replace | Out-Host; if ($LASTEXITCODE -ne 0) { throw 'Registreringen feilet. Last nettsiden på nytt, kopier den nye koden og kjør linja en gang til – resten er alt på plass.' } }
      finally { Pop-Location; $ErrorActionPreference = $gmlE }
      Slett $K; Mappe "$K.ny"; foreach ($x in $RegFiler) { [IO.File]::Copy("$N\$x", "$K.ny\$x", $true) }; [IO.Directory]::Move("$K.ny", $K)
    }
    $env_ = [ordered]@{
      VENNER_PC = $t; VENNER_SLAG = (Slag $t); VENNER_SAMTIDIG = "$Antall"; VENNER_BRUK = $B; VENNER_LAGER = "$Rot\lager"; VENNER_KJERNER = "$kjerner"; VENNER_MINNE = "$minne"; ANDROID_HOME = "$V\android"; ANDROID_SDK_ROOT = "$V\android"; ANDROID_USER_HOME = "$B\hjem\.android"; JAVA_HOME = "$V\jdk"
      GRADLE_USER_HOME = "$B\gradle"; npm_config_cache = "$B\tmp\npm"; TEMP = "$B\tmp"; TMP = "$B\tmp"; HOME = (& $s "$B\hjem"); USERPROFILE = "$B\hjem"
      APPDATA = "$B\hjem"; LOCALAPPDATA = "$B\hjem"; JAVA_TOOL_OPTIONS = "-Duser.home=$(& $s "$B\hjem")"; PYTHONUTF8 = '1'
      PSExecutionPolicyPreference = 'Bypass' # vanlig Windows nekter ellers å kjøre skript, også tømmingen av mappene
      ACTIONS_RUNNER_HOOK_JOB_STARTED = $(if ($t -eq 'signer') { "$V\vokter.ps1" } else { "$V\tom.ps1" }); ACTIONS_RUNNER_HOOK_JOB_COMPLETED = "$V\tom-etter.ps1"
    }
    if ((Slag $t) -eq 'test') { $x = $t -replace 'test', 'kode'; $env_.VENNER_KODE = "Venner $x"; $env_.VENNER_DELT = "$Rot\$x\delt" }
    [IO.File]::WriteAllText("$N\.env", (($env_.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join "`n") + "`n")
    [IO.File]::WriteAllText("$N\.path", $sti)
    Mappe "$Rot\$t" @("(A;OICI;$RX;;;$($Sid[$t]))"); $egen = "(A;OICIIO;$M;;;$($Sid[$t]))", "(A;;0x1201bf;;;$($Sid[$t]))" # alt i mappa, men ikke å slette selve mappa
    Mappe $B $egen; foreach ($x in 'gradle', 'hjem', 'tmp') { New-Item -ItemType Directory "$B\$x" | Out-Null }
    # Kontoen kan lese og kjøre byggetjenesten sin, men ikke endre den: bin, .env, .path og run.cmd er låst. Bare arbeidsmappa og loggen er åpne
    [IO.Directory]::Move($N, $R); Mappe $R @("(A;OICI;$RX;;;$($Sid[$t]))"); Kjor icacls @("$R\*", '/reset', '/T', '/C', '/Q'); foreach ($x in '_work', '_diag') { Mappe "$R\$x" $egen }
    # Det tjenesten starter. Alt fra forrige gang tømmes først. Stopper den, for eksempel når nettet har vært borte, starter den igjen av seg selv.
    $start = "@echo off`r`nchcp 65001 >nul`r`n" + (($env_.GetEnumerator() | ForEach-Object { "set `"$($_.Key)=$($_.Value)`"" }) -join "`r`n") + "`r`nset `"PATH=$sti`"`r`nif exist `"$B`" cd /d `"$R`"`r`n:om`r`npowershell -NoProfile -ExecutionPolicy Bypass -File `"$V\tom.ps1`" > `"$B\oppstart.log`" 2>&1 || goto vent`r`n`"$R\bin\Runner.Listener.exe`" run >> `"$B\oppstart.log`" 2>&1`r`n:vent`r`n$env:windir\System32\ping.exe 127.0.0.1 -n 11 >nul`r`ngoto om`r`n"
    [IO.File]::WriteAllText("$Rot\$t\start.cmd", $start, (New-Object Text.UTF8Encoding $false))
  }

  # --- Sperrene på de andre diskene, og så prøves alt som hver av kontoene. Holder ikke skillet mellom kontoene, starter ingenting.
  $disker = @(Datadisker); foreach ($d in $disker) { if ($d.FileSystem -in 'NTFS', 'ReFS') { foreach ($t in $Konti) { [Venner.Sikring3]::Topp("$($d.DeviceID)\", $Sid[$t], $true, ($Rot -like "$($d.DeviceID)\*")) } } }
  Skriv 'Stenger mappene øverst på datadiskene for byggekontoene, og bare dem. Hvem andre som har tilgang, er som før.'
  $Kjent = @(if (Test-Path "$Reg\sider") { [IO.File]::ReadAllLines("$Reg\sider") }) + @($Konti | ForEach-Object { $Sid[$_] }) | Select-Object -Unique; [IO.File]::WriteAllLines("$Reg\sider", [string[]]$Kjent) # så reglene kan fjernes selv om en konto er slettet
  $MineSider = [string[]]@($Konti | ForEach-Object { $Sid[$_] }); Sperr $MineSider $true
  # Brannmuren: ingen av kontoene når hjemmenettet, og koden til appene når ikke noe nett. Programmer på samme PC snakker sammen utenom brannmuren, og det trenger Gradle.
  Get-NetFirewallRule -DisplayName "$Brann*" -ErrorAction SilentlyContinue | Remove-NetFirewallRule; $hvem = { param($k) 'D:' + (-join ($k | ForEach-Object { "(A;;CC;;;$($Sid[$_]))" })) }
  New-NetFirewallRule -DisplayName "${Brann}ikke noe nett for koden til appene" -Direction Outbound -Action Block -Profile Any -LocalUser (& $hvem @($Konti | Where-Object { (Slag $_) -eq 'kode' })) | Out-Null
  New-NetFirewallRule -DisplayName "${Brann}ikke hjemmenettet for byggekontoene" -Direction Outbound -Action Block -Profile Any -LocalUser (& $hvem $Tjenester) -RemoteAddress LocalSubnet, 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 169.254.0.0/16, fc00::/7, fe80::/10 | Out-Null
  foreach ($t in $Konti) { Enable-LocalUser $Kontoer[$t] }
  $topp = @($disker | ForEach-Object { "$($_.DeviceID)\" }); $under = @($topp + "$env:SystemDrive\" | ForEach-Object { Get-ChildItem -LiteralPath $_ -Directory -Force -ErrorAction SilentlyContinue } | Where-Object { $_.FullName -ne $Rot -and "$Rot\" -notlike "$($_.FullName)\*" -and $_.FullName -notin $env:windir, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData, (Split-Path $env:PUBLIC) -and $_.Name -notin 'System Volume Information', '$Recycle.Bin' -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } | ForEach-Object FullName)
  $apne = @{}; $brudd = @()
  foreach ($t in $Konti) {
    $sl = Slag $t; $makker = $t -replace 'test', 'kode'; $stengt = @("$Rot\tmp", "$Rot\nedlastet", $Reg, $env:USERPROFILE) + @($Konti | Where-Object { $_ -ne $t } | ForEach-Object { if ((Slag $_) -ne 'kode') { "$Rot\$_\runner"; "$Rot\$_\runner\_work" } elseif ($_ -ne $makker) { "$Rot\$_\delt" }; "$Rot\$_\bruk" }) + $(if ($sl -in 'signer', 'liten') { "$Rot\lager" })
    $lesbar = @($V, "$Rot\$t") + @(for ($x = $Rot; $x; $x = Split-Path $x) { $x }) + $(if ($sl -in 'test', 'kode') { "$Rot\lager" }) + $(if ($sl -ne 'kode') { "$Rot\$t\runner", "$Rot\$t\runner\bin" })
    $egne = @("$Rot\$t\bruk\tmp") + $(if ($sl -eq 'kode') { "$Rot\$t\delt\ut" } else { "$Rot\$t\runner\_work", "$Rot\$t\runner\_diag" }) + $(if ($sl -eq 'test') { "$Rot\$makker\delt\inn" }); $alt = [string[]](@($stengt) + $lesbar + $egne + $topp + $under | Where-Object { $_ })
    $svar = [Venner.Sikring3]::Prov($Kontoer[$t], $PassordT[$t], $alt)
    for ($i = 0; $i -lt $alt.Count; $i++) {
      $x = $alt[$i]; $r = $svar[$i]
      if ($stengt -contains $x) { if ($r -ne 0) { $brudd += "venner-$t når $x" } } elseif ($lesbar -contains $x) { if ($r -ne 1) { $brudd += "venner-$t har feil tilgang til $x ($r)" } }
      elseif ($egne -contains $x) { if ($r -ne 3) { $brudd += "venner-$t når ikke sin egen $x ($r)" } } elseif ($r -gt 0) { $apne[$x] = $apne[$x] -bor $r }
    }
  }
  if ($brudd.Count) { foreach ($k in $Kontoer.Values) { Disable-LocalUser $k }; $brudd | Out-Host; throw 'Kontoene er ikke skilt godt nok. Ingenting er startet. Send Claude det som står over.' }
  Skriv "Prøvd som hver av de $($Konti.Count) kontoene: de når ikke hverandre, kan ikke endre verktøyene eller sin egen byggetjeneste, og når ikke brukermappa di."
  $aapenTopp = @($topp | Where-Object { $apne[$_] }); $lukket = @($topp | Where-Object { -not $apne[$_] })
  $lukket = @($lukket | Where-Object { $_ -ne "$($Rot.Substring(0, 2))\" }); Write-Host "På $($Rot.Substring(0, 2)) kan de se navnene øverst (GitHubs byggetjeneste krever det), men ikke hva som ligger i mappene, og ikke legge noe der. En fil lenger nede kan åpnes av den som kjenner hele stien, hvis den er åpen for alle på PC-en. Nye mapper øverst på diskene stenges neste gang denne linja kjøres."
  if ($lukket.Count) { Write-Host "De kan ikke se hva som ligger øverst på $($lukket -join ', ')." }
  $aapenTopp = @($aapenTopp | Where-Object { $_ -ne "$($Rot.Substring(0, 2))\" }); if ($aapenTopp.Count) { Write-Host "Merk: de kan se hva som ligger på $($aapenTopp -join ', '). Disken lar seg ikke sperre." -ForegroundColor Yellow }
  $u2 = @($under | Where-Object { $apne[$_] }); if ($u2.Count) {
    Write-Host "Merk: disse mappene er åpne for alle på PC-en, og kontoene kan åpne dem hvis noen kjenner navnet ($(@($u2 | Where-Object { $apne[$_] -band 2 }).Count) av $($u2.Count) kan også endres):" -ForegroundColor Yellow; $u2 | Select-Object -First 12 | ForEach-Object { Write-Host "  $_" }; if ($u2.Count -gt 12) { Write-Host "  og $($u2.Count - 12) til" } }

  foreach ($t in $Tjenester) {
    $kommando = if ($Prove) { "/c `"`"$Rot\$t\prove.cmd`" > `"$Rot\$t\bruk\prove.log`" 2>&1`"" } else { "/c `"$Rot\$t\start.cmd`"" }
    $a = New-ScheduledTaskAction -Execute "$env:windir\System32\cmd.exe" -Argument $kommando -WorkingDirectory "$Rot\$t\runner"
    $valg = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -RestartCount 99 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -Priority 7
    Register-ScheduledTask -TaskName "Venner $t" -Action $a -User "$env:COMPUTERNAME\$($Kontoer[$t])" -Password $PassordT[$t] -RunLevel Limited -Settings $valg -Trigger (New-ScheduledTaskTrigger -AtStartup) -Force | Out-Null
  }
  # Oppgavene som kjører koden til appene. Hver av dem kan bare startes av testkontoen med samme nummer
  $plan = New-Object -ComObject Schedule.Service; $plan.Connect(); $apent = @()
  foreach ($t in $Konti | Where-Object { (Slag $_) -eq 'kode' }) {
    $valg = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 30) -Priority 7; $valg.CimInstanceProperties['MultipleInstances'].Value = 3 # en ny prøve stopper en som henger
    Register-ScheduledTask -TaskName "Venner $t" -Action (New-ScheduledTaskAction -Execute "$env:windir\System32\cmd.exe" -Argument "/d /c `"$Rot\$t\kjor.cmd`"" -WorkingDirectory "$Rot\$t\bruk") -User "$env:COMPUTERNAME\$($Kontoer[$t])" -Password $PassordT[$t] -RunLevel Limited -Settings $valg -Force | Out-Null
    $plan.GetFolder('\').GetTask("Venner $t").SetSecurityDescriptor("D:P(A;;FA;;;BA)(A;;FA;;;SY)(A;;GRGX;;;$($Sid[($t -replace 'kode', 'test')]))", 0)
    # Når den nettet? Prøves som kontoen selv
    $D = "$Rot\$t\delt"; [IO.File]::WriteAllText("$D\inn\app.txt", 'NETT'); Start-ScheduledTask -TaskName "Venner $t"; for ($i = 0; $i -lt 90 -and -not (Test-Path "$D\ut\kode.txt"); $i++) { Start-Sleep 1 }
    $sv = if (Test-Path "$D\ut\kode.txt") { [IO.File]::ReadAllText("$D\ut\kode.txt") } else { 'svarte ikke' }; if ($sv -ne 'STENGT') { $apent += "venner-$t ($sv)" }; Get-ChildItem "$D\ut", "$D\inn" -Force | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
  }
  if ($apent.Count) { Write-Host "MERK: Windows-brannmuren stopper ikke nettet for $($apent -join ', '). Er den slått av? Alt annet virker. Send Claude denne linja." -ForegroundColor Yellow } else { Skriv 'Prøvd: koden til appene når ikke nettet.' }
  Register-ScheduledTask -TaskName 'Venner oppdatering' -Action (New-ScheduledTaskAction -Execute "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$Reg\oppdater.ps1`"") -Principal (New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -RunLevel Highest) -Trigger (New-ScheduledTaskTrigger -Daily -At '04:40') -Settings (New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Hours 9)) -Force | Out-Null
  $PassordT.Clear()
  function Undermapper {  # til slutt, når tjenestene går igjen: den kan ta tid, og kan avbrytes og kjøres igjen
    if ($Dypt) {
      Skriv 'Stenger også alt som ligger i mappene på datadiskene, bare for byggekontoene. Ingenting flyttes, slettes eller åpnes. Kan avbrytes med Ctrl+C: kjør linja igjen, så fortsetter den.'
      if (Test-Path "$Reg\bare-overst") { Remove-Item "$Reg\bare-overst" -Force }; SperrDypt $MineSider $true
      Write-Host "  Åpne undermappene igjen: skriv `$env:VENNER_STENG='0' først, og kjør samme linje. Fjerne alt: `$env:VENNER_FJERN='1' først."
    } elseif (-not (Test-Path "$Reg\bare-overst")) { Skriv 'Åpner undermappene igjen. De øverste mappene er fortsatt stengt.'; SperrDypt $MineSider $false; Sperr $MineSider $true; [IO.File]::WriteAllText("$Reg\bare-overst", 'ja') }
  }
  if ($Prove) { Undermapper; Skriv "Klar til prøve i $Rot"; return }
  foreach ($t in $Tjenester) { Start-ScheduledTask -TaskName "Venner $t" }
  for ($i = 0; $i -lt 60; $i++) {
    Start-Sleep 2
    $oppe = @($Tjenester | Where-Object { $m = "$Rot\$_\runner\*"; Get-CimInstance Win32_Process -Filter "Name='Runner.Listener.exe'" | Where-Object { $_.ExecutablePath -like $m } })
    if ($oppe.Count -ne $Tjenester.Count) { $paaRad = 0 } elseif (++$paaRad -ge 5) { Skriv "Alle $($Tjenester.Count) byggetjenestene kjører. PC-en kan lage $Antall apper samtidig."; Undermapper; Start-ScheduledTask -TaskName 'Venner oppdatering'; Write-Host "`nFERDIG. Byggetjenestene starter av seg selv sammen med PC-en." -ForegroundColor Green; return }
  }
  foreach ($t in $Tjenester | Where-Object { $_ -notin $oppe }) {  # hvorfor, rett på skjermen
    $o = Get-ScheduledTaskInfo -TaskName "Venner $t" -ErrorAction SilentlyContinue; Write-Host "`nvenner-$t startet ikke (oppgaven svarte $($o.LastTaskResult)):" -ForegroundColor Yellow
    Get-Content -LiteralPath "$Rot\$t\bruk\oppstart.log" -Tail 12 -ErrorAction SilentlyContinue | Out-Host
  }
  throw "Bare $($oppe.Count) av $($Tjenester.Count) byggetjenester startet. Send Claude det som står over."
}
