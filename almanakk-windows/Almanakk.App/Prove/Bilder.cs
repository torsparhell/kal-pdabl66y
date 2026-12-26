namespace Almanakk.Skjerm.Prove;

/// <summary>«--bilde»: åpner en side med prøvedata, tar bilde av vinduet og avslutter. «alle» tar alle sidene til en mappe.</summary>
internal static class Bilder
{
    private static readonly Dictionary<string, Func<Skall, Task>> Sider = new()
    {
        ["maaned"] = _ => Task.CompletedTask,
        ["maaned-neste"] = s => { s.Motor.Navigasjon.Bla(1); return Task.CompletedTask; },
        ["uke"] = s => { s.Motor.Navigasjon.Visning = Visning.Uke; return Task.CompletedTask; },
        ["uke-travel"] = s => { s.Motor.Navigasjon.GaaTil(Provedata.D(29)); s.Motor.Navigasjon.Visning = Visning.Uke; return Task.CompletedTask; },
        ["dag"] = s => { s.Motor.Navigasjon.Visning = Visning.Dag; return Task.CompletedTask; },
        ["liste"] = s => { s.Motor.Navigasjon.Visning = Visning.Liste; return Task.CompletedTask; },
        ["sok"] = s => { s.Sok("møte"); return Task.Delay(800); },
        ["meny"] = s => { s.VisOver(s.Hoved.Meny!.TilBilde()); return Task.CompletedTask; },
        ["hendelse"] = s => Hendelse(s, "styremote"),
        ["hendelse-ny-info"] = s => Hendelse(s, "regnskap"),
        ["hendelse-tpo"] = s => Hendelse(s, "endretvakt"),
        ["stemme"] = async s => { await Hendelse(s, "styremote"); await s.LatSomSagt("Lunsj med Per i morgen halv ett"); },
        ["stemme-usikker"] = s => s.LatSomSagt("Middag på lørdag klokka sju"),
        ["stemme-flytt"] = s => s.LatSomSagt("Flytt regnskapsmøtet til fredag"),
        ["stemme-ukjent"] = s => s.LatSomSagt("Bananer og blåbær"),
        ["stemme-inviter"] = s => s.LatSomSagt("Inviter Kari til lunsj i morgen klokka tolv"),
        ["hurtigfelt"] = s => { s.AapneHurtig("Styremøte fredag kl 18–20 på Folkets hus /jobb"); return Task.CompletedTask; },
        ["skjema"] = s => { s.NyttSkjema(new() { Tittel = "", Start = Provedata.D(15, 12), Slutt = Provedata.D(15, 13) }); return Task.CompletedTask; },
        ["skjema-rediger"] = async s => { s.Rediger(Finn(s, "regnskap")); await Task.Delay(600); },
        ["skjema-serie"] = async s => { s.Rediger(Finn(s, "trening")); await Task.Delay(600); await Bunn(s); },
        ["valg-send"] = async s => { s.Rediger(Finn(s, "regnskap")); await Task.Delay(600); s.Lagre(); },
        ["valg-flytt"] = s => { s.Flytt(Finn(s, "regnskap"), Provedata.D(22, 13)); return Task.CompletedTask; },
        ["valg-slett"] = async s => { await Hendelse(s, "regnskap"); s.Slett(Finn(s, "regnskap")); },
        ["dupliser"] = s => { s.Dupliser(Finn(s, "styremote")); return Task.CompletedTask; },
        ["undersokelse"] = s => { s.AapneUndersokelse(s.Motor.Forslag.Alle.First(f => f.Aapen)); return Task.CompletedTask; },
        ["undersokelse-avgjort"] = s => { s.AapneUndersokelse(s.Motor.Forslag.Alle.First(f => f.Avgjort)); return Task.CompletedTask; },
        ["ny-undersokelse-1"] = s => { Ny(s, 0); return Task.CompletedTask; },
        ["ny-undersokelse-2"] = s => { Ny(s, 1); return Task.CompletedTask; },
        ["ny-undersokelse-3"] = s => { Ny(s, 2); return Task.CompletedTask; },
        ["ny-undersokelse-ferdig"] = s => Ny(s, 2).LagAsync(),
        ["innstillinger-kontoer"] = s => Innstilling(s, "Kontoer"), ["innstillinger-kalendere"] = s => Innstilling(s, "Kalendere"), ["innstillinger-generelt"] = s => Innstilling(s, "Generelt"),
        ["innstillinger-synk"] = s => Innstilling(s, "Synk"), ["innstillinger-stemme"] = s => Innstilling(s, "Stemme"),
        ["utskrift"] = s => { s.SkrivUt(); return Task.CompletedTask; },
        ["utskrift-dag"] = s => { s.Motor.Navigasjon.GaaTil(Provedata.D(29)); s.Motor.Navigasjon.Visning = Visning.Dag; s.SkrivUt(); return Task.CompletedTask; },
        ["kurv"] = s => { var k = new KurvVindu(s).Bygg(); k.Width = 400; k.Height = 660; k.HorizontalAlignment = HorizontalAlignment.Right; k.VerticalAlignment = VerticalAlignment.Bottom; s.VisOver(new Border { Child = k, BorderBrush = Ui.P(Ui.Kant), BorderThickness = new(1), HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Bottom, Margin = new(0, 0, 12, 12) }); return Task.CompletedTask; },
        ["feil"] = s => { s.Motor.Lager.MeldFeil("Google svarte ikke. Endringen ligger klar og sendes senere."); return Task.CompletedTask; },
        ["loggut"] = async s => { Selvtest.StansGoogle(); s.Motor.Lager.FlyttTilDagenEtter(Finn(s, "prove")); await Innstilling(s, "Synk"); await Task.Delay(7000); Selvtest.Trykk(s, "Logg ut"); },
        ["avvist"] = async s => { Selvtest.StansGoogle(400); s.Motor.Lager.FlyttTilDagenEtter(Finn(s, "prove")); await Task.Delay(7500); },
        ["venter"] = async s => { Selvtest.StansGoogle(); s.Motor.Lager.FlyttTilDagenEtter(Finn(s, "prove")); await Task.Delay(9000); },
        ["flytt-konto"] = async s => { s.Rediger(Finn(s, "regnskap")); await Task.Delay(600); Selvtest.Trykk(s, "Privat"); await Task.Delay(300); s.Lagre(); },
        ["kurv-lagt-inn"] = async s => { await Sider!["kurv"](s); await Task.Delay(300); await Selvtest.SkrivIPanelet(s, "Kino i kveld"); },
        ["logginn"] = _ => Task.CompletedTask,
    };

