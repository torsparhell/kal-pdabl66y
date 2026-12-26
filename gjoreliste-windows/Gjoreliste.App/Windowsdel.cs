using System.Runtime.InteropServices;
using Microsoft.Win32;
using Microsoft.Windows.AppNotifications;
using Microsoft.Windows.AppNotifications.Builder;

namespace Gjoremal;

/// <summary>Lenken gjoreliste://task/ID. Registreres bare for denne brukeren, og bare i den installerte appen.</summary>
internal static class Lenkemottak
{
    public static void Registrer()
    {
        if (Program.Prove || !UpdateService.Felles.ErInstallert || Environment.ProcessPath is not string exe) return;
        try
        {
            using RegistryKey k = Registry.CurrentUser.CreateSubKey(@"Software\Classes\gjoreliste");
            k.SetValue("", "URL:Gjøremål");
            k.SetValue("URL Protocol", "");
            using RegistryKey ikon = k.CreateSubKey("DefaultIcon");
            ikon.SetValue("", "\"" + exe + "\",0");
            using RegistryKey kommando = k.CreateSubKey(@"shell\open\command");
            kommando.SetValue("", "\"" + exe + "\" \"%1\"");
        }
        catch (Exception feil) { Logg.Feil("Registrere gjoreliste-lenken", feil); }
    }

    /// <summary>Tas bort når appen avinstalleres, men bare når den peker på denne appen.</summary>
    public static void Fjern()
    {
        const string Nokkel = @"Software\Classes\gjoreliste";
        using RegistryKey? kommando = Registry.CurrentUser.OpenSubKey(Nokkel + @"\shell\open\command");
        if (Environment.ProcessPath is string exe && (kommando?.GetValue("") as string)?.Contains(exe, StringComparison.OrdinalIgnoreCase) == true)
            Registry.CurrentUser.DeleteSubKeyTree(Nokkel, false);
    }
}

/// <summary>Lenken til Almanakk for Windows. Vises bare når Almanakk er registrert på PC-en.</summary>
internal static class Almanakk
{
    public static bool Finnes => Program.Prove || HarApp("almanakk");

    public static bool HarApp(string protokoll)
    {
        try
        {
            using RegistryKey? k = Registry.ClassesRoot.OpenSubKey(protokoll);
            return k?.GetValue("URL Protocol") != null;
        }
        catch (Exception feil) when (feil is System.Security.SecurityException or UnauthorizedAccessException or IOException) { return false; }
    }

    /// <summary>Samme lenke som Mac-appen bruker.</summary>
    public static Uri Lenke(string dag, Oppgave t) =>
        new("almanakk://forslag?dato=" + Uri.EscapeDataString(dag) + "&tittel=" + Uri.EscapeDataString(Tekst.UtenTody(t.Tittel).Tittel) + "&id=" + Uri.EscapeDataString(t.Id));
}

/// <summary>
/// Windows-varsler med «Gjort» og «Ikke nå». De som skal komme senere, settes av mens appen går, også når den ligger i kurven.
/// </summary>
internal sealed class Varsler
{
    private readonly Motor _m;
    private readonly bool _paa;
    private readonly Dictionary<string, Action> _senere = new();

    public Varsler(Motor m, Action<string> aapne)
    {
        _m = m;
        if (!UpdateService.Felles.ErInstallert) return;
        try
        {
            if (!AppNotificationManager.IsSupported()) return;
            AppNotificationManager.Default.NotificationInvoked += (_, e) => Appvert.PaaVinduet("Varsel", () =>
            {
                if (!e.Arguments.TryGetValue("oppgave", out string? id)) return;
                if (e.Arguments.TryGetValue("knapp", out string? knapp)) { Trykk(id, knapp); return; }
                Appvert.HentFram();
                aapne(id);
            });
            AppNotificationManager.Default.Register("Gjøremål", new Uri(Path.Combine(AppContext.BaseDirectory, "Assets", "Gjoremal.ico")));
            _paa = true;
        }
        catch (Exception feil) { Logg.Feil("Varsler", feil); return; }
        m.VarselEndret += Endret;
        foreach (Varsel v in m.Varsler()) Endret(v);
    }

    /// <summary>Startet trykket appen, kan oppgaven være nyere enn det som ligger på PC-en: da hentes lista først.</summary>
    private void Trykk(string id, string knapp) => Skall.Kjor("Varsel", async () =>
    {
        if (_m.Finn(id) == null) await _m.LastAsync();
        _m.VarselTrykk(id, knapp);
    });

