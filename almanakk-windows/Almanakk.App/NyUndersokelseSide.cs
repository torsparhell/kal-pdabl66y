namespace Almanakk.Skjerm;

/// <summary>Ny spørreundersøkelse i tre steg: Hva, Når og Hvem. Til slutt lenken som skal sendes.</summary>
internal sealed class NyUndersokelseSide : Side
{
    private readonly NyttForslag _n;
    private int _steg;
    private Guid? _ferdig;
    private readonly StackPanel _innhold = new() { Spacing = 14 };
    private readonly Grid _topp = new();
    private Button? _neste;
    private TextBlock? _oppsummering;
    private string? _gjestefeil;

    public NyUndersokelseSide(Skall skall) : base(skall)
    {
        _n = new(M.Lager.Standard?.Id, M.Naa);
        // Bygges ikke på nytt ved hver endring i motoren, ellers mister feltene markøren
        M.Forslag.Endret += Tilstand;
    }

    public override string Navn => "Finn et tidspunkt";
    public override bool ErSkjema => _ferdig == null;
    protected override FrameworkElement Bygg() { var r = Ramme(_topp, Rull(_innhold, 1000)); Tegn(); return r; }
    public override void Lukket() => M.Forslag.Endret -= Tilstand;
    public override bool Tilbake() { if (_steg == 0 || _ferdig != null) return false; _steg--; Tegn(); return true; }
    public override void Lagre() { if (_ferdig == null) Neste(); }

    internal void SettSteg(int steg, Action<NyttForslag>? fyll = null) { fyll?.Invoke(_n); _steg = steg; _ = Flate; Tegn(); }
    internal Task LagAsync() => Lag();

    private static readonly string[] Steg = ["Hva", "Når", "Hvem"];

    private void Tilstand()
    {
        if (_neste != null) _neste.IsEnabled = _n.KanGaaTil(_steg + 1) && !M.Forslag.Jobber;
        if (_oppsummering != null) _oppsummering.Text = M.Forslag.Jobber ? "Lager forslaget" : !_n.FristOk ? NyttForslag.FristFeil : _n.Oppsummering;
    }

    private void Tegn()
    {
        _innhold.Children.Clear();
        _neste = null;
        if (_ferdig is { } id && M.Forslag.Finn(id) is { } f) { Ferdig(f); return; }
        _neste = Ui.Knapp(null, _steg == 2 ? "Lag forslag" : "Neste: " + Steg[_steg + 1], Neste, Knappestil.Blaa);
        var faner = Steg.Select((s, i) => { var b = Ui.Valgknapp(null, $"{i + 1}. {s}", i == _steg, () => { if (_n.KanGaaTil(i)) { _steg = i; Tegn(); } else Skall.Si(i == 1 ? "Skriv en tittel først." : "Skriv en tittel og velg minst én tid først."); }, iToppen: true); return (UIElement?)b; });
        SettTopp(_topp, [.. faner, _neste]);
        var c = _innhold.Children;
        c.Add(new TextBlock { Text = _steg switch { 0 => "Hva gjelder det?", 1 => "Når kan det være?", _ => "Hvem skal svare?" }, FontFamily = Ui.Serif, FontSize = 27, Foreground = Ui.P(Ui.Tekst) });
        if (!M.ErInnlogget) c.Add(Ui.Kort(Ui.Delt(Ui.T("Logg inn for å bruke «Finn et tidspunkt». Det er samme konto som i Gjøreliste."), Ui.Knapp(null, "Logg inn", Skall.Innstillinger, Knappestil.Blaa)), Ui.Oransje));
        if (_steg == 0) Hva(); else if (_steg == 1) Naar(); else Hvem();
        Tilstand();
    }

    private void Neste()
    {
        if (!_n.KanGaaTil(_steg + 1)) { Skall.Si(_steg switch { 0 => "Skriv en tittel først.", 1 => "Velg minst én tid først.", _ => _n.FristOk ? "Velg en kalender først." : NyttForslag.FristFeil }); return; }
        if (_steg < 2) { _steg++; Tegn(); } else _ = Ui.Kjor("Lag forslag", Lag);
    }

