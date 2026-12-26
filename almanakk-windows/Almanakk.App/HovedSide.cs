namespace Almanakk.Skjerm;

/// <summary>Kalenderen: toppen fra skissen, og måned, uke, dag eller liste under. Treffene fra søket vises på samme plass.</summary>
internal sealed class HovedSide(Skall skall) : Side(skall)
{
    private readonly TextBlock _dato = Ui.T("", 12, Ui.Topptekst), _tittel = new() { FontFamily = Ui.Serif, FontSize = 32, Foreground = Ui.P(Ui.Topptekst), TextWrapping = TextWrapping.Wrap };
    private readonly Flytpanel _hoyre = new() { Midtstilt = true, Mellomrom = 8, Linjeavstand = 8, HorizontalAlignment = HorizontalAlignment.Right }, _sett = new() { Midtstilt = true, Mellomrom = 8, Linjeavstand = 8, HorizontalAlignment = HorizontalAlignment.Right }, _visning = new() { Midtstilt = true, Mellomrom = 8, Linjeavstand = 8 };
    private readonly StackPanel _linjer = new() { Spacing = 6 };
    private readonly Grid _kropp = new(), _rad1 = new() { ColumnSpacing = 12, RowSpacing = 8 }, _rad2 = new() { ColumnSpacing = 12, RowSpacing = 8, Margin = new(0, 10, 0, 0) };
    private readonly TextBox _sok = new() { PlaceholderText = "Søk i hendelser", TextWrapping = TextWrapping.Wrap, FontSize = 14, MinHeight = 34, Margin = new(0, 10, 0, 0), Padding = new(36, 6, 34, 6), CornerRadius = new(5), BorderThickness = new(0) };
    private readonly MaanedVisning _maaned = new(skall);
    private readonly TimeVisning _timer = new(skall);
    private readonly ListeVisning _liste = new(skall);
    private readonly SokVisning _treff = new(skall);
    private FrameworkElement? _vist;
    private Button? _tpo;
    private Tittelmeny? _meny;
    internal Tittelmeny? Meny => _meny;

    public override string Navn => M.Navigasjon.Visning switch
    {
        Visning.Dag => Norsk.Dato(M.Navigasjon.Dato, "d. MMMM"),
        Visning.Uke => "Uke " + Tid.Ukenummer(M.Navigasjon.Dato),
        Visning.Liste => "Liste",
        _ => Norsk.StorForst(Norsk.Dato(M.VistMaaned, "MMMM")),
    };

    public override Hendelse? Valgt => M.Lager.Hendelse(M.Navigasjon.Valgt);