    private void Endret(Varsel v)
    {
        if (_senere.Remove(v.OppgaveId, out Action? avlys)) avlys();
        if (v.Naar is not DateTimeOffset naar) { Fjern(v.OppgaveId); return; }
        double sek = (naar - _m.Tid.Naa).TotalSeconds;
        if (sek > 20 * 86400) return; // settes opp igjen ved neste oppstart
        if (sek <= 0) { if (sek > -3600) Vis(v); return; }
        _senere[v.OppgaveId] = Bevegelse.Om(sek, () => { _senere.Remove(v.OppgaveId); Vis(v); });
    }

    private void Vis(Varsel v)
    {
        if (!_paa) return;
        try
        {
            AppNotification n = new AppNotificationBuilder().AddArgument("oppgave", v.OppgaveId).AddText(v.Tittel).AddText(v.Tekst)
                .AddButton(new AppNotificationButton("Gjort").AddArgument("oppgave", v.OppgaveId).AddArgument("knapp", "gjort"))
                .AddButton(new AppNotificationButton("Ikke nå").AddArgument("oppgave", v.OppgaveId).AddArgument("knapp", "ikkenaa")).BuildNotification();
            n.Tag = Merkelapp(v.OppgaveId);
            AppNotificationManager.Default.Show(n);
        }
        catch (Exception feil) { Logg.Feil("Vise varsel", feil); }
    }

    private static string Merkelapp(string id) => id.Length <= 64 ? id : id[^64..];

    private async void Fjern(string id)
    {
        try { if (_paa) await AppNotificationManager.Default.RemoveByTagAsync(Merkelapp(id)); }
        catch (Exception feil) { Logg.Feil("Fjerne varsel", feil); }
    }
}

/// <summary>Tallet på oppgavelinja: hvor mange som er igjen til dagsmålet. Aldri hele bunken.</summary>
internal static class Merke
{
    private static int _vist = -1;
    private static ITaskbarList3? _linje;

    /// <summary>Oppgavelinja lager en ny knapp når vinduet vises igjen, uten tallet. Neste Sett tegner det på nytt.</summary>
    public static void Glem() => _vist = -1;

    public static void Sett(int n)
    {
        if (n == _vist || Appvert.Vindushandtak == IntPtr.Zero) return;
        _vist = n;
        IntPtr ikon = IntPtr.Zero;
        try
        {
            if (_linje == null) { _linje = (ITaskbarList3)new TaskbarList(); _linje.HrInit(); }
            if (n > 0) ikon = Tegn(n > 99 ? "99" : n.ToString());
            _linje.SetOverlayIcon(Appvert.Vindushandtak, ikon, n > 0 ? n + " igjen til dagsmålet" : null);
        }
        catch (Exception feil) { Logg.Feil("Tallet på oppgavelinja", feil); }
        finally { if (ikon != IntPtr.Zero) DestroyIcon(ikon); }
    }

