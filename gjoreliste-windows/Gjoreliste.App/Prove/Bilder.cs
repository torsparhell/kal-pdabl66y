namespace Gjoremal.Prove;

/// <summary>«--bilde side fil»: åpner en side med prøvedata, tar bilde av vinduet og avslutter. Vinduet tar aldri fokus.</summary>
internal static class Bilder
{
    /// <summary>Lista en side starter i.</summary>
    public static string Liste(string side) => side switch
    {
        "husarbeid" or "senere" or "lagtbort" or "venter" or "gjort" or "handle" => side, "tomhandle" => "handle", "prosjekt" => "p:helse", _ => "idag",
    };

    private static string[] Args => Environment.GetCommandLineArgs();
    private static double Tall(string navn, double ellers) => Array.IndexOf(Args, navn) is >= 0 and var i && i + 1 < Args.Length && double.TryParse(Args[i + 1], out double v) ? v : ellers;

    public static void VisUtenFokus(Skall s) => s.DispatcherQueue.TryEnqueue(() =>
    {
        Window v = Appvert.Vindu!;
        AldriAktivt(v);
        double k = Vindusplass.Skala(v);
        v.AppWindow.MoveAndResize(new((int)-6000, 100, (int)(Tall("--bredde", 1100) * k), (int)(Tall("--hoyde", 800) * k)));
        v.AppWindow.IsShownInSwitchers = false;
        v.AppWindow.Show(false);
    });

    [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")]
    private static extern nint HentStil(nint vindu, int nr);

    [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW")]
    private static extern nint SettStil(nint vindu, int nr, nint verdi);

    [System.Runtime.InteropServices.DllImport("user32.dll")]
    private static extern nint GetForegroundWindow();

    /// <summary>WS_EX_NOACTIVATE: lukker Tor et annet vindu imens, skal ikke Windows gjøre dette til det aktive.</summary>
    private static void AldriAktivt(Window vindu)
    {
        const int UtvidetStil = -20, AldriAktiver = 0x08000000;
        nint v = WinRT.Interop.WindowNative.GetWindowHandle(vindu);
        SettStil(v, UtvidetStil, HentStil(v, UtvidetStil) | AldriAktiver);
        vindu.Activated += (_, _) => { if (GetForegroundWindow() == v) Logg.Info("Prøvevinduet ble det aktive vinduet"); };
    }

    public static async Task VisAsync(Skall s, string side, string? fil)
    {
        try
        {
            for (int i = 0; i < 100 && (s.Motor.Laster || (s.Motor.Innlogget && s.Motor.Oppgaver.Count == 0)); i++) await Task.Delay(50);
            await Task.Delay(300);
            await AapneAsync(s, side);
            if (side == "selvtest" && fil != null) await File.WriteAllLinesAsync(fil + ".txt", Selvtest.Svar);
            if (fil == null) return;
            await Task.Delay((int)Tall("--vent", 1200));
            if (Tall("--rull", 0) is > 0 and var y)
            {
                Finn(s.Oppe?.Innhold ?? s.Liste.Rulleflate)?.ChangeView(null, y, null, true);
                await Task.Delay(400);
            }
            Skjermfangst.Bilde b = await Skjermfangst.TaAsync(Appvert.Vindu!) ?? throw new InvalidOperationException("Fikk ikke tatt bilde av vinduet.");
            Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(fil))!);
            await File.WriteAllBytesAsync(fil, b.Jpeg);
        }
        catch (Exception feil)
        {
            Logg.Feil("Prøvebilde", feil);
            if (fil != null) await File.WriteAllTextAsync(fil + ".feil.txt", feil.ToString());
            Environment.ExitCode = 1;
        }
        if (fil != null) Appvert.Avslutt();
    }

    private static ScrollViewer? Finn(FrameworkElement e) => e as ScrollViewer;

