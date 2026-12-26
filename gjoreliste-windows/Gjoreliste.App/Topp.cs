using Microsoft.UI.Xaml.Shapes;

namespace Gjoremal;

/// <summary>
/// Den mørkegrønne toppen: tittelen med menyen, knappene, det store tallet med stripe og ring, brikkene, husarbeidet og søket.
/// Tallet og husarbeidet står bare på hovedsiden.
/// </summary>
internal sealed class HovedTopp : UserControl
{
    private readonly Skall _s;
    private readonly Listeside _side;
    private readonly Border _bunn = new() { Background = Ui.Topp, Padding = new Thickness(Ui.Marg, 2, Ui.Marg, 15) };
    private readonly TextBlock _dato = Ui.T("", 12, Ui.Topptekst), _tittel = Ui.T("", 32, Ui.Topptekst);
    private readonly Button _oppdater;
    private readonly StackPanel _linjer = Ui.Kolonne(4), _tavle = Ui.Kolonne(0);
    private readonly TextBox _sok = Ui.Skrivefelt("Søk i oppgavene", iToppen: true);

    // Poengtavla
    private readonly Button _tallknapp;
    private readonly TextBlock _tall = Ui.T("0", 64, Ui.Hvit, fet: true), _pluss = Ui.T("", 22, Ui.Lys, fet: true), _enhet = Ui.T("poeng i dag", 15, Ui.Hvit), _under = Ui.T("", 13, Ui.Topptekst);
    private readonly Ring _hjem = new(58, 7, "Hjem");
    private readonly Stripe _stripe = new();
    private readonly Strekning _strekning = new();
    private readonly StackPanel _nadd = Ui.Kolonne(2), _nye = Ui.Kolonne(2);
    private readonly StackPanel _venstre = Ui.Rad(9), _hoyre = Ui.Rad(9);
    private readonly Grid _brikker = new() { ColumnSpacing = 9 };
    private double _visPoeng = -1;
    private int _poeng = -1;
    private bool? _varNadd;
    private string _vistSiden = "", _brikkesig = "";
    private Action? _teller;
    private int _nivaa = -1;

    public HovedTopp(Skall s, Listeside side)
    {
        (_s, _side) = (s, side);
        _dato.CharacterSpacing = 60;
        _tittel.FontFamily = Ui.Serif;
        _tittel.LineHeight = 38;
        AutomationProperties.SetHeadingLevel(_tittel, Microsoft.UI.Xaml.Automation.Peers.AutomationHeadingLevel.Level1);

        var tittelknapp = new Button { Padding = new Thickness(6, 0, 8, 2), Margin = new Thickness(-7, 0, 0, 0), CornerRadius = new CornerRadius(6), MinWidth = 0, HorizontalAlignment = HorizontalAlignment.Left };
        Ui.Farg(tittelknapp, Stil.Ren);
        tittelknapp.Content = Ui.Kolonner("*a", 9, _tittel, Ui.Ikon("ned", 13, Ui.Topptekst).Med(0, 10));
        tittelknapp.Navn("Alle sidene");
        tittelknapp.Flyout = Menyer.Sen(side.Sidemeny);

        _oppdater = Ui.Ikonknapp("oppdater", "Oppdater (F5)", s.Hent, Ui.Topptekst, 17);
        StackPanel knapper = Ui.Rad(8, Ui.Ikonknapp("innstillinger", "Innstillinger (Ctrl+komma)", s.AapneInnstillinger, Ui.Topptekst, 17), _oppdater,
            _claude = Ui.Knapp("Claude", () => ClaudeSide.Start(s), "gnist", Stil.Topp, "Si hva som bør endres i appen (Ctrl+Shift+M)"),
            Ui.Knapp("Ny oppgave", s.AapneNy, "pluss", Stil.Hoved, "Ny oppgave (Ctrl+N)"), s.Mikrofon);
        knapper.VerticalAlignment = VerticalAlignment.Center;

        _tall.LineHeight = 70;
        _tall.TextWrapping = TextWrapping.NoWrap;
        _pluss.Opacity = 0;
        _tallknapp = new Button { Padding = new Thickness(3, 0, 5, 0), Margin = new Thickness(-3, 0, 0, 0), CornerRadius = new CornerRadius(8), Content = _tall };
        Ui.Farg(_tallknapp, Stil.Ren);
        _tallknapp.Flyout = Forklar(() => new UIElement?[]
        {
            Ui.T(s.Motor.GjortLinje(), 14), s.Motor.UkasBeste() is > 0 and var b ? Ui.T("Ukas beste " + b, 13, Ui.Topptekst) : null,
            Ui.Knapp("Se hva som er gjort", () => side.Vis("gjort"), "hake"),
        });
        Grid tallrad = Ui.Kolonner("aa*a", 12, _tallknapp, Ui.Kolonne(1, _enhet, _under).Plass(HorizontalAlignment.Left), _pluss.Plass(HorizontalAlignment.Left), _hjem);
        ToolTipService.SetToolTip(_hjem, "Hjemme i dag");

        _brikker.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        _brikker.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        Grid.SetColumn(_hoyre, 1);
        Ui.Fyll(_brikker, _venstre, _hoyre);
        _brikker.SizeChanged += (_, e) => { if (e.PreviousSize.Width != e.NewSize.Width) Bevegelse.Om(0.01, () => Tilpass(e.NewSize.Width)); };
        Ui.Fyll(_tavle, tallrad.Med(0, 4), _nadd, _stripe.Med(0, 10, 0, 10), _strekning.Med(0, 12, 0, 8), _brikker, _nye);

        _sok.PlaceholderText = "Søk i oppgavene";
        _sok.Padding = new Thickness(32, 6, 10, 6);
        _sok.TextChanged += (_, _) => side.SokEndret(_sok.Text);
        FrameworkElement lupe = Ui.Ikon("sok", 13, Ui.Topptekst).Plass(HorizontalAlignment.Left).Med(12);
        lupe.IsHitTestVisible = false;
        var sok = new Grid { Children = { _sok, lupe }, Margin = new Thickness(0, 11, 0, 0) };

        _bunn.Child = Ui.Kolonne(0, Ui.Kolonner("*a", 12, Ui.Kolonne(0, Program.Prove ? Ui.Rad(10, _dato, Skall.Provemerke()) : _dato, tittelknapp), knapper), _oppgrader, _linjer, _tavle, sok);
        Content = _bunn;
        // Knappen står i toppen bare når en ny versjon er klar. Ellers ligger den i Innstillinger
        void Klar() => _oppgrader.Visibility = UpdateService.Felles.Tilstand is OppdateringsTilstand.KlarTilOmstart or OppdateringsTilstand.Oppgraderer ? Visibility.Visible : Visibility.Collapsed;
        UpdateService.Felles.PropertyChanged += (_, _) => DispatcherQueue.TryEnqueue(Klar);
        Klar();
    }

