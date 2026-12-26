using Windows.ApplicationModel.DataTransfer;
using Microsoft.UI.Xaml.Shapes;

namespace Almanakk.Skjerm;

/// <summary>Hendelsen som dras akkurat nå.</summary>
internal static class Dratt
{
    public static Hendelse? Naa { get; set; }

    public static void Gjor(UIElement e, Hendelse h, Motor m)
    {
        if (!m.Lager.KanEndres(h)) return;
        e.CanDrag = true;
        e.DragStarting += (_, a) => { Naa = h; a.Data.SetText(h.Tittel); a.Data.RequestedOperation = DataPackageOperation.Move; };
        e.DropCompleted += (_, _) => Naa = null;
    }

    public static bool Over(DragEventArgs e, Func<Hendelse, string> tekst)
    {
        if (Naa is not { } h) return false;
        e.AcceptedOperation = DataPackageOperation.Move;
        e.DragUIOverride.Caption = tekst(h);
        e.DragUIOverride.IsGlyphVisible = false;
        e.Handled = true;
        return true;
    }
}

/// <summary>Måneden: ruller uke for uke uten ende, stanser på hele uker, og viser alltid seks uker.</summary>
internal sealed class MaanedVisning(Skall skall)
{
    private const int Uker = 260;
    private const double Ukekolonne = 28, Hode = 24;
    private readonly Dictionary<int, Canvas> _tegnet = [];
    private Canvas _lerret = null!;
    private ScrollViewer _rull = null!;
    private Grid _hode = null!;
    private FrameworkElement? _flate;
    private DateTimeOffset _foerste;   // mandagen i uke 0
    private double _uke = 100, _bredde;
    private int _hopp = -1;
    private bool _flytter;
    private Motor M => skall.Motor;

    public FrameworkElement Flate => _flate ??= Bygg();