    /// <summary>En grønn sirkel med hvitt tall.</summary>
    private static IntPtr Tegn(string tekst)
    {
        const int N = 32;
        var hode = new BITMAPINFOHEADER { biSize = 40, biWidth = N, biHeight = -N, biPlanes = 1, biBitCount = 32 };
        IntPtr dc = CreateCompatibleDC(IntPtr.Zero), farge = CreateDIBSection(dc, ref hode, 0, out IntPtr punkter, IntPtr.Zero, 0), maske = CreateBitmap(N, N, 1, 1, IntPtr.Zero);
        IntPtr skrift = CreateFontW(tekst.Length > 1 ? -19 : -23, 0, 0, 0, 700, 0, 0, 0, 0, 0, 0, 4, 0, "Segoe UI");
        IntPtr gBilde = SelectObject(dc, farge), gSkrift = SelectObject(dc, skrift);
        try
        {
            SetTextColor(dc, 0xFFFFFF);
            SetBkMode(dc, 1);
            var r = new RECT { Right = N, Bottom = N - 1 };
            DrawTextW(dc, tekst, -1, ref r, 0x1 | 0x4 | 0x20);
            GdiFlush();
            var px = new int[N * N];
            Marshal.Copy(punkter, px, 0, px.Length);
            for (int i = 0; i < px.Length; i++)
            {
                double t = ((px[i] >> 8) & 255) / 255.0, d = Math.Sqrt(Math.Pow(i % N - 15.5, 2) + Math.Pow(i / N - 15.5, 2)), a = Math.Clamp(16 - d, 0, 1);
                int K(int g) => (int)((g + (255 - g) * t) * a);
                px[i] = (int)(a * 255) << 24 | K(0x1D) << 16 | K(0x9E) << 8 | K(0x75);
            }
            Marshal.Copy(px, 0, punkter, px.Length);
            var info = new ICONINFO { fIcon = true, hbmColor = farge, hbmMask = maske };
            return CreateIconIndirect(ref info);
        }
        finally
        {
            SelectObject(dc, gBilde);
            SelectObject(dc, gSkrift);
            foreach (IntPtr o in new[] { farge, maske, skrift }) DeleteObject(o);
            DeleteDC(dc);
        }
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct BITMAPINFOHEADER { public int biSize, biWidth, biHeight; public short biPlanes, biBitCount; public int biCompression, biSizeImage, biXPelsPerMeter, biYPelsPerMeter, biClrUsed, biClrImportant; }
    [StructLayout(LayoutKind.Sequential)]
    private struct RECT { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)]
    private struct ICONINFO { [MarshalAs(UnmanagedType.Bool)] public bool fIcon; public int xHotspot, yHotspot; public IntPtr hbmMask, hbmColor; }

    [DllImport("gdi32")] private static extern IntPtr CreateCompatibleDC(IntPtr dc);
    [DllImport("gdi32")] private static extern IntPtr CreateDIBSection(IntPtr dc, ref BITMAPINFOHEADER i, uint bruk, out IntPtr punkter, IntPtr del, uint fra);
    [DllImport("gdi32")] private static extern IntPtr CreateBitmap(int b, int h, uint plan, uint bit, IntPtr data);
    [DllImport("gdi32", CharSet = CharSet.Unicode)] private static extern IntPtr CreateFontW(int h, int b, int e, int o, int tykk, uint k, uint u, uint s, uint sett, uint p, uint kl, uint kv, uint f, string navn);
    [DllImport("gdi32")] private static extern IntPtr SelectObject(IntPtr dc, IntPtr o);
    [DllImport("gdi32")] private static extern bool DeleteObject(IntPtr o);
    [DllImport("gdi32")] private static extern bool DeleteDC(IntPtr dc);
    [DllImport("gdi32")] private static extern uint SetTextColor(IntPtr dc, uint farge);
    [DllImport("gdi32")] private static extern int SetBkMode(IntPtr dc, int modus);
    [DllImport("gdi32")] private static extern bool GdiFlush();
    [DllImport("user32", CharSet = CharSet.Unicode)] private static extern int DrawTextW(IntPtr dc, string t, int n, ref RECT r, uint f);
    [DllImport("user32")] private static extern IntPtr CreateIconIndirect(ref ICONINFO i);
    [DllImport("user32")] private static extern bool DestroyIcon(IntPtr i);

    [ComImport, Guid("56FDF344-FD6D-11d0-958A-006097C9A090")]
    private class TaskbarList { }

    [ComImport, Guid("ea1afb91-9e28-4b86-90e9-9e9f8a5eefaf"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface ITaskbarList3
    {
        void HrInit();
        void AddTab(IntPtr h);
        void DeleteTab(IntPtr h);
        void ActivateTab(IntPtr h);
        void SetActiveAlt(IntPtr h);
        void MarkFullscreenWindow(IntPtr h, [MarshalAs(UnmanagedType.Bool)] bool f);
        void SetProgressValue(IntPtr h, ulong a, ulong b);
        void SetProgressState(IntPtr h, int f);
        void RegisterTab(IntPtr a, IntPtr b);
        void UnregisterTab(IntPtr a);
        void SetTabOrder(IntPtr a, IntPtr b);
        void SetTabActive(IntPtr a, IntPtr b, uint c);
        void ThumbBarAddButtons(IntPtr h, uint n, IntPtr k);
        void ThumbBarUpdateButtons(IntPtr h, uint n, IntPtr k);
        void ThumbBarSetImageList(IntPtr h, IntPtr l);
        void SetOverlayIcon(IntPtr h, IntPtr ikon, [MarshalAs(UnmanagedType.LPWStr)] string? tekst);
    }
}