    private readonly Border _oppgrader = new() { Child = new OppdateringsKnapp(), HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(0, 6, 0, 4) };
    private readonly Button _claude;
    public Button Claude => _claude;
    public string Soketekst { get => _sok.Text; set => _sok.Text = value; }
    public void FokusSok() { _sok.Focus(FocusState.Keyboard); _sok.SelectAll(); }

    private static Flyout Forklar(Func<UIElement?[]> innhold)
    {
        StackPanel p = Ui.Kolonne(7);
        p.MaxWidth = 340;
        var f = new Flyout { Content = p, Placement = FlyoutPlacementMode.BottomEdgeAlignedLeft };
        f.Opening += (_, _) => { p.Children.Clear(); Ui.Fyll(p, innhold()); foreach (Button b in p.Children.OfType<Button>()) b.Click += (_, _) => f.Hide(); };
        return f;
    }

    public void Oppdater()
    {
        Motor m = _s.Motor;
        DateOnly d = m.Tid.Dag(m.IDag);
        var no = System.Globalization.CultureInfo.GetCultureInfo("nb-NO");
        _dato.Text = d.ToString("dddd", no) + " · " + d.ToString("d. MMMM", no) + " · i dag";
        _tittel.Text = _side.Navn;
        _tittel.FontSize = _side.Navn.Length > 22 ? 24 : 32;
        _oppdater.Content = m.Laster ? Ui.Spinner(17) : Ui.Ikon("oppdater", 17, Ui.Topptekst);

        _linjer.Children.Clear();
        if (!m.Innlogget && _side.HarInnhold) _linjer.Children.Add(Ui.Flyt(Ui.T("Du er logget ut. Det du endrer, sendes når du logger inn.", 13, Ui.Topptekst), Ui.Knapp("Logg inn", () => _s.Aapne(new InnstillingerSide(_s, "konto")), "logginn", Stil.Hoved)).Med(0, 4));
        else if (m.HarVentende && m.Feil == null && !m.Laster && m.VentendeTekst.Length > 0 && _ventet) _linjer.Children.Add(Ui.T(m.VentendeTekst, 12, Ui.Topptekst));
        _ventet = m.HarVentende;

        bool hoved = _side.Liste == "idag" && m.Plakat == null && _side.HarInnhold;
        _tavle.Visibility = hoved ? Visibility.Visible : Visibility.Collapsed;
        if (hoved) Tavle(m);
        else
        {
            _bunn.Background = Ui.Topp;
            _varNadd = null;
        }
    }