    private FrameworkElement Bygg()
    {
        _lerret = new() { Background = Ui.P(Ui.Bunn), AllowDrop = true };
        _rull = new() { Content = _lerret, HorizontalScrollMode = ScrollMode.Disabled, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, VerticalScrollBarVisibility = ScrollBarVisibility.Hidden };
        _hode = new() { Height = Hode, BorderBrush = Ui.P(Ui.Linje), BorderThickness = new(0, 0, 0, 1) };
        _hode.ColumnDefinitions.Add(new() { Width = new(Ukekolonne) });
        for (int i = 0; i < 7; i++)
        {
            _hode.ColumnDefinitions.Add(new() { Width = new(1, GridUnitType.Star) });
            var t = Ui.T(Norsk.Ukedagsbokstaver[i], 12, Ui.Dempet).Navn(Norsk.Ukedager[i]);
            t.HorizontalAlignment = HorizontalAlignment.Center;
            var k = new Border { BorderBrush = Ui.P(Ui.Linje), BorderThickness = new(1, 0, 0, 0), Child = t };
            Grid.SetColumn(k, i + 1);
            _hode.Children.Add(k);
        }
        var g = new Grid();
        g.RowDefinitions.Add(new() { Height = GridLength.Auto }); g.RowDefinitions.Add(new() { Height = new(1, GridUnitType.Star) });
        Grid.SetRow(_rull, 1);
        g.Children.Add(_hode); g.Children.Add(_rull);

        _rull.SizeChanged += (_, e) =>
        {
            if (e.NewSize.Height < 60 || e.NewSize.Width < 100) return;
            double topp = Topp;
            _uke = Math.Floor(e.NewSize.Height / Ukerad.SynligeUker * 2) / 2;
            _bredde = e.NewSize.Width;
            (_lerret.Width, _lerret.Height) = (_bredde, _uke * Uker);
            Toem();
            if (_hopp < 0) Oppdater(); else { Rull(Math.Round(topp)); Fyll(); }
        };
        _rull.ViewChanged += (_, e) =>
        {
            Fyll();
            if (e.IsIntermediate || _flytter) return;
            double uke = _rull.VerticalOffset / _uke, hel = Math.Round(uke);
            if (Math.Abs(uke - hel) > 0.01) { _rull.ChangeView(null, hel * _uke, null); return; }
            // Nær enden flyttes begynnelsen, så rullingen aldri stopper
            if (hel is < 30 or > Uker - 40) { Sentrer(Tid.LeggTilDager(_foerste, 7 * (int)hel)); }
            M.Navigasjon.SynligMaaned = Ukerad.SynligMaaned(Tid.LeggTilDager(_foerste, 7 * Toppuke));
        };
        _lerret.DoubleTapped += (_, e) => { if (Treff(e.GetPosition(_lerret)) is { } dag) skall.NyttSkjema(Utkast.Paa(dag)); };
        _lerret.Tapped += (_, e) => { if (Treff(e.GetPosition(_lerret)) is { } dag) M.Navigasjon.VelgDag(dag); };
        _lerret.RightTapped += (_, e) =>
        {
            if (Treff(e.GetPosition(_lerret)) is not { } dag) return;
            e.Handled = true;
            var meny = new MenuFlyout();
            foreach (var (tekst, gjor) in new (string, Action)[] { ("Ny hendelse her", () => skall.NyttSkjema(Utkast.Paa(dag))), ("Vis dagen", () => VisDagen(dag)) })
            {
                var p = new MenuFlyoutItem { Text = tekst };
                p.Click += (_, _) => Appvert.Vern(tekst, gjor);
                meny.Items.Add(p);
            }
            meny.ShowAt(_lerret, e.GetPosition(_lerret));
        };
        _lerret.DragOver += (_, e) => { if (Treff(e.GetPosition(_lerret)) is { } dag) Dratt.Over(e, _ => "Flytt til " + Norsk.Dato(dag, "EEEE d. MMMM")); };
        _lerret.Drop += (_, e) =>
        {
            if (Dratt.Naa is not { } h || Treff(e.GetPosition(_lerret)) is not { } dag) return;
            e.Handled = true;
            Dratt.Naa = null;
            Appvert.Vern("Flytt", () => skall.Flytt(h, Tid.LeggTilDager(h.Start, Tid.DagerMellom(h.Start, dag))));
        };
        return g;
    }

    /// <summary>Uka som skal stå øverst. Satt mens lerretet ennå ikke har rukket å få den nye høyden.</summary>
    private double? _maal;
    private double Topp => _maal ?? (_uke > 0 ? _rull.VerticalOffset / _uke : 0);
    private int Toppuke => (int)Math.Round(Topp);
    private double Kolonne => (_bredde - Ukekolonne) / 7;

    private DateTimeOffset? Treff(Windows.Foundation.Point p) =>
        p.X < Ukekolonne || _uke <= 0 ? null : Tid.LeggTilDager(_foerste, 7 * (int)(p.Y / _uke) + Math.Clamp((int)((p.X - Ukekolonne) / Kolonne), 0, 6));

    private void VisDagen(DateTimeOffset dag) { M.Navigasjon.VelgDag(dag); M.Navigasjon.Visning = Visning.Dag; }

    private void Toem() { _lerret.Children.Clear(); _tegnet.Clear(); }

    private void Rull(double uke)
    {
        _flytter = true;
        _maal = uke;
        Prov(10);
        // Rett etter en endring av størrelsen godtar ikke rullefeltet en ny plass før det er lagt ut på nytt
        void Prov(int igjen)
        {
            if (_maal != uke) return;
            if (Math.Abs(_rull.VerticalOffset - uke * _uke) < 1 || igjen == 0) { _maal = null; _flytter = false; Fyll(); return; }
            _rull.ChangeView(null, uke * _uke, null, true);
            _rull.DispatcherQueue.TryEnqueue(Microsoft.UI.Dispatching.DispatcherQueuePriority.Low, () => Prov(igjen - 1));
        }
    }