    private Datofelt? _frist;
    private async Task Lag()
    {
        if (_n.HarFrist && _frist?.LesNaa() is { } ugyldig) { Skall.Si(ugyldig + " Ingenting er laget."); return; }
        if (!_n.FristOk) { Skall.Si(NyttForslag.FristFeil); return; }
        if (_n.NyGjest.Trim() != "" && _n.LeggTilGjest(_n.NyGjest) is { } feil) { _gjestefeil = feil; Tegn(); return; }
        if (await M.Forslag.OpprettAsync(_n) is { } f) { _ferdig = f.Id; Tegn(); }
        else if (M.Forslag.Feil is { } e) Feilbanner.Vis("Finn et tidspunkt", "", e);
    }

    // ---- Stegene ----

    private void Hva()
    {
        var c = _innhold.Children;
        var tittel = Ui.Tekstfelt(_n.Tittel, "For eksempel «Planlegge årsmøtet»", t => { _n.Tittel = t; Tilstand(); });
        tittel.FontSize = 18;
        tittel.Loaded += (_, _) => tittel.Focus(FocusState.Programmatic);
        c.Add(Ui.Felt("Tittel", tittel));
        c.Add(Ui.Stabel(4, Ui.T("Varighet", 12, Ui.Dempet), Ui.Flyt(NyttForslag.Varigheter.Select(m => (UIElement?)Ui.Valgknapp(null, Moteforslag.Varighet(m), _n.VarighetMin == m, () => { _n.VarighetMin = m; Tegn(); })).ToArray())));
        c.Add(Ui.Felt("Sted", Ui.Tekstfelt(_n.Sted, "Sted eller møtelenke, valgfritt", t => _n.Sted = t)));
        c.Add(Ui.Felt("Beskrivelse", Ui.Tekstfelt(_n.Beskrivelse, "Det de som svarer bør vite, valgfritt", t => _n.Beskrivelse = t, flere: true)));
    }

    private void Naar()
    {
        var c = _innhold.Children;
        c.Add(Ui.T("Klikk i uka for å foreslå en tid. Klikk en gang til for å ta den bort. Hendelsene dine vises, så du ser hva som er ledig.", 13, Ui.Dempet));
        var timer = Enumerable.Range(6, 18).Select(t => ($"{t:00}:00", t)).ToList();
        c.Add(Ui.Flyt(Ui.Knapp("\uE76B", "", () => { _n.Uke = Tid.LeggTilDager(_n.Uke, -7); Tegn(); }, hjelp: "Forrige uke"), Ui.Knapp("\uE76C", "", () => { _n.Uke = Tid.LeggTilDager(_n.Uke, 7); Tegn(); }, hjelp: "Neste uke"),
            Ui.Knapp("\uE945", "Finn ledige tider", () => { int n = _n.FinnLedige(M.Lager); Tegn(); Skall.Si(n == 0 ? "Fant ingen ledige tider denne uka." : Norsk.Antall(n, "ledig tid", "ledige tider") + " lagt til"); }, Knappestil.Blaa),
            Ui.Nedtrekk(timer, _n.FraKl, v => { _n.FraKl = v; Tegn(); }, 92).Navn("Fra klokka"), Ui.Nedtrekk(timer, _n.TilKl, v => { _n.TilKl = v; Tegn(); }, 92).Navn("Til klokka"), Ui.Hake("Helg", _n.Helg, v => { _n.Helg = v; Tegn(); })));
        c.Add(Ui.T($"Uke {Tid.Ukenummer(_n.Uke)} · {Norsk.StorForst(Norsk.Dato(_n.Uke, "MMMM yyyy"))}", 14, fet: true));
        c.Add(Uke());
        c.Add(Ui.Overskrift(_n.Tider.Count == 0 ? "Ingen tider er valgt" : Norsk.Antall(_n.Tider.Count, "tid er valgt", "tider er valgt")));
        c.Add(Ui.Flyt(_n.Tider.Select(t => (UIElement?)Ui.Knapp("\uE711", $"{Norsk.StorForst(Norsk.Dato(t.Start, "EEE d. MMM"))} {Norsk.Klokke(t.Start)}–{Norsk.Klokke(t.Slutt)}", () => { _n.Tider.Remove(t); Tegn(); }, hjelp: "Ta bort tiden")).ToArray()));
        // Uten mus: skriv dag og klokkeslett
        var felt = new Datofelt("Ny tid");
        var valgt = Tid.Kl(_n.Uke, 10);
        felt.Vis(valgt, true);
        felt.Endret += d => valgt = d;
        c.Add(Ui.Flyt(felt, Ui.Knapp("\uE710", "Legg til tiden", () =>
        {
            if (felt.LesNaa() is { } feil) { Skall.Si(feil); return; }
            if (valgt <= M.Naa()) { Skall.Si("Den tiden har vært."); return; }
            _n.LeggTil([new(valgt, valgt.AddMinutes(_n.VarighetMin))]);
            _n.Uke = Tid.Mandag(valgt);
            Tegn();
        })));
    }