    private bool _ventet;

    private void Tavle(Motor m)
    {
        Toppbilde t = m.Topp();
        bool strek = m.Innstillinger.Topp == "strekning";
        _under.Text = strek && t.Mal > 0 ? "poeng · " + t.Verdi + " av " + t.Mal + (m.Aktiv(Eksperiment.Dagsmal) ? " oppgaver" : "") : t.Undertekst;
        // Som på Mac: når målet er nådd, står det ikke lenger hvor mange av hvor mange
        _under.Visibility = t.Nadd ? Visibility.Collapsed : Visibility.Visible;
        _enhet.Text = strek && !t.Nadd ? Tekst.Antall(t.Gjort, "gjort", "gjort") : "poeng i dag";
        _stripe.Visibility = !strek && t.Mal > 0 && !t.Nadd ? Visibility.Visible : Visibility.Collapsed;
        _strekning.Visibility = strek && t.Mal > 0 && !t.Nadd ? Visibility.Visible : Visibility.Collapsed;
        if (strek) _strekning.Sett(t.Andel, t.Linje); else _stripe.Sett(t.Andel);
        var (gjort, mal) = m.HjemmeStatus();
        _hjem.Visibility = mal > 0 ? Visibility.Visible : Visibility.Collapsed;
        _hjem.Sett(mal > 0 ? gjort / (double)mal : 0);
        _hjem.Navn("Hjemme: " + gjort + " av " + mal + " i dag");

        // Målet er nådd: toppen blir feiringen
        _bunn.Background = t.Nadd ? Feiring : Ui.Topp;
        _nadd.Children.Clear();
        if (t.Nadd)
        {
            _nadd.Children.Add(Ui.Overskrift("Dagsmålet er nådd!", 21));
            ((TextBlock)_nadd.Children[0]).Foreground = Ui.Hvit;
            _nadd.Children.Add(Ui.T(m.GjortLinje() + ".", 14, Ui.Hvit));
            _nadd.Children.Add(Ui.T(m.AjourLinje(), 13, Ui.Topptekst).Med(0, 0, 0, 12));
            if (_varNadd == false) _s.SlippKonfetti();
        }
        if (!m.Laster || _varNadd != null) _varNadd = t.Nadd;

        Tall(m, t.Poeng);
        Brikker(m, t);
    }

    private static readonly LinearGradientBrush Feiring = new()
    {
        StartPoint = new(0, 0), EndPoint = new(0, 1),
        GradientStops = { new GradientStop { Color = ColorHelper.FromArgb(255, 0x04, 0x34, 0x2C), Offset = 0 }, new GradientStop { Color = ColorHelper.FromArgb(255, 0x0F, 0x6E, 0x56), Offset = 0.45 } },
    };

    private void Tall(Motor m, int poeng)
    {
        void Vis(double v) { _visPoeng = v; _tall.Text = ((int)Math.Round(v)).ToString(); }
        _tallknapp.Navn(poeng + " poeng i dag");
        if (m.SidenSist is { Ny: true } ny && _vistSiden != Nokkel(ny) && poeng == ny.Til)
        {
            _vistSiden = Nokkel(ny);
            _poeng = poeng;
            _teller?.Invoke();
            Vis(ny.Fra);
            Bevegelse.Om(Bevegelse.Paa ? 0.5 : 0, () => { _teller = Bevegelse.Kjor(ny.Fra, ny.Til, 1100, Vis); Pluss(ny.Pluss); });
            VisNye(ny);
            return;
        }
        if (poeng == _poeng) return;
        int fra = _poeng;
        _poeng = poeng;
        _teller?.Invoke();
        // Første tall ved oppstart teller opp fra null
        _teller = Bevegelse.Kjor(fra < 0 ? 0 : _visPoeng, poeng, fra < 0 ? 900 : 700, Vis);
        if (fra >= 0 && poeng > fra && m.Tid.Naa - m.SisteHandling < TimeSpan.FromSeconds(3))
        {
            Pluss(poeng - fra);
            Bevegelse.Sprett(_tall);
        }
    }

    private static string Nokkel(SidenSist n) => n.Dag + n.Fra + "-" + n.Til;