    protected override FrameworkElement Bygg()
    {
        var tittel = new Button { Content = Ui.Rad(8, _tittel, Ui.Ikon("\uE70D", 14, Ui.Topptekst)), Padding = new(0, 0, 8, 2), HorizontalAlignment = HorizontalAlignment.Left };
        Ui.Stil(tittel, Ui.Klar, Ui.Topptekst, Ui.Klar);
        tittel.Navn("Meny: liten kalender, kalendersett, kalendere og spørreundersøkelser", "Kalendere, sett og spørreundersøkelser");
        _meny = new(Skall);
        tittel.Flyout = _meny.Flyt;

        Mikrofon = Skall.NyMikrofon();
        foreach (var b in new UIElement?[]
        {
            Skall.Provemerke(), _tpo = Ui.Knapp("\uE7BA", "", () => { if (M.Lager.EndredeVakter.FirstOrDefault() is { } h) { M.Navigasjon.GaaTil(h.Start); Skall.VisHendelse(h); } }, Knappestil.Topp, navn: "Vakter endret i TPO"),
            new OppdateringsKnapp { VerticalAlignment = VerticalAlignment.Center },
            Ui.Rund("\uE713", "Innstillinger", Skall.Innstillinger), Ui.Rund("\uE72C", "Oppdater", () => _ = Ui.Kjor("Oppdater", OppdaterAlt), "Oppdater (F5)"),
            Ui.Knapp(null, "Finn et tidspunkt", Skall.NyUndersokelse, Knappestil.Topp, "Ny spørreundersøkelse (Ctrl+Alt+N)"),
            Ui.Knapp("\uE710", "Ny hendelse", () => Skall.AapneHurtig(), Knappestil.Blaa, "Ny hendelse (Ctrl+N)"), Mikrofon,
        }) if (b != null) _hoyre.Children.Add(b);
        Ui.Stil(_tpo!, Ui.Klar, Ui.Oransje, Ui.Oransje);

        var venstre = Ui.Stabel(0, _dato, tittel);
        _dato.CharacterSpacing = 40;
        foreach (var g in new[] { _rad1, _rad2 })
        {
            g.ColumnDefinitions.Add(new() { Width = GridLength.Auto }); g.ColumnDefinitions.Add(new() { Width = new(1, GridUnitType.Star) });
            g.RowDefinitions.Add(new() { Height = GridLength.Auto }); g.RowDefinitions.Add(new() { Height = GridLength.Auto });
        }
        _rad1.Children.Add(venstre); _rad1.Children.Add(_hoyre);
        _rad2.Children.Add(_visning); _rad2.Children.Add(_sett);

        foreach (string t in new[] { "", "PointerOver", "Focused" })
        {
            _sok.Resources["TextControlBackground" + t] = Ui.P(Ui.Sokefelt);
            _sok.Resources["TextControlForeground" + t] = Ui.P(Ui.Tekst);
            _sok.Resources["TextControlPlaceholderForeground" + t] = Ui.P(Ui.Topptekst);
        }
        _sok.Navn("Søk i hendelser", "Søk (Ctrl+F)");
        _sok.TextChanged += (_, _) => { _treff.Sok(_sok.Text); Oppdater(); };
        var tom = Ui.Rund("\uE711", "Tøm søket", () => { _sok.Text = ""; _sok.Focus(FocusState.Programmatic); });
        tom.HorizontalAlignment = HorizontalAlignment.Right; tom.VerticalAlignment = VerticalAlignment.Bottom; tom.Visibility = Visibility.Collapsed;
        _sok.TextChanged += (_, _) => tom.Visibility = _sok.Text == "" ? Visibility.Collapsed : Visibility.Visible;
        var lupe = Ui.Ikon("\uE721", 14, Ui.Topptekst);
        lupe.Margin = new(12, 10, 0, 0); lupe.HorizontalAlignment = HorizontalAlignment.Left; lupe.IsHitTestVisible = false;
        var sok = Ui.Fyll(new Grid(), [_sok, lupe, tom]);

        var topp = new Border { Background = Ui.P(Ui.Topp), Padding = new(28, 4, 24, 14), Child = Ui.Stabel(0, _rad1, _rad2, sok, _linjer) };
        topp.SizeChanged += (_, e) => Fordel(e.NewSize.Width);
        Fordel(1100);
        return Ramme(topp, _kropp);
    }

    private bool? _smal;
    /// <summary>I et smalt vindu går knappene til høyre ned på egen linje i stedet for å klemme tittelen.</summary>
    private void Fordel(double bredde)
    {
        bool smal = bredde < 960;
        if (_smal == smal) return;
        _smal = smal;
        foreach (var p in new[] { _hoyre, _sett })
        {
            Grid.SetRow(p, smal ? 1 : 0); Grid.SetColumn(p, smal ? 0 : 1); Grid.SetColumnSpan(p, smal ? 2 : 1);
            p.HorizontalAlignment = smal ? HorizontalAlignment.Left : HorizontalAlignment.Right;
            p.VerticalAlignment = VerticalAlignment.Center;
        }
    }

    private async Task OppdaterAlt() { await M.OppdaterAsync(); if (M.Lager.Meldinger.Feil == null) Skall.Si("Kalenderen er oppdatert"); }

    public void Sok(string tekst)
    {
        if (tekst != "") _sok.Text = tekst;
        _sok.Focus(FocusState.Programmatic);
        _sok.SelectAll();
    }

    public override bool Tilbake() { if (_sok.Text == "") return false; _sok.Text = ""; Skall.Focus(FocusState.Programmatic); return true; }

    public override bool Tast(VirtualKey tast, bool ctrl, bool skift)
    {
        if (ctrl || _sok.Text != "") return false;
        var nav = M.Navigasjon;
        int dager = tast switch { VirtualKey.Left => -1, VirtualKey.Right => 1, VirtualKey.Up => nav.Visning == Visning.Maaned ? -7 : 0, VirtualKey.Down => nav.Visning == Visning.Maaned ? 7 : 0, _ => 0 };
        if (dager != 0 && nav.Visning != Visning.Liste) { nav.VelgDag(Tid.LeggTilDager(nav.Dato, dager)); _maaned.VisDag(nav.Dato); return true; }
        if (tast == VirtualKey.Enter && nav.Visning is Visning.Maaned or Visning.Uke) { nav.Visning = Visning.Dag; return true; }
        return false;
    }