    private static async Task AapneAsync(Skall s, string side)
    {
        Motor m = s.Motor;
        switch (side)
        {
            case "oppgave": s.AapneOppgave("t-tannlege"); break;
            case "oppgave-tale": s.AapneOppgave("t-tannlege"); await Task.Delay(300); await s.SiAsync("Hev prioriteten"); break;
            case "oppgave-hjelp": s.AapneOppgave("t-tannlege"); await Task.Delay(200); Trykk(s, "Hjelp meg med denne"); break;
            case "oppgave-kilde": s.AapneOppgave("t-tannlege"); await Task.Delay(200); TrykkStart(s, "Fra "); break;
            case "oppgave-rediger": s.AapneOppgave("t-tannlege"); await Task.Delay(200); Trykk(s, "Endre notatet"); break;
            case "oppgave-poeng": s.AapneOppgave("t-tannlege"); await Task.Delay(200); TrykkStart(s, "Poeng:"); break;
            case "oppgave-utkast": s.AapneOppgave("t-utleier"); m.EndreTekst("t-utleier", "Send utkastet til utleieren om nøkkelen", "Han lurer på når ekstranøkkelen kan leveres tilbake.", false); s.Tilbake(); s.AapneOppgave("t-utleier"); break;
            case "oppgave-gjort": s.AapneOppgave("g1"); break;
            case "oppgave-lang" or "lange": s.AapneOppgave("t-lang"); break;
            case "avtale": s.AapneOppgave("t-mote"); break;
            case "avtale-lista": m.VeksleApen("t-mote"); s.Liste.Topp.Soketekst = "møtet med"; break;
            case "kort": m.VeksleApen("t-bod-s2"); break;
            case "si": m.VeksleApen("t-posten"); break;
            case "si-oppgave": case "sijobber": s.AapneOppgave("t-posten"); break;
            case "tale": await s.SiAsync("Ny oppgave kjøp batterier"); break;
            case "tale-ukjent": s.AapneOppgave("t-tannlege"); s.Tilbake(); s.Liste.FjernValg(); await s.SiAsync("ikke nå"); break;
            case "sok": s.Liste.Sok("bestill"); break;
            case "ny": s.AapneNy(); break;
            case "sortering": s.AapneSortering(); break;
            case "sortering-ferdig": s.AapneSortering(); foreach (VirtualKey k in new[] { VirtualKey.Right, VirtualKey.Left, VirtualKey.Down, VirtualKey.Right }) s.Oppe!.Tast(k, false, false, false, false); break;
            case "innstillinger": s.AapneInnstillinger(); break;
            case "innstillinger-uka": await m.HentUkeAsync(m.IDag); s.Aapne(new InnstillingerSide(s, "uke")); break;
            case "innstillinger-spill": s.Aapne(new InnstillingerSide(s, "spill")); break;
            case "innstillinger-historikk": s.Aapne(new InnstillingerSide(s, "historikk")); break;
            case "innstillinger-konto": s.Aapne(new InnstillingerSide(s, "konto")); break;
            case "innstillinger-stemme": s.Aapne(new InnstillingerSide(s, "stemme")); break;
            case "innstillinger-om": s.Aapne(new InnstillingerSide(s, "om")); break;
            case "claude": ClaudeSide.Start(s); break;
            case "pausespill": s.Aapne(new PausespillSide(s)); break;
            case "2048": s.Aapne(new Side2048(s)); for (int i = 0; i < 60; i++) s.Oppe!.Tast(new[] { VirtualKey.Left, VirtualKey.Down, VirtualKey.Right, VirtualKey.Down }[i % 4], false, false, false, false); break;
            case "miner": { s.Aapne(new MineSide(s)); s.Oppe!.Vist(); await Task.Delay(300); Trykk(s, "Rad 5, kolonne 5: lukket"); await Task.Delay(100); s.Oppe.Tast(VirtualKey.F, false, false, false, false); break; }
            case "sudoku": s.Aapne(new SudokuSide(s)); break;
            case "brikker": s.Aapne(new BrikkeSide(s)); break;
            case "ordet": s.Aapne(new OrdetSide(s)); foreach (char c in "storm\nlinje\nha") s.Oppe!.Tast(c == '\n' ? VirtualKey.Enter : VirtualKey.A + (c - 'a'), false, false, false, false); break;
            case "utlogget": await m.LoggUtAsync(true); break;
            case "feil": Feilbanner.Vis("Gjøremål", "HTTP 503", "Serveren svarer ikke akkurat nå. Det du gjør, lagres på PC-en.", () => Task.CompletedTask); break;
            case "nesten": break;
            case "nadd-na": s.Kryss("t-posten"); break;
            case "menyen": break;
            case "mote": await m.TikkAsync(); break;
            case "mote-vist": await m.TikkAsync(); await Task.Delay(200); TrykkStart(s, "Vis 2 hjemmeting"); break;
            case "avvist": m.NyOppgave("Ringe legen om resepten"); break;
            case "angre-tomt": await s.SiAsync("angre"); break;
            case "husk-aapen": s.AapneOppgave("t-tannlege"); await Task.Delay(200); await s.SiAsync("husk å ta med kvitteringen"); break;
            case "finn-aapen": s.AapneOppgave("t-tannlege"); await Task.Delay(200); await s.SiAsync("finn bestill"); break;
            case "handle-tale": s.AapneOppgave("t-tannlege"); await Task.Delay(200); await s.SiAsync("handle tannkrem og såpe"); break;
            case "selvtest": await Selvtest.KjorAsync(s); break;
        }
    }

    private static void Trykk(Skall s, string navn) => Klikk(s, b => AutomationProperties.GetName(b) == navn);
    private static void TrykkStart(Skall s, string navn) => Klikk(s, b => AutomationProperties.GetName(b).StartsWith(navn, StringComparison.Ordinal));

    private static void Klikk(DependencyObject rot, Func<Button, bool> passer)
    {
        if (Sok(rot) is not Button b) throw new InvalidOperationException("Fant ikke knappen.");
        new Microsoft.UI.Xaml.Automation.Peers.ButtonAutomationPeer(b).Invoke();
        Button? Sok(DependencyObject e)
        {
            if (e is Button b && passer(b)) return b;
            for (int i = 0; i < VisualTreeHelper.GetChildrenCount(e); i++) if (Sok(VisualTreeHelper.GetChild(e, i)) is Button t) return t;
            return null;
        }
    }
}