    private void Pluss(int n)
    {
        _pluss.Text = "+" + n;
        _pluss.Opacity = 1;
        Bevegelse.Sprett(_pluss);
        Bevegelse.Om(1.4, () => Bevegelse.Kjor(1, 0, 250, v => _pluss.Opacity = v));
    }

    /// <summary>Det som ga poeng mens Tor var borte, står litt og går ut én og én.</summary>
    private void VisNye(SidenSist ny)
    {
        _nye.Children.Clear();
        foreach (SidenSistRad r in ny.Rader.Take(6)) _nye.Children.Add(Sidenrad(r));
        _nye.Margin = new Thickness(0, 9, 0, 0);
        if (!Bevegelse.Paa) { Bevegelse.Om(6, () => { _nye.Children.Clear(); _nye.Margin = new Thickness(0); }); return; }
        int n = _nye.Children.Count;
        foreach (UIElement e in _nye.Children) Bevegelse.Inn(e);
        for (int i = 0; i < n; i++)
        {
            var e = (FrameworkElement)_nye.Children[i];
            Bevegelse.Om(2.2 + 0.15 * Math.Min(n, 6) + 0.45 * i, () => Bevegelse.Kjor(1, 0, 300, v => e.Opacity = v, () => { _nye.Children.Remove(e); if (_nye.Children.Count == 0) _nye.Margin = new Thickness(0); }));
        }
    }

    private static UIElement Sidenrad(SidenSistRad r) => Ui.Kolonner("a*", 9, Ui.Kapsel("+" + r.Poeng), Ui.T(r.Tittel + (r.Kilde.Length > 0 ? " · " + r.Kilde : ""), 13));

    // ---- Brikkene ----

    private void Brikker(Motor m, Toppbilde t)
    {
        var (andre, _) = m.AndreTing(m.IDag);
        string sig = string.Join('|', andre, t.Nadd, t.Mal == 0, t.Gjort, m.Aktiv(Eksperiment.Ajour) ? m.AjourTekst() + m.AjourTrend() : "", m.SidenSist?.Pluss, m.SidenSist?.Rader.Count,
            m.Innstillinger.Topp, string.Join(",", Kjeder.Grupper.Select(g => m.StegIDag(g.Id) + "" + m.HarApenRunde(g.Id))));
        if (sig == _brikkesig) return;
        _brikkesig = sig;
        _nivaa = -1;
        Tilpass(_brikker.ActualWidth);
    }

    /// <summary>Blir det trangt, kortes brikkene som på Mac: først går «Siden sist», så tekstene, til slutt navnene på husarbeidet.</summary>
    private void Tilpass(double bredde)
    {
        if (bredde <= 0) return;
        for (int n = 0; n <= 3; n++)
        {
            if (n != _nivaa) Lag(n);
            _venstre.Measure(new(double.PositiveInfinity, double.PositiveInfinity));
            _hoyre.Measure(new(double.PositiveInfinity, double.PositiveInfinity));
            if (_venstre.DesiredSize.Width + _hoyre.DesiredSize.Width + 9 <= bredde) return;
        }
    }