    public override void Vist() => _vist?.UpdateLayout();

    public override void Oppdater()
    {
        _ = Flate;
        var nav = M.Navigasjon;
        var inn = M.Innstillinger.Verdi;
        var naa = M.Naa();
        _dato.Text = $"{Norsk.Dato(naa, "EEEE")} · uke {Tid.Ukenummer(naa)} · {(inn.AktivtSett == null ? "alle kalendere" : inn.AktivtNavn.ToLowerInvariant())}";
        _tittel.Text = nav.Tittel;
        _meny!.Oppdater();
        string? tpo = M.Lager.EndredeVakterTekst;
        _tpo!.Visibility = tpo == null ? Visibility.Collapsed : Visibility.Visible;
        if (tpo != null) { _tpo.Content = Ui.Rad(6, Ui.Ikon("\uE7BA", 13), Ui.T(tpo, 13, Ui.Oransje, bryt: false)); _tpo.Navn(tpo, "Åpner den første vakta"); }

        _visning.Children.Clear();
        _visning.Children.Add(Ui.Knapp("\uE76B", "", () => nav.Bla(-1), Knappestil.Topp, "Forrige (Ctrl+venstre)", "Forrige"));
        _visning.Children.Add(Ui.Knapp(null, "I dag", nav.IDag, Knappestil.Topp, "I dag (Ctrl+T)"));
        _visning.Children.Add(Ui.Knapp("\uE76C", "", () => nav.Bla(1), Knappestil.Topp, "Neste (Ctrl+høyre)", "Neste"));
        foreach (var (v, navn, n) in new[] { (Visning.Dag, "Dag", 1), (Visning.Uke, "Uke", 2), (Visning.Maaned, "Måned", 3), (Visning.Liste, "Liste", 4) })
            _visning.Children.Add(Ui.Valgknapp(null, navn, nav.Visning == v, () => { _sok.Text = ""; nav.Visning = v; }, iToppen: true, $"{navn} (Ctrl+{n})"));

        _sett.Children.Clear();
        foreach (var s in inn.Sett.Where(s => s.Ikon != null))
            _sett.Children.Add(Ui.Valgknapp(Settikon.Glyf(s.Ikon), s.Navn, inn.AktivtSett == s.Id, () => M.Innstillinger.VelgSett(s.Id), iToppen: true, $"Vis kalendersettet «{s.Navn}»"));
        if (inn.AktivtSett != null) _sett.Children.Add(Ui.Knapp(null, "Alle", () => M.Innstillinger.VelgSett(null), Knappestil.Topp, "Vis alle kalendere"));
        var bursdag = Ui.Knapp(null, "Bursdager", () => M.Innstillinger.Endre(v => v.SkjulBursdager = !v.SkjulBursdager), Knappestil.Topp, inn.SkjulBursdager ? "Vis bursdagene" : "Skjul bursdagene", inn.SkjulBursdager ? "Bursdager, skjult" : "Bursdager, vises");
        bursdag.Content = Ui.Rad(6, Ui.Gave(), Ui.T("Bursdager", 13, Ui.Topptekst, bryt: false));
        if (inn.SkjulBursdager) bursdag.Opacity = 0.5;
        _sett.Children.Add(bursdag);

        Linjer();

        bool velkomst = !M.ErInnlogget && M.Lager.Kalendere.Count == 0;
        FrameworkElement vis = velkomst ? Velkomst() : _sok.Text != "" ? _treff.Flate : nav.Visning switch { Visning.Maaned => _maaned.Flate, Visning.Liste => _liste.Flate, _ => _timer.Flate };
        if (vis != _vist)
        {
            _vist = vis;
            _kropp.Children.Clear();
            _kropp.Children.Add(vis);
        }
        if (velkomst) return;
        if (vis == _treff.Flate) _treff.Oppdater();
        else if (vis == _maaned.Flate) _maaned.Oppdater();
        else if (vis == _liste.Flate) _liste.Oppdater();
        else _timer.Oppdater();
    }