    private FrameworkElement Uke()
    {
        const double Time = 40;
        var dager = _n.Dager;
        double hoyde = (_n.TilKl - _n.FraKl) * Time;
        var g = new Grid();
        g.ColumnDefinitions.Add(new() { Width = new(46) });
        g.RowDefinitions.Add(new() { Height = GridLength.Auto }); g.RowDefinitions.Add(new() { Height = new(hoyde) });
        var kl = new Canvas();
        for (int t = _n.FraKl; t < _n.TilKl; t++) { var e = Ui.T($"{t:00}:00", 11, Ui.Dempet); Canvas.SetTop(e, (t - _n.FraKl) * Time - 1); kl.Children.Add(e); }
        Grid.SetRow(kl, 1); g.Children.Add(kl);
        for (int n = 0; n < dager.Count; n++)
        {
            var dag = dager[n];
            g.ColumnDefinitions.Add(new() { Width = new(1, GridUnitType.Star) });
            var hode = Ui.T(Norsk.StorForst(Norsk.Dato(dag, "EEE d.")), 13, Tid.SammeDag(dag, M.Naa()) ? Ui.Lenke : null, fet: true);
            hode.HorizontalAlignment = HorizontalAlignment.Center; hode.Margin = new(0, 0, 0, 6);
            Grid.SetColumn(hode, n + 1); g.Children.Add(hode);
            var flate = new Grid { Background = Ui.P(Ui.Flate), BorderBrush = Ui.P(Ui.Linje), BorderThickness = new(1, 1, n == dager.Count - 1 ? 1 : 0, 1), Height = hoyde };
            flate.Clip = null;
            for (int t = 1; t < _n.TilKl - _n.FraKl; t++) flate.Children.Add(new Border { Height = 1, Background = Ui.P(Ui.Linje), VerticalAlignment = VerticalAlignment.Top, Margin = new(0, t * Time, 0, 0), IsHitTestVisible = false });
            void Blokk(DateTimeOffset fra, DateTimeOffset til, string tekst, Color bak, Color fg)
            {
                double a = Math.Max(0, (fra - Tid.Kl(dag, _n.FraKl)).TotalHours), b = Math.Min(_n.TilKl - _n.FraKl, (til - Tid.Kl(dag, _n.FraKl)).TotalHours);
                if (b <= a) return;
                flate.Children.Add(new Border { Background = Ui.P(bak), CornerRadius = new(4), Margin = new(2, a * Time + 1, 2, 0), Height = Math.Max(12, (b - a) * Time - 2), VerticalAlignment = VerticalAlignment.Top, Padding = new(5, 1, 3, 0), IsHitTestVisible = false,
                    Child = new TextBlock { Text = tekst, FontSize = 11, Foreground = Ui.P(fg), TextWrapping = TextWrapping.Wrap, TextTrimming = TextTrimming.Clip } });
            }
            foreach (var h in M.Lager.Hendelser(dag).Where(h => !h.HeleDagen)) { var f = M.Lager.Kalender(h.KalenderNokkel)?.Farge ?? "#888888"; Blokk(h.Start, h.Slutt, h.Tittel, Ui.Gjennom(Ui.Hex(f), 0.28), Ui.Lys(f)); }
            foreach (var t in _n.Tider.Where(t => Tid.SammeDag(t.Start, dag))) Blokk(t.Start, t.Slutt, $"{Norsk.Klokke(t.Start)}–{Norsk.Klokke(t.Slutt)}", Ui.Blaa, Ui.C(0xFFFFFF));
            flate.Tapped += (_, e) => { double timer = _n.FraKl + e.GetPosition(flate).Y / Time; if (_n.Klikk(dag, timer)) Tegn(); else Skall.Si("Den tiden har vært."); };
            flate.Navn(Norsk.Dato(dag, "EEEE d. MMMM") + ", klikk for å foreslå en tid");
            Grid.SetRow(flate, 1); Grid.SetColumn(flate, n + 1); g.Children.Add(flate);
        }
        return g;
    }