    private void Lag(int nivaa)
    {
        _nivaa = nivaa;
        Motor m = _s.Motor;
        _venstre.Children.Clear();
        _hoyre.Children.Clear();
        Toppbilde t = m.Topp();
        var (andre, _) = m.AndreTing(m.IDag);
        if (t.Mal == 0) _venstre.Children.Add(Brikke(t.Gjort + " gjort", "", () => new[] { Ui.T(m.GjortLinje(), 14) }));
        if (andre > 0 && !t.Nadd) _venstre.Children.Add(Brikke(nivaa >= 2 ? "+" + andre : "+" + andre + " andre", "Andre ting som ga poeng i dag", () => new UIElement?[]
        {
            Ui.T(m.GjortLinje(), 14), Ui.T("Andre ting er for eksempel e-post i Brev. De gir poeng, men teller ikke som gjøremål.", 13, Ui.Graa),
        }));
        if (m.Aktiv(Eksperiment.Ajour))
        {
            string a = m.AjourTekst();
            if (nivaa == 0 && a.StartsWith("Ajour ", StringComparison.Ordinal) && m.Ajourdato() is string dato) a = "Ajour " + Tekst.DagOgMaaned(dato);
            if (nivaa >= 2) a = a.Replace("Ajour ", "");
            Button b = Brikke(a, "Når du er ajour", () => new UIElement?[]
            {
                Ui.T(m.AjourLinje(), 14),
                m.AjourTrend() switch { Trend.Naermere => Ui.T("Datoen har kommet nærmere.", 13, Ui.Lys), Trend.Lenger => Ui.T("Datoen er lenger unna enn før.", 13, Ui.Graa), _ => null },
            });
            string? pil = m.AjourTrend() switch { Trend.Naermere => "pilned", Trend.Lenger => "pilopp", _ => null };
            if (pil != null) b.Content = Ui.Rad(6, Ui.T(a, 13, Ui.Topptekst), Ui.Ikon(pil, 11, Ui.Topptekst));
            _venstre.Children.Add(b);
        }
        if (nivaa <= 1 && m.SidenSist is { Pluss: > 0 } ny)
            _venstre.Children.Add(Brikke("Siden sist +" + ny.Pluss, "Poeng fra andre apper mens du var borte", () => ny.Rader.Select(r => (UIElement?)Sidenrad(r)).Prepend(Ui.T(ny.Tekst, 14)).ToArray()));
        foreach (Kjedegruppe g in Kjeder.Grupper)
        {
            int n = m.StegIDag(g.Id);
            bool aapen = m.HarApenRunde(g.Id);
            Button b = Ui.Knapp(nivaa >= 3 ? "" : g.Navn + (n > 0 ? " " + n : ""), null, Ui.Fra(g.Symbol), Stil.Topp, g.Navn + (aapen ? ", ikke ferdig" : ": " + n + " i dag"));
            b.Navn(g.Navn + (aapen ? ", ikke ferdig" : ", " + n + " i dag"));
            if (aapen) b.BorderBrush = Ui.Lys; else if (t.Nadd) b.BorderBrush = Ui.P(0x3FA88A);
            b.Flyout = Menyer.Sen(x => x.Husarbeid(_s, g.Id), FlyoutPlacementMode.BottomEdgeAlignedRight);
            _hoyre.Children.Add(b);
        }
    }

    private Button Brikke(string tekst, string hjelp, Func<UIElement?[]> innhold)
    {
        Button b = Ui.Knapp(tekst, null, null, Stil.Topp, hjelp);
        if (_s.Motor.Topp().Nadd) b.BorderBrush = Ui.P(0x3FA88A);
        b.Flyout = Forklar(innhold);
        return b;
    }
}

/// <summary>«Dagens strekning»: toget går mot målet, med stasjoner underveis.</summary>
internal sealed class Strekning : UserControl
{
    private readonly Canvas _c = new() { Height = 62 };
    private readonly TextBlock _linje = Ui.T("", 13, Ui.Topptekst);
    private double _andel = -1, _vist;
    private Action? _stopp;

    public Strekning()
    {
        Content = Ui.Kolonne(2, _c, _linje);
        SizeChanged += (_, _) => Tegn(_vist);
    }

    public void Sett(double andel, string linje)
    {
        _linje.Text = linje;
        this.Navn("Dagens strekning: " + (int)Math.Round(andel * 100) + " prosent. " + linje);
        if (andel == _andel) return;
        double fra = Math.Max(0, _andel);
        _andel = andel;
        _stopp?.Invoke();
        _stopp = Bevegelse.Kjor(fra, andel, 1100, Tegn);
    }

    private void Tegn(double a)
    {
        _vist = a;
        double b = ActualWidth - 16;
        if (b <= 0) return;
        _c.Children.Clear();
        void Legg(FrameworkElement e, double x, double y) { Canvas.SetLeft(e, x); Canvas.SetTop(e, y); _c.Children.Add(e); }
        Legg(new Border { Width = b, Height = 6, CornerRadius = new CornerRadius(3), Background = Ui.Spor }, 8, 29);
        Legg(new Border { Width = b * a, Height = 6, CornerRadius = new CornerRadius(3), Background = Ui.Lys }, 8, 29);
        foreach (double s in new[] { 0, 0.25, 0.5, 0.75, 1 })
        {
            Legg(new Ellipse { Width = 14, Height = 14, Fill = a >= s ? Ui.Lys : Ui.Topp, Stroke = a >= s ? Ui.Lys : Ui.Toppramme, StrokeThickness = 2 }, 8 + b * s - 7, 25);
            if (s > 0) Legg(Ui.T(s == 1 ? "Mål" : (int)(s * 100) + "", 11, Ui.Topptekst), 8 + b * s - (s == 1 ? 16 : 7), 43);
        }
        Legg(Ui.Ikon("tog", 22, Ui.Hvit), Math.Clamp(8 + b * a - 12, 0, b - 8), 0);
    }
}