    private void Linjer()
    {
        _linjer.Children.Clear();
        void Linje(string tekst, string? knapp, Action? gjor, (string Tekst, Action Gjor)? til = null)
        {
            UIElement? b = knapp == null ? null : Ui.Knapp(null, knapp, gjor!, Knappestil.Blaa);
            if (til is { } t) b = Ui.Rad(8, b, Ui.Knapp(null, t.Tekst, t.Gjor));
            _linjer.Children.Add(new Border { Background = Ui.P(Ui.Sokefelt), CornerRadius = new(5), Padding = new(12, 7, 8, 7), Margin = new(0, 4, 0, 0), Child = Ui.Delt(Ui.T(tekst, 13, Ui.Topptekst), b) });
        }
        var l = M.Lager;
        if (!M.ErInnlogget && l.Kalendere.Count > 0 || l.ManglerServerinnlogging)
            Linje("Du er ikke logget inn. Kalenderen viser det som ligger på PC-en, og endringer sendes ikke.", "Logg inn", Skall.Innstillinger);
        foreach (var id in l.TrengerInnlogging.Where(_ => M.ErInnlogget))
            Linje($"{l.Konto(id)?.Epost ?? "En konto"} må logges inn på nytt i Brev på iPhone." + (l.VenterFor(id) is > 0 and var v ? $" {Norsk.Antall(v, "endring", "endringer")} i den kontoen venter så lenge." : ""), null, null);
        if (l.IkkeHentet.Count > 0) Linje("Fikk ikke hentet " + string.Join(", ", l.IkkeHentet) + ".", "Prøv igjen", () => _ = Ui.Kjor("Oppdater", M.OppdaterAsync));
        int venter = l.VenterPaaSending - (M.ErInnlogget ? l.TrengerInnlogging.Sum(l.VenterFor) : 0);
        if (venter > 0 && !System.Net.NetworkInformation.NetworkInterface.GetIsNetworkAvailable()) Linje(Norsk.Antall(venter, "endring", "endringer") + " sendes når nettet er tilbake.", null, null);
        else if (venter > 0 && !M.ErInnlogget) Linje(Norsk.Antall(venter, "endring", "endringer") + " sendes når du er logget inn igjen.", null, null);
        // Det som akkurat er endret, sendes med en gang og trenger ingen linje
        else if (venter > 0 && !l.Arbeider) Linje(Norsk.Antall(venter, "endring", "endringer") + " er ikke sendt ennå.", "Send nå", () => _ = Ui.Kjor("Send", l.ProvIgjenAsync));
        if (l.Avviste.Count is > 0 and var nei)
            Linje($"Google avviste {Norsk.Antall(nei, "endring", "endringer")}: {string.Join(", ", l.Avviste.Take(3).Select(a => a.Tekst))}{(nei > 3 ? $" og {nei - 3} til" : "")}.", "Prøv igjen", () => _ = Ui.Kjor("Send", l.ProvIgjenAsync), ("Forkast", l.ForkastAvviste));
        if (M.Forslag.Feil is { } f) Linje(f, "OK", M.Forslag.LukkFeil);
    }

    private FrameworkElement? _velkomst;
    private FrameworkElement Velkomst() => _velkomst ??= new ScrollViewer
    {
        Content = new Border
        {
            HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, MaxWidth = 460, Margin = new(24),
            Child = new Innlogging { Tittel = "Logg inn i Almanakk", Forklaring = "Bruk den samme kontoen som i Gjøreliste. Da kommer alle kalenderne dine, både Privat, Jobb og Kasserer. Uten innlogging er kalenderen tom." },
        },
    };
}

/// <summary>Ikonene på kalendersettene, fra Apples navn til skriften i Windows.</summary>
internal static class Settikon
{
    private static readonly Dictionary<string, string> Kart = new()
    {
        ["tram"] = "\uE7C0", ["person"] = "\uE77B", ["briefcase"] = "\uE821", ["house"] = "\uE80F", ["heart"] = "\uEB51", ["star"] = "\uE734",
        ["person.2"] = "\uE716", ["building.2"] = "\uE731", ["graduationcap"] = "\uE7BE", ["flag"] = "\uE7C1", ["sun.max"] = "\uE706", ["leaf"] = "\uE8BE",
    };
    public static string Glyf(string? symbol) => symbol != null && Kart.TryGetValue(symbol.Replace(".fill", ""), out var g) ? g : "\uE787";
}

/// <summary>Værsymbolene fra Yr.</summary>
internal static class Vaerikon
{
    public static string Glyf(string symbol) => symbol switch
    {
        // Skriften i Windows 10 har bare noen få værtegn: dråpen er regn og stjerna er snø. Ordet står når musa holdes over
        _ when symbol.StartsWith("clearsky") || symbol.StartsWith("fair") => "\uE706", _ when symbol.Contains("thunder") => "\uE945",
        _ when symbol.Contains("snow") || symbol.Contains("sleet") => "\uEA38", _ when symbol.Contains("rain") => "\uEB42", _ => "\uE753",
    };
}