    /// <summary>Legger uka midt i lerretet, med samme uke øverst på skjermen.</summary>
    private void Sentrer(DateTimeOffset mandag)
    {
        _foerste = Tid.LeggTilDager(mandag, -7 * (Uker / 2));
        Toem();
        Rull(Uker / 2);
        Fyll();
    }

    /// <summary>Piltastene: ruller bare når dagen ikke er på skjermen.</summary>
    public void VisDag(DateTimeOffset dag)
    {
        int uke = Tid.DagerMellom(_foerste, Tid.Mandag(dag)) / 7, topp = Toppuke;
        if (uke < topp) _rull.ChangeView(null, uke * _uke, null);
        else if (uke >= topp + Ukerad.SynligeUker) _rull.ChangeView(null, (uke - Ukerad.SynligeUker + 1) * _uke, null);
    }

    public void Oppdater()
    {
        if (_bredde == 0) return;
        var nav = M.Navigasjon;
        if (_hopp != nav.Hopp)
        {
            bool foerste = _hopp < 0;
            _hopp = nav.Hopp;
            var topp = Ukerad.ToppFor(nav.SynligMaaned ?? nav.Dato);
            int uke = Tid.DagerMellom(_foerste, topp) / 7;
            if (foerste || uke is < 20 or > Uker - 30 || Math.Abs(uke - Toppuke) > 30) Sentrer(topp);
            else _rull.ChangeView(null, uke * _uke, null);
        }
        Toem();
        Fyll();
    }

    private void Fyll()
    {
        int topp = (int)Math.Floor(Topp);
        for (int u = Math.Max(0, topp - 2); u <= Math.Min(Uker - 1, topp + Ukerad.SynligeUker + 2); u++)
            if (!_tegnet.ContainsKey(u))
            {
                var c = Uke(Tid.LeggTilDager(_foerste, 7 * u));
                Canvas.SetTop(c, u * _uke);
                _tegnet[u] = c;
                _lerret.Children.Add(c);
            }
        foreach (int u in _tegnet.Keys.Where(u => u < topp - 6 || u > topp + Ukerad.SynligeUker + 6).ToList()) { _lerret.Children.Remove(_tegnet[u]); _tegnet.Remove(u); }
    }

    // ---- Én uke ----