    internal static Hendelse Finn(Skall s, string id) => s.Motor.Lager.AlleHendelser.Where(h => h.HendelseId.StartsWith(id) && h.Slutt > Provedata.Naa()).MinBy(h => h.Start) ?? throw new InvalidOperationException("Fant ikke prøvehendelsen " + id);
    private static async Task Hendelse(Skall s, string id) { s.VisHendelse(Finn(s, id)); await Task.Delay(900); }
    private static Task Innstilling(Skall s, string del) { s.VisInnstillinger(del); return Task.Delay(300); }
    private static async Task Bunn(Skall s) { s.UpdateLayout(); await Task.Delay(300); foreach (var r in Rullere(s)) if (r.ScrollableHeight > 0) r.ChangeView(null, 420, null, true); }
    private static IEnumerable<ScrollViewer> Rullere(DependencyObject o)
    {
        for (int i = 0; i < VisualTreeHelper.GetChildrenCount(o); i++)
        {
            var b = VisualTreeHelper.GetChild(o, i);
            if (b is ScrollViewer v) yield return v;
            foreach (var u in Rullere(b)) yield return u;
        }
    }
    private static NyUndersokelseSide Ny(Skall s, int steg)
    {
        s.NyUndersokelse();
        var side = (NyUndersokelseSide)s.Aktiv;
        side.SettSteg(steg, n =>
        {
            n.Tittel = "Planlegge sommerfesten"; n.Sted = "Folkets hus";
            if (steg == 0) return;
            n.FinnLedige(s.Motor.Lager);
            if (steg == 2) { n.LeggTilGjest("kari@eksempel.no", "Kari Eksempel"); n.LeggTilGjest("anne@eksempel.no", "Anne-Birgitte Lillevold-Kristoffersen"); }
        });
        return side;
    }

    [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")] private static extern nint HentStil(nint vindu, int nr);
    [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW")] private static extern nint SettStil(nint vindu, int nr, nint verdi);
    [System.Runtime.InteropServices.DllImport("user32.dll")] private static extern nint GetForegroundWindow();

    /// <summary>
    /// Vinduet vises utenfor skjermen og kan aldri bli det aktive (WS_EX_NOACTIVATE). Lukker Tor et annet vindu imens, kunne Windows
    /// ellers gjort dette til det aktive, og tastetrykkene hans ville havnet her.
    /// </summary>
    internal static async Task GjorKlarAsync(int bredde, int hoyde)
    {
        const int UtvidetStil = -20, AldriAktiver = 0x08000000;
        nint v = Appvert.Vindushandtak;
        SettStil(v, UtvidetStil, HentStil(v, UtvidetStil) | AldriAktiver);
        Appvert.Vindu!.Activated += (_, _) => { if (GetForegroundWindow() == v) Logg.Info("Prøvevinduet ble det aktive vinduet"); };
        var a = Appvert.Vindu.AppWindow;
        a.IsShownInSwitchers = false;
        a.Move(new(-12000, -12000));
        a.Show(false);
        for (int n = 0; n < 50 && Appvert.Vindu.Content?.XamlRoot == null; n++) await Task.Delay(100);
        double skala = Appvert.Vindu.Content!.XamlRoot.RasterizationScale;
        a.ResizeClient(new((int)(bredde * skala), (int)(hoyde * skala)));
    }

    public static async Task KjorAsync(Skall skall, string side, string fil)
    {
        try
        {
            await GjorKlarAsync(Program.Bilde!.Value.Bredde, Program.Bilde.Value.Hoyde);
            if (side != "logginn") { await skall.Motor.OppdaterAsync(); await skall.Motor.Forslag.HentAsync(); }
            await Task.Delay(1500);
            if (!Sider.TryGetValue(side, out var aapne)) throw new ArgumentException("Ukjent side: " + side + ". Kjente: " + string.Join(", ", Sider.Keys));
            await aapne(skall);
            await Task.Delay(1500);
            if (await Skjermfangst.TaAsync(Appvert.Vindu!) is not { } b) throw new InvalidOperationException("Fikk ikke bilde av vinduet.");
            Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(fil))!);
            await File.WriteAllBytesAsync(fil, b.Jpeg);
        }
        catch (Exception f) { await File.WriteAllTextAsync(Path.ChangeExtension(fil, ".feil.txt"), f.ToString()); }
        Appvert.Avslutt();
    }
}
