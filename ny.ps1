# Setter opp denne Windows-PC-en som byggemaskin for venneappene (23.12.2026). Kjøres i PowerShell som administrator:
#   irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/venner-pc/oppsett.ps1 | iex
# (Samme fil som pc/oppsett.ps1 i venneapper. Den er åpen fordi PC-en ellers måtte logge inn for å hente den. Ingen nøkler her.)
#
# Tre byggetjenester på hver sin egen Windows-konto, så koden som testes, aldri når innloggingen til Claude:
#   venner-claude  Claude, kontroll og pakking. Kjører aldri koden til appene.
#   venner-test    kjører testene, uten nøkler.
#   venner-signer  signerer den ferdige pakken og sender den til Google Play. Tar bare imot den ene signeringsjobben fra main (vokter.ps1) og
#                  kjører aldri noe av det den signerer. Nøklene kommer fra GitHub for hver jobb.
# Kontoene er ikke administratorer, kan ikke logge inn på skjermen eller over nettet, og passordene lages her og vises aldri.
# Reparasjon stoler aldri på filer en konto kan ha endret: runneren pakkes ut på nytt fra en kontrollert fil, og registreringen hentes fra en
# kopi bare administratorer når. Alle nedlastinger har fast SHA-256, og alt er kontrollert før noe stoppes.
# Alt havner i én mappe på N: (eller F:). Andre byggetjenester på PC-en røres ikke. Bruker alle kjernene, med lav prioritet, så spill ikke hakker.
# Kan kjøres på nytt når som helst (reparerer). Annen mappe: $env:VENNER_ROT='F:\venner-bygg' først. Fjerne: $env:VENNER_FJERN='1' først.
# Koble til GitHub på nytt: $env:VENNER_NY='1' først.
& {
  $ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $Fjern = [bool]$env:VENNER_FJERN; $NyKobling = [bool]$env:VENNER_NY; Remove-Item Env:VENNER_FJERN, Env:VENNER_NY -ErrorAction SilentlyContinue # gjelder bare denne ene gangen
  $Repo = 'https://github.com/torsparhell/venneapper'; $Prove = [bool]$env:VENNER_PROVE
  $Kontoer = [ordered]@{ claude = 'venner-claude'; test = 'venner-test'; signer = 'venner-signer' }; $Tjenester = @($Kontoer.Keys)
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
  function StansAlt {  # våre oppgaver, og alt som går som kontoene våre eller fra mappa vår
    foreach ($t in $Tjenester) { Get-ScheduledTask -TaskName "Venner $t" -ErrorAction SilentlyContinue | ForEach-Object { $_ | Disable-ScheduledTask | Out-Null; $_ | Stop-ScheduledTask } }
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
  if (-not ('Venner.Sperr4' -as [type])) { Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.ComponentModel; using System.Diagnostics; using System.Runtime.InteropServices; using System.Security.AccessControl; using System.Security.Principal;
// Legger én nekt-regel for hver av kontoene våre først i lista på hver fil og mappe, eller tar dem bort igjen. Alle andre regler, eieren og arven blir
// stående nøyaktig som de var. Regelen må stå på hver fil: Windows lar alle gå rett til en fil med kjent navn, også gjennom en stengt mappe.
namespace Venner { public class Sperr4 {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode, Pack = 4)] struct FD { public uint A; public long T1, T2, T3; public uint S1, S2, Tag, R1; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string N; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 14)] public string K; }
  [StructLayout(LayoutKind.Sequential, Pack = 4)] struct TP { public int C; public long L; public int A; }
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr FindFirstFileExW(string f, int l, out FD d, int s, IntPtr z, int x);
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool FindNextFileW(IntPtr h, out FD d);
  [DllImport("kernel32.dll")] static extern bool FindClose(IntPtr h);
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr CreateFileW(string f, uint a, uint s, IntPtr p, uint d, uint x, IntPtr t);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
  [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool GetKernelObjectSecurity(IntPtr h, int i, byte[] b, int n, out int m);
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool SetKernelObjectSecurity(IntPtr h, int i, byte[] b);
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool OpenProcessToken(IntPtr p, int a, out IntPtr t);
  [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool LookupPrivilegeValueW(string s, string n, out long l);
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool AdjustTokenPrivileges(IntPtr t, bool d, ref TP n, int l, IntPtr p, IntPtr r);
  [DllImport("advapi32.dll", CharSet = CharSet.Unicode)] static extern int GetNamedSecurityInfoW(string f, int t, int i, IntPtr o, IntPtr g, out IntPtr d, IntPtr s, out IntPtr sd);
  [DllImport("advapi32.dll")] static extern int GetSecurityDescriptorLength(IntPtr sd);
  [DllImport("kernel32.dll")] static extern IntPtr LocalFree(IntPtr p);
  const int ALT = 0x1F01FF; const AceFlags NED = AceFlags.ContainerInherit | AceFlags.ObjectInherit; static readonly IntPtr UGYLDIG = new IntPtr(-1);
  public long Sett, Endret, Feilet; public List<string> Feil = new List<string>(); readonly SecurityIdentifier[] sider; readonly bool legg; readonly Stopwatch ur = Stopwatch.StartNew(); long sist;
  public Sperr4(string[] s, bool paa) {
    sider = Array.ConvertAll(s, x => new SecurityIdentifier(x)); legg = paa; IntPtr t; if (!OpenProcessToken(GetCurrentProcess(), 0x28, out t)) return;
    foreach (var n in new[] { "SeBackupPrivilege", "SeRestorePrivilege" }) { var p = new TP(); p.C = 1; p.A = 2; if (LookupPrivilegeValueW(null, n, out p.L)) AdjustTokenPrivileges(t, false, ref p, 0, IntPtr.Zero, IntPtr.Zero); } CloseHandle(t);
  }
  void Galt(string s, string hvorfor) { Feilet++; if (Feil.Count < 10) Feil.Add(s.Substring(4) + ": " + hvorfor); }
  void Galt(string s, int e) { Galt(s, new Win32Exception(e).Message); }
  bool Vaar(CommonAce q) { return q != null && q.AceQualifier == AceQualifier.AccessDenied && q.AccessMask == ALT && Array.IndexOf(sider, q.SecurityIdentifier) >= 0; }
  // Lenken selv åpnes, aldri det den peker på. Bare lista over rettigheter røres, og innholdet leses ikke
  void En(string sti, AceFlags flagg, bool topp = false) {
    Sett++; if (ur.ElapsedMilliseconds - sist > 5000) { sist = ur.ElapsedMilliseconds; Console.WriteLine("    " + Sett.ToString("N0") + " filer og mapper så langt"); }
    var h = CreateFileW(sti, 0x60000, 7, IntPtr.Zero, 3, 0x02200000, IntPtr.Zero); if (h == UGYLDIG) { int e = Marshal.GetLastWin32Error(); if (e != 2 && e != 3) Galt(sti, e); return; }
    try {
      int n; GetKernelObjectSecurity(h, 4, null, 0, out n); var b = new byte[n]; if (!GetKernelObjectSecurity(h, 4, b, n, out n)) { Galt(sti, Marshal.GetLastWin32Error()); return; }
      var sd = new RawSecurityDescriptor(b, 0); var a = sd.DiscretionaryAcl; if (a == null) { if (legg) Galt(sti, "har ingen liste over rettigheter, ikke rørt"); return; }
      int har = 0, vaare = 0; foreach (var x in a) if (Vaar(x as CommonAce)) { vaare++; if ((((CommonAce)x).AceFlags & ~AceFlags.Inherited) == flagg) har++; }
      if (legg ? har == sider.Length && vaare == har : vaare == 0) return;
      const ControlFlags ARV = ControlFlags.DiscretionaryAclAutoInherited; bool gammel = (sd.ControlFlags & (ARV | ControlFlags.DiscretionaryAclProtected)) == 0;
      // Eldre filer mangler merking av hvilke regler som er arvet, og Windows regner det ut fra mappa over hver gang. Med en ny regel går ikke regnestykket
      // opp, og arven ser brutt ut. Derfor lagres Windows' eget svar sammen med regelen, før mappa over er endret (Tre tar innholdet først). Tilgangen er den samme.
      if (legg && gammel && vaare == 0 && !topp) {
        IntPtr l, p; if (GetNamedSecurityInfoW(sti, 1, 4, IntPtr.Zero, IntPtr.Zero, out l, IntPtr.Zero, out p) == 0) {
          var v = new byte[GetSecurityDescriptorLength(p)]; Marshal.Copy(p, v, 0, v.Length); LocalFree(p); var vist = new RawSecurityDescriptor(v, 0);
          if (vist.DiscretionaryAcl != null && (vist.ControlFlags & ControlFlags.DiscretionaryAclProtected) == 0) { sd = vist; a = sd.DiscretionaryAcl; sd.SetFlags(sd.ControlFlags | ARV); }
        }
      }
      for (int i = a.Count - 1; i >= 0; i--) if (Vaar(a[i] as CommonAce)) a.RemoveAce(i);
      if (legg) foreach (var s in sider) a.InsertAce(0, new CommonAce(flagg, AceQualifier.AccessDenied, ALT, s, false, null));
      if ((sd.ControlFlags & ARV) != 0) sd.SetFlags(sd.ControlFlags | ControlFlags.DiscretionaryAclAutoInheritRequired); // ellers glemmer Windows merket
      b = new byte[sd.BinaryLength]; sd.GetBinaryForm(b, 0); if (SetKernelObjectSecurity(h, 4, b)) Endret++; else Galt(sti, Marshal.GetLastWin32Error());
    } catch (Exception e) { Galt(sti, e.Message); } finally { CloseHandle(h); }
  }
  public void Nye(string disk) { En(@"\\?\" + disk, NED | AceFlags.InheritOnly, true); } // gjelder bare det som lages øverst på disken senere
  public void Tre(string sti, bool mappe) {
    sti = @"\\?\" + sti; if (!mappe) { En(sti, AceFlags.None); return; } var ko = new Stack<KeyValuePair<string, bool>>(); ko.Push(new KeyValuePair<string, bool>(sti, false));
    while (ko.Count > 0) {
      var k = ko.Pop(); var m = k.Key; if (k.Value) { En(m, NED); continue; } ko.Push(new KeyValuePair<string, bool>(m, true)); // mappa selv kommer etter innholdet
      FD d; var h = FindFirstFileExW(m + @"\*", 1, out d, 0, IntPtr.Zero, 2); if (h == UGYLDIG) { int e = Marshal.GetLastWin32Error(); if (e != 2 && e != 3) Galt(m, e); continue; }
      try {
        do {
          if (d.N == "." || d.N == "..") continue; bool er = (d.A & 0x10) != 0, lenke = (d.A & 0x400) != 0 && (d.Tag & 0x20000000) != 0; var s = m + @"\" + d.N;
          if (er && !lenke) ko.Push(new KeyValuePair<string, bool>(s, false)); else En(s, er ? NED : AceFlags.None);
        } while (FindNextFileW(h, out d));
        int e2 = Marshal.GetLastWin32Error(); if (e2 != 18) Galt(m, e2);
      } finally { FindClose(h); }
    }
  }
} }
'@ }
  function Andre($disk) { @(Get-ChildItem -LiteralPath $disk -Force | Where-Object { $_.FullName -ne $Rot -and $_.Name -notin 'System Volume Information', '$RECYCLE.BIN', 'pagefile.sys', 'swapfile.sys', 'hiberfil.sys', 'DumpStack.log.tmp' }) }
  function Sperr([string[]]$sider, [bool]$paa) {  # alt på datadiskene utenom mappa vår, for bare disse kontoene
    if (-not $sider.Count) { return }
    foreach ($d in Datadisker) {
      $disk = "$($d.DeviceID)\"; if ($d.FileSystem -notin 'NTFS', 'ReFS') { Write-Host "  $disk har filsystemet $($d.FileSystem) og kan ikke stenges." -ForegroundColor Yellow; continue }
      $liste = @(Andre $disk); $alt = @()
      foreach ($x in $liste) {
        if ("$Rot\" -like "$($x.FullName)\*") { Write-Host "  $($x.FullName) inneholder byggemappa og hoppes over." -ForegroundColor Yellow; continue }
        $s = New-Object Venner.Sperr4 $sider, $paa; Write-Host "  $($x.FullName)"; $s.Tre($x.FullName, [bool]($x.PSIsContainer -and -not (($x.Attributes -band [IO.FileAttributes]::ReparsePoint) -and $x.LinkType))); $alt += $s
      }
      $s = New-Object Venner.Sperr4 $sider, $paa; $s.Nye($disk); $alt += $s
      $n = ($alt | Measure-Object Sett -Sum).Sum; $e = ($alt | Measure-Object Endret -Sum).Sum; $f = ($alt | Measure-Object Feilet -Sum).Sum; Write-Host "  ${disk}: $n filer og mapper sett, $e endret, $f lot seg ikke endre."
      $alt | ForEach-Object { $_.Feil } | Select-Object -First 10 | ForEach-Object { Write-Host "    $_" -ForegroundColor Yellow }
    }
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
    $annet = @(Get-ChildItem -LiteralPath $Rot -Force | Where-Object { $_.Name -notin 'tmp', 'verktoy', 'lager', 'claude', 'test', 'signer', 'registrering', 'nedlastet', 'oppsett.log' -and $_.Name -notlike 'gammelt-*' })
    if ($annet.Count) { throw "$Rot har annet innhold ($($annet[0].Name)). Velg en egen mappe." }
  }

  if ($Fjern) {
    StansAlt; Skriv 'Tar bort reglene for kontoene på de andre diskene.'
    $naa = @($Kontoer.Values | ForEach-Object { $u = Get-LocalUser $_ -ErrorAction SilentlyContinue; if ($u) { $u.SID.Value } }); Sperr ([string[]]$naa) $false
    $gamle = @(if (Test-Path "$Rot\registrering\sider") { [IO.File]::ReadAllLines("$Rot\registrering\sider") | Where-Object { $_ -notin $naa } }); if ($gamle.Count) { Sperr ([string[]]$gamle) $false }
    foreach ($t in $Tjenester) {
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
  foreach ($t in $Tjenester) { foreach ($m in $t, "$t\runner", "$t\bruk") { if (ErLenke "$Rot\$m") { throw "$Rot\$m er byttet ut med en lenke. Ingenting er endret. Kjør skriptet med `$env:VENNER_FJERN='1' først, og si fra til Claude." } } }

  Skriv 'Alt er lastet ned og kontrollert. Byggetjenestene er av til skriptet er ferdig.'
  StansAlt
  # --- Kontoene: nytt tilfeldig passord hver gang. Det vises aldri, og bare Windows' oppgaveplanlegger har det. Kontoene er av til alt er på plass.
  $tegn = [char[]](48..57 + 65..90 + 97..122); $rng = [Security.Cryptography.RandomNumberGenerator]::Create(); $PassordT = @{}; $Sid = @{}
  foreach ($t in $Tjenester) {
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
  Mappe $Rot @($Tjenester | ForEach-Object { "(A;;$RX;;;$($Sid[$_]))" })
  Mappe $V @($Tjenester | ForEach-Object { "(A;OICI;$RX;;;$($Sid[$_]))" })
  # Lageret kan «claude» skrive i. Det beholdes bare når det er laget av akkurat disse kontoene
  $eier = "2 $($Sid.claude) $($Sid.test)"; if (-not (Test-Path "$Reg\lager") -or [IO.File]::ReadAllText("$Reg\lager") -ne $eier) { Slett "$Rot\lager" }
  if (-not (Test-Path -LiteralPath "$Rot\lager")) { Mappe "$Rot\lager" @("(A;OICI;$M;;;$($Sid.claude))", "(A;OICI;$RX;;;$($Sid.test))"); [IO.File]::WriteAllText("$Reg\lager", $eier) }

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
$v = Split-Path $PSCommandPath
Get-CimInstance Win32_Process | Where-Object { $_.ExecutablePath -like "$v\*" -and $_.Name -in 'java.exe', 'node.exe', 'python3.exe', 'python.exe' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
function Tom($m) { if ($m -and (Test-Path -LiteralPath $m)) { Get-ChildItem -LiteralPath $m -Force | ForEach-Object { if ($_.PSIsContainer) { cmd /c rd /s /q "\\?\$($_.FullName)" 2>$null } else { cmd /c del /f /q /a "\\?\$($_.FullName)" 2>$null } } } }
Tom $env:GITHUB_WORKSPACE
foreach ($m in 'gradle', 'hjem') { Tom "$b\$m" }; Tom "$b\tmp"
$igjen = @(Get-ChildItem "$b\gradle", "$b\hjem" -Force -ErrorAction SilentlyContinue) + @(if ($env:GITHUB_WORKSPACE) { Get-ChildItem -LiteralPath $env:GITHUB_WORKSPACE -Force -ErrorAction SilentlyContinue })
if ($igjen.Count) { $m = "Fikk ikke tømt mappene: $($igjen.Count) igjen."; if ($etter) { Write-Host $m; exit 1 } else { Stans $m } }
if ($etter -and $env:RUNNER_TEMP -and (Test-Path -LiteralPath $env:RUNNER_TEMP)) { foreach ($x in Get-ChildItem -LiteralPath $env:RUNNER_TEMP -Force | Where-Object Name -notlike '_*') { if ($x.PSIsContainer) { cmd /c rd /s /q "\\?\$($x.FullName)" 2>$null } else { cmd /c del /f /q /a "\\?\$($x.FullName)" 2>$null } } }
foreach ($m in 'gradle', 'hjem', 'tmp') { New-Item -ItemType Directory -Force "$b\$m" | Out-Null }
if (-not $etter -and $env:VENNER_PC -ne 'signer') { foreach ($m in 'gradle', 'hjem') { if (Test-Path "$f\$m") { robocopy "$f\$m" "$b\$m" /E /MT:32 /NFL /NDL /NJH /NJS /NP | Out-Null } } }
[IO.File]::WriteAllText("$b\gradle\gradle.properties", "org.gradle.workers.max=$env:VENNER_KJERNER`norg.gradle.priority=low`norg.gradle.parallel=true`norg.gradle.jvmargs=-Xmx$($env:VENNER_MINNE)g -XX:MaxMetaspaceSize=1g -Dfile.encoding=UTF-8`nkotlin.daemon.jvmargs=-Xmx$($env:VENNER_MINNE)g`n")
Write-Host "Mappene er tømt."; exit 0
'@, $Utf8)
  Copy-Item "$V\tom.ps1" "$V\tom-etter.ps1" -Force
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
  $s = { param($p) $p -replace '\\', '/' }; $kjerner = [Environment]::ProcessorCount; $minne = [Math]::Max(3, [Math]::Min(12, [int][Math]::Floor((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 4GB))); $kode = $null; $RegFiler = '.runner', '.credentials', '.credentials_rsaparams'
  $sti = @("$V\git\bin", "$V\git\cmd", "$V\git\usr\bin", "$V\jq", "$V\node", "$V\python\tools", "$V\jdk\bin", "$V\gradle\bin", "$env:windir\system32", $env:windir, "$env:windir\System32\WindowsPowerShell\v1.0") -join ';'
  foreach ($t in $Tjenester) {
    Skriv "Byggetjenesten venner-$t"; $R = "$Rot\$t\runner"; $B = "$Rot\$t\bruk"; $N = "$Rot\tmp\runner-$t"; $K = "$Reg\$t"; Slett "$Rot\$t"; PakkUt $RunnerZip $N
    if ($NyKobling) { Slett $K }
    if (@($RegFiler | Where-Object { Test-Path -LiteralPath "$K\$_" }).Count -eq 3) { foreach ($x in $RegFiler) { [IO.File]::Copy("$K\$x", "$N\$x", $true) } }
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
      VENNER_PC = $t; VENNER_BRUK = $B; VENNER_LAGER = "$Rot\lager"; VENNER_KJERNER = "$kjerner"; VENNER_MINNE = "$minne"; ANDROID_HOME = "$V\android"; ANDROID_SDK_ROOT = "$V\android"; ANDROID_USER_HOME = "$B\hjem\.android"; JAVA_HOME = "$V\jdk"
      GRADLE_USER_HOME = "$B\gradle"; npm_config_cache = "$B\tmp\npm"; TEMP = "$B\tmp"; TMP = "$B\tmp"; HOME = (& $s "$B\hjem"); USERPROFILE = "$B\hjem"
      APPDATA = "$B\hjem"; LOCALAPPDATA = "$B\hjem"; JAVA_TOOL_OPTIONS = "-Duser.home=$(& $s "$B\hjem")"; PYTHONUTF8 = '1'
      PSExecutionPolicyPreference = 'Bypass' # vanlig Windows nekter ellers å kjøre skript, også tømmingen av mappene
      ACTIONS_RUNNER_HOOK_JOB_STARTED = $(if ($t -eq 'signer') { "$V\vokter.ps1" } else { "$V\tom.ps1" }); ACTIONS_RUNNER_HOOK_JOB_COMPLETED = "$V\tom-etter.ps1"
    }
    [IO.File]::WriteAllText("$N\.env", (($env_.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join "`n") + "`n")
    [IO.File]::WriteAllText("$N\.path", $sti)
    Mappe "$Rot\$t" @("(A;OICI;$RX;;;$($Sid[$t]))"); $egen = "(A;OICIIO;$M;;;$($Sid[$t]))", "(A;;0x1201bf;;;$($Sid[$t]))" # alt i mappa, men ikke å slette selve mappa
    Mappe $B $egen; foreach ($x in 'gradle', 'hjem', 'tmp') { New-Item -ItemType Directory "$B\$x" | Out-Null }
    [IO.Directory]::Move($N, $R); Mappe $R $egen; Kjor icacls @("$R\*", '/reset', '/T', '/C', '/Q') # nettopp pakket ut, og kontoen er av
    # Det tjenesten starter. Alt fra forrige gang tømmes først. run.cmd oppdaterer seg selv og starter på nytt av seg selv.
    $start = "@echo off`r`nchcp 65001 >nul`r`n" + (($env_.GetEnumerator() | ForEach-Object { "set `"$($_.Key)=$($_.Value)`"" }) -join "`r`n") + "`r`nset `"PATH=$sti`"`r`nif exist `"$R\_work`" rd /s /q `"$R\_work`"`r`npowershell -NoProfile -ExecutionPolicy Bypass -File `"$V\tom.ps1`" > `"$B\oppstart.log`" 2>&1 || exit /b 1`r`ncd /d `"$R`"`r`ncall run.cmd >> `"$B\oppstart.log`" 2>&1`r`n"
    [IO.File]::WriteAllText("$Rot\$t\start.cmd", $start, (New-Object Text.UTF8Encoding $false))
  }

  # --- Sperrene på de andre diskene, og så prøves alt som hver av kontoene. Holder ikke skillet mellom kontoene, starter ingenting.
  $disker = @(Datadisker); foreach ($d in $disker) { if ($d.FileSystem -in 'NTFS', 'ReFS') { foreach ($t in $Tjenester) { [Venner.Sikring3]::Topp("$($d.DeviceID)\", $Sid[$t], $true, ($Rot -like "$($d.DeviceID)\*")) } } }
  Skriv 'Stenger det andre på datadiskene for de tre kontoene, og bare dem. Dine egne rettigheter endres ikke. Store mapper kan ta noen minutter. Kan avbrytes og kjøres på nytt.'
  $Kjent = @(if (Test-Path "$Reg\sider") { [IO.File]::ReadAllLines("$Reg\sider") }) + @($Tjenester | ForEach-Object { $Sid[$_] }) | Select-Object -Unique; [IO.File]::WriteAllLines("$Reg\sider", [string[]]$Kjent) # så reglene kan fjernes selv om en konto er slettet
  Sperr ([string[]]@($Tjenester | ForEach-Object { $Sid[$_] })) $true
  foreach ($t in $Tjenester) { Enable-LocalUser $Kontoer[$t] }
  $topp = @($disker | ForEach-Object { "$($_.DeviceID)\" }); $under = @($topp + "$env:SystemDrive\" | ForEach-Object { Get-ChildItem -LiteralPath $_ -Directory -Force -ErrorAction SilentlyContinue } | Where-Object { $_.FullName -ne $Rot -and "$Rot\" -notlike "$($_.FullName)\*" -and $_.FullName -notin $env:windir, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData, (Split-Path $env:PUBLIC) -and $_.Name -notin 'System Volume Information', '$Recycle.Bin' -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } | ForEach-Object FullName)
  $apne = @{}; $brudd = @()
  foreach ($t in $Tjenester) {
    $stengt = @("$Rot\tmp", "$Rot\nedlastet", $Reg, $env:USERPROFILE) + @($Tjenester | Where-Object { $_ -ne $t } | ForEach-Object { "$Rot\$_\runner"; "$Rot\$_\bruk" }) + $(if ($t -eq 'signer') { "$Rot\lager" })
    $lesbar = @($V, "$Rot\$t") + @(for ($x = $Rot; $x; $x = Split-Path $x) { $x }) + $(if ($t -eq 'test') { "$Rot\lager" }); $egne = "$Rot\$t\runner", "$Rot\$t\bruk\tmp"; $alt = [string[]](@($stengt) + $lesbar + $egne + $topp + $under | Where-Object { $_ })
    $svar = [Venner.Sikring3]::Prov($Kontoer[$t], $PassordT[$t], $alt)
    for ($i = 0; $i -lt $alt.Count; $i++) {
      $x = $alt[$i]; $r = $svar[$i]
      if ($stengt -contains $x) { if ($r -ne 0) { $brudd += "venner-$t når $x" } } elseif ($lesbar -contains $x) { if ($r -ne 1) { $brudd += "venner-$t har feil tilgang til $x ($r)" } }
      elseif ($egne -contains $x) { if ($r -ne 3) { $brudd += "venner-$t når ikke sin egen $x ($r)" } } elseif ($r -gt 0) { $apne[$x] = $apne[$x] -bor $r }
    }
  }
  if ($brudd.Count) { foreach ($k in $Kontoer.Values) { Disable-LocalUser $k }; $brudd | Out-Host; throw 'Kontoene er ikke skilt godt nok. Ingenting er startet. Send Claude det som står over.' }
  Skriv 'Prøvd som hver av de tre kontoene: de når ikke hverandre, kan ikke endre verktøyene og når ikke brukermappa di.'
  $aapenTopp = @($topp | Where-Object { $apne[$_] }); $lukket = @($topp | Where-Object { -not $apne[$_] })
  $lukket = @($lukket | Where-Object { $_ -ne "$($Rot.Substring(0, 2))\" }); Write-Host "På $($Rot.Substring(0, 2)) kan de se navnene øverst (GitHubs byggetjeneste krever det), men ikke åpne noe eller legge noe der."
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
  $PassordT.Clear()
  if ($Prove) { Skriv "Klar til prøve i $Rot"; return }
  foreach ($t in $Tjenester) { Start-ScheduledTask -TaskName "Venner $t" }
  for ($i = 0; $i -lt 60; $i++) {
    Start-Sleep 2
    $oppe = @($Tjenester | Where-Object { $m = "$Rot\$_\runner\*"; Get-CimInstance Win32_Process -Filter "Name='Runner.Listener.exe'" | Where-Object { $_.ExecutablePath -like $m } })
    if ($oppe.Count -ne 3) { $paaRad = 0 } elseif (++$paaRad -ge 5) { Write-Host "`nFERDIG. Alle tre byggetjenestene kjører og starter av seg selv sammen med PC-en." -ForegroundColor Green; return }
  }
  foreach ($t in $Tjenester | Where-Object { $_ -notin $oppe }) {  # hvorfor, rett på skjermen
    $o = Get-ScheduledTaskInfo -TaskName "Venner $t" -ErrorAction SilentlyContinue; Write-Host "`nvenner-$t startet ikke (oppgaven svarte $($o.LastTaskResult)):" -ForegroundColor Yellow
    Get-Content -LiteralPath "$Rot\$t\bruk\oppstart.log" -Tail 12 -ErrorAction SilentlyContinue | Out-Host
  }
  throw "Bare $($oppe.Count) av 3 byggetjenester startet. Send Claude det som står over."
}