    private Canvas Uke(DateTimeOffset mandag)
    {
        var nav = M.Navigasjon;
        var naa = M.Naa();
        var maaned = M.VistMaaned;
        double b = Kolonne, topp = Ukerad.Topp + 2, linje = Ukerad.Linjehoeyde + 1;
        var c = new Canvas { Width = _bredde, Height = _uke, Clip = new RectangleGeometry { Rect = new(0, 0, _bredde, _uke) } };
        void Legg(FrameworkElement e, double x, double y, double w = double.NaN, double h = double.NaN) { Canvas.SetLeft(e, x); Canvas.SetTop(e, y); if (!double.IsNaN(w)) e.Width = Math.Max(1, w); if (!double.IsNaN(h)) e.Height = Math.Max(1, h); c.Children.Add(e); }
        Legg(new Rectangle { Fill = Ui.P(Ui.Linje), IsHitTestVisible = false }, 0, _uke - 1, _bredde, 1);
        for (int i = 0; i < 7; i++) Legg(new Rectangle { Fill = Ui.P(Ui.Linje), IsHitTestVisible = false }, Ukekolonne + i * b, 0, 1, _uke);

        var rad = Ukerad.Lag(mandag, Ukerad.Linjer(_uke, topp, linje), M.Lager.VisteHendelser, h => M.Lager.Kalender(h.KalenderNokkel)?.Navn, M.Innstillinger.Verdi);
        var nr = Ui.T(rad.Ukenummer.ToString(), 11, Ui.Dempet); nr.HorizontalAlignment = HorizontalAlignment.Center;
        Legg(new Trykkflate(new Border { Background = Ui.P(Ui.Klar), Child = nr }, "Uke " + rad.Ukenummer, () => { nav.VelgDag(mandag); nav.Visning = Visning.Uke; }) { IsTabStop = false }.Navn("Uke " + rad.Ukenummer, "Vis uka"), 0, 4, Ukekolonne, 18);

        for (int i = 0; i < 7; i++)
        {
            var r = rad.Dager[i];
            var dag = r.Dag;
            double x = Ukekolonne + i * b, dempet = Tid.SammeMaaned(dag, maaned) ? 1 : 0.42;
            bool idag = Tid.SammeDag(dag, naa), valgt = Tid.SammeDag(dag, nav.Dato);
            if (valgt) Legg(new Rectangle { Fill = Ui.P(Ui.Gjennom(Ui.Blaa, 0.12)), IsHitTestVisible = false }, x + 1, 0, b - 1, _uke - 1);
            var tall = Ui.T(r.Tekst(maaned), 12, idag ? Ui.C(0xFFFFFF) : Ui.Tekst, bryt: false);
            var pille = new Border { Background = Ui.P(idag ? Ui.Blaa : Ui.Klar), CornerRadius = new(9), Padding = idag ? new(6, 0, 6, 1) : new(1, 0, 6, 1), Child = tall, HorizontalAlignment = HorizontalAlignment.Left };
            Legg(new Trykkflate(pille, Norsk.Dato(dag, "EEEE d. MMMM") + (idag ? ", i dag" : ""), () => VisDagen(dag)) { Opacity = dempet }.Navn(Norsk.Dato(dag, "EEEE d. MMMM") + (idag ? ", i dag" : ""), "Vis dagen"), x + 5, 4);
            if (M.Vaer.Paa(dag) is { } v && b > 74)
            {
                var vaer = Ui.Rad(4, Ui.Ikon(Vaerikon.Glyf(v.Symbol), 11, Ui.Dempet), Ui.T(v.Tekst.Split(',')[0], 11, Ui.Dempet, bryt: false));
                vaer.Navn(v.Ord + ", " + v.Temperatur, v.Ord + ", " + v.Temperatur);
                vaer.HorizontalAlignment = HorizontalAlignment.Right;
                Legg(new Border { Child = vaer }, x + b - 60, 5, 54);
            }
            double y = topp + r.Reservert * linje;
            foreach (var h in r.Viste) { Legg(Linje(h, b - 8, linje, dempet), x + 5, y); y += linje; }
            if (r.TilTekst is { } til)
                Legg(new Trykkflate(new Border { Background = Ui.P(Ui.Klar), Child = Ui.T(til, 11, Ui.Lenke, bryt: false) }, til, () => VisDagen(dag)).Navn(til + " " + Norsk.Dato(dag, "EEEE d. MMMM"), "Vis hele dagen"), x + 5, Math.Min(y + 1, _uke - 19), b - 8, 16);
        }
        foreach (var bn in rad.Baand)
        {
            double x0 = Ukekolonne + bn.X0 * b + 4, x1 = Ukekolonne + bn.X1 * b - 3;
            Legg(Band(bn, x1 - x0, linje - 2), x0, topp + bn.Linje * linje);
        }
        return c;
    }

    private string Skjermleser(Hendelse h) => h.Tittel + ", " + Naartekst.Lang(h, M.Naa()) + (JobbNotat.HarForslag(h.Notat) ? ", endret i TPO" : "") + (h.ErForslag ? ", forslag fra Gjøreliste" : "");

    private FrameworkElement Gjor(UIElement innhold, Hendelse h, DateTimeOffset? dag)
    {
        var t = new Trykkflate(innhold, Skjermleser(h), () => skall.VisHendelse(h, dag));
        ToolTipService.SetToolTip(t, h.Tittel + "\n" + Naartekst.Lang(h, M.Naa()) + (h.Sted is { Length: > 0 } s ? "\n" + s : ""));
        t.ContextFlyout = skall.Meny(h);
        t.RightTapped += (_, e) => e.Handled = true;
        Dratt.Gjor(t, h, M);
        return t;
    }