    private void Hvem()
    {
        var c = _innhold.Children;
        var forslag = Ui.Stabel(2);
        var felt = Ui.Tekstfelt(_n.NyGjest, "Navn eller e-postadresse", t => { _n.NyGjest = t; Forslag(); });
        void LeggTil(string t, string? navn = null) { _gjestefeil = _n.LeggTilGjest(t, navn); Tegn(); }
        void Forslag()
        {
            forslag.Children.Clear();
            foreach (var p in M.Lager.Personforslag(_n.NyGjest, _n.Inviterte)) { var b = Ui.Knapp("\uE710", p.Navn == "" ? p.Adresse : p.Navn + " · " + p.Adresse, () => LeggTil(p.Adresse, p.Navn), Knappestil.Lenke); b.HorizontalAlignment = HorizontalAlignment.Left; forslag.Children.Add(b); }
        }
        felt.KeyDown += (_, e) => { if (e.Key == VirtualKey.Enter && felt.Text.Trim() != "") { e.Handled = true; LeggTil(felt.Text); } };
        felt.Loaded += (_, _) => felt.Focus(FocusState.Programmatic);
        c.Add(Ui.T("Ingen får noe nå. Du sender lenken selv, og de du legger til her, får invitasjonen når tiden er valgt. Alle med lenken kan svare.", 13, Ui.Dempet));
        c.Add(Ui.Stabel(4, Ui.T("Inviterte", 12, Ui.Dempet), Ui.Delt(felt.Navn("Legg til den som skal inviteres"), Ui.Knapp(null, "Legg til", () => { if (felt.Text.Trim() != "") LeggTil(felt.Text); }), 8), forslag, _gjestefeil is { } gf ? Ui.T(gf, 13, Ui.Oransje) : null));
        Forslag();
        foreach (var d in _n.Inviterte.ToList()) c.Add(Ui.Delt(Ui.T(d.Visningsnavn + (string.IsNullOrEmpty(d.Navn) ? "" : " · " + d.Epost), 14), Ui.Knapp("\uE711", "", () => { _n.Inviterte.Remove(d); Tegn(); }, Knappestil.Lenke, "Fjern " + d.Visningsnavn)));
        var l = M.Lager;
        c.Add(Ui.Felt("Møtet skal ligge i", Ui.Nedtrekk(l.Skrivbare.Select(k => (k.Navn + " · " + l.Epost(k), (string?)k.Id)).ToList(), _n.KalenderNokkel, v => { _n.KalenderNokkel = v; Tilstand(); }, 360)));
        c.Add(Ui.Bryter("Hold av tidene i kalenderen til du har valgt", _n.HoldAv, v => _n.HoldAv = v));
        c.Add(Ui.Bryter("Svarfrist", _n.HarFrist, v => { _n.HarFrist = v; Tegn(); }));
        if (_n.HarFrist) { var d = new Datofelt("Svarfrist"); d.Vis(_n.Frist, true); d.Endret += x => { _n.Frist = x; Tilstand(); }; c.Add(_frist = d); } else _frist = null;
        c.Add(_oppsummering = Ui.T("", 14, fet: true));
    }

    private void Ferdig(Moteforslag f)
    {
        SettTopp(_topp, Ui.Knapp(null, "Se svarene", () => { Skall.Fjern(this); Skall.AapneUndersokelse(f); }, Knappestil.Blaa));
        var c = _innhold.Children;
        c.Add(new TextBlock { Text = "Forslaget er klart!", FontFamily = Ui.Serif, FontSize = 27, Foreground = Ui.P(Ui.Tekst) });
        c.Add(Ui.T($"{f.Tittel} · {_n.Oppsummering}", 14, Ui.Dempet));
        if (M.Forslag.Feil is { } feil) c.Add(Ui.Kort(Ui.T(feil), Ui.Oransje));
        c.Add(UndersokelseSide.Lenkeboks(f));
        c.Add(Ui.T("Svarene kommer inn i menyen bak tittelen i kalenderen.", 13, Ui.Dempet));
    }
}