    private FrameworkElement Linje(Hendelse h, double bredde, double hoyde, double dempet)
    {
        var kal = M.Lager.Kalender(h.KalenderNokkel);
        bool tpo = JobbNotat.HarForslag(h.Notat) && JobbNotat.ErJobb(kal?.Navn);
        // Bredden klippes rett av, uten prikker, som på Mac
        var rad = Ui.Rad(4, tpo ? Ui.Ikon("\uE7BA", 10, Ui.Oransje) : Ui.Prikk(h.ErForslag ? Ui.Oransje : Ui.Hex(kal?.Farge ?? "#4285F4"), 6),
            Ui.T($"{Norsk.Klokke(h.Start)} {JobbNotat.KortTittel(h.Tittel, kal?.Navn)}", 12, tpo || h.ErForslag ? Ui.Oransje : Ui.Tekst, bryt: false));
        var g = new Grid { Width = bredde, Height = hoyde - 1, Background = Ui.P(M.Navigasjon.Valgt == h.Id ? Ui.Gjennom(Ui.Blaa, 0.35) : Ui.Klar), Clip = new RectangleGeometry { Rect = new(0, 0, bredde, hoyde) }, Opacity = dempet };
        if (tpo || h.ErForslag) rad.Margin = new(5, 0, 0, 0);
        g.Children.Add(rad);
        if (tpo || h.ErForslag) g.Children.Add(new Rectangle { Stroke = Ui.P(Ui.Oransje), StrokeThickness = 1, RadiusX = 3, RadiusY = 3, StrokeDashArray = h.ErForslag ? [3, 2] : null });
        return Gjor(g, h, null);
    }

    private FrameworkElement Band(Baand b, double bredde, double hoyde)
    {
        var h = b.Hendelse;
        var kal = M.Lager.Kalender(h.KalenderNokkel);
        var farge = h.ErForslag ? Ui.Oransje : Ui.Hex(kal?.Farge ?? "#4285F4");
        bool tpo = JobbNotat.HarForslag(h.Notat) && JobbNotat.ErJobb(kal?.Navn);
        var stil = b.Slutten ? M.Innstillinger.Verdi.VaktsluttStil : VaktsluttStil.Vanlig;
        double styrke = stil == VaktsluttStil.Vanlig ? 0.42 : stil == VaktsluttStil.Lysere ? 0.2 : 0.16;
        var g = new Grid { Width = Math.Max(4, bredde), Height = hoyde, Clip = new RectangleGeometry { Rect = new(0, 0, Math.Max(4, bredde), hoyde) } };
        g.Children.Add(new Border { Background = Ui.P(Ui.Gjennom(farge, h.ErForslag ? 0.15 : styrke)), CornerRadius = new(3) });
        if (stil == VaktsluttStil.Skravert)
            for (double x = -hoyde; x < bredde; x += 6) g.Children.Add(new Line { X1 = x, Y1 = hoyde, X2 = x + hoyde, Y2 = 0, Stroke = Ui.P(Ui.Gjennom(farge, 0.45)), StrokeThickness = 1.2 });
        bool valgt = M.Navigasjon.Valgt == h.Id;
        g.Children.Add(new Rectangle { Stroke = Ui.P(tpo || h.ErForslag ? Ui.Oransje : valgt ? Ui.C(0xFFFFFF) : Ui.Gjennom(farge, 0.75)), StrokeThickness = tpo || valgt ? 1.5 : 0.75, RadiusX = 3, RadiusY = 3, StrokeDashArray = h.ErForslag ? [3, 2] : null });
        string tekst = JobbNotat.KortTittel(h.Tittel, kal?.Navn);
        var t = Ui.Rad(4, tpo ? Ui.Ikon("\uE7BA", 10, Ui.Oransje) : null, Ui.T(tekst, 12, Ui.C(0xFFFFFF), bryt: false));
        t.Margin = new(6, -1, 0, 0);
        g.Children.Add(t);
        return Gjor(g, h, null);
    }
}
