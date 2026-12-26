using Microsoft.UI.Xaml.Shapes;

namespace Almanakk.Skjerm;

/// <summary>Dag og uke: timerutenettet, med heldags øverst. I dagen står også dagoversikten til høyre.</summary>
internal sealed class TimeVisning(Skall skall)
{
    private const double Time = Timeblokk.Timehoeyde, Marg = Timeblokk.Marg;
    private Canvas _lerret = null!, _hode = null!;
    private ScrollViewer _rull = null!, _oversikt = null!;
    private Line? _naastrek;
    private FrameworkElement? _flate;
    private Timevisning? _v;
    private bool _aapnet;
    private double _bredde;
    private Motor M => skall.Motor;
    private bool Uke => M.Navigasjon.Visning == Visning.Uke;

    public FrameworkElement Flate => _flate ??= Bygg();

    private FrameworkElement Bygg()
    {
        _hode = new() { Background = Ui.P(Ui.Bunn) };
        _lerret = new() { Height = 24 * Time, Background = Ui.P(Ui.Bunn), AllowDrop = true };
        _rull = new() { Content = _lerret, HorizontalScrollMode = ScrollMode.Disabled, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled };
        _oversikt = new() { Width = 300, HorizontalScrollMode = ScrollMode.Disabled, BorderBrush = Ui.P(Ui.Linje), BorderThickness = new(1, 0, 0, 0), Background = Ui.P(Ui.Flate) };
        var g = new Grid();
        g.RowDefinitions.Add(new() { Height = GridLength.Auto }); g.RowDefinitions.Add(new() { Height = new(1, GridUnitType.Star) });
        Grid.SetRow(_rull, 1);
        g.Children.Add(_hode); g.Children.Add(_rull);
        var ytre = Ui.Delt(g, _oversikt, 0);
        g.SizeChanged += (_, e) => { if (Math.Abs(e.NewSize.Width - _bredde) > 0.5) { _bredde = e.NewSize.Width; Oppdater(); } };
        ytre.SizeChanged += (_, _) => Oversikt();
        _rull.Loaded += (_, _) =>
        {
            if (_aapnet) return;
            _aapnet = true;
            _rull.UpdateLayout();
            _rull.ChangeView(null, Timeblokk.Foerstetime * Time - 8, null, true);
        };
        _lerret.DoubleTapped += (_, e) => { if (Treff(e.GetPosition(_lerret)) is var (dag, t)) skall.NyPaa(Timeblokk.KlikketTid(t, dag)); };
        _lerret.RightTapped += (_, e) =>
        {
            if (Treff(e.GetPosition(_lerret)) is not var (dag, t)) return;
            e.Handled = true;
            var ny = new MenuFlyoutItem { Text = "Ny hendelse her" };
            ny.Click += (_, _) => Appvert.Vern("Ny hendelse", () => skall.NyPaa(Timeblokk.KlikketTid(t, dag)));
            var m = new MenuFlyout(); m.Items.Add(ny);
            m.ShowAt(_lerret, e.GetPosition(_lerret));
        };
        _lerret.DragOver += (_, e) =>
        {
            if (Treff(e.GetPosition(_lerret)) is var (dag, t)) Dratt.Over(e, _ => "Flytt til " + Norsk.Dato(Timeblokk.SluppetTid(t - _tak, dag), "EEEE HH:mm"));
        };
        _lerret.Drop += (_, e) =>
        {
            if (Dratt.Naa is not { } h || Treff(e.GetPosition(_lerret)) is not var (dag, t)) return;
            e.Handled = true;
            Dratt.Naa = null;
            var til = h.HeleDagen ? dag : Timeblokk.SluppetTid(t - _tak, dag);
            Appvert.Vern("Flytt", () => skall.Flytt(h, til));
        };
        var klokke = skall.DispatcherQueue.CreateTimer();
        klokke.Interval = TimeSpan.FromSeconds(30);
        klokke.Tick += (_, _) => Appvert.Vern("Nå-streken", Naastrek);
        klokke.Start();
        return ytre;
    }

    /// <summary>Hvor i hendelsen musa tok tak, i timer, så den lander der toppen vises.</summary>
    private double _tak;
    private int Dager => _v?.Dager.Count ?? 1;
    private double Kolonne => Math.Max(20, (_bredde - Marg - 6) / Dager);

    private (DateTimeOffset, double)? Treff(Windows.Foundation.Point p) =>
        _v == null || p.X < Marg ? null : (_v.Dager[Math.Clamp((int)((p.X - Marg) / Kolonne), 0, Dager - 1)], p.Y / Time);

    private static void Legg(Canvas c, FrameworkElement e, double x, double y, double w = double.NaN, double h = double.NaN)
    { Canvas.SetLeft(e, x); Canvas.SetTop(e, y); if (!double.IsNaN(w)) e.Width = Math.Max(1, w); if (!double.IsNaN(h)) e.Height = Math.Max(1, h); c.Children.Add(e); }

    public void Oppdater()
    {
        if (_bredde == 0) return;
        _v = Timevisning.Lag(M.Navigasjon.Dato, Uke, M.Lager.VisteHendelser);
        Hodet();
        _lerret.Children.Clear();
        double b = Kolonne;
        _lerret.Width = _bredde;
        for (int t = 0; t < 24; t++)
        {
            if (t > 0) { var tid = Ui.T($"{t:00}:00", 11, Ui.Dempet, bryt: false); Legg(_lerret, tid, 12, t * Time - 8); }
            Legg(_lerret, new Rectangle { Fill = Ui.P(Ui.C(0x323235)), IsHitTestVisible = false }, Marg, t * Time, _bredde - Marg, 1);
            Legg(_lerret, new Rectangle { Fill = Ui.P(Ui.C(0x242426)), IsHitTestVisible = false }, Marg, (t + 0.5) * Time, _bredde - Marg, 1);
        }
        for (int i = 0; i < Dager; i++)
        {
            double x = Marg + i * b;
            if (Uke && Tid.SammeDag(_v.Dager[i], M.Navigasjon.Dato)) Legg(_lerret, new Rectangle { Fill = Ui.P(Ui.Gjennom(Ui.Blaa, 0.06)), IsHitTestVisible = false }, x, 0, b, 24 * Time);
            Legg(_lerret, new Rectangle { Fill = Ui.P(Ui.Linje), IsHitTestVisible = false }, x, 0, 1, 24 * Time);
            foreach (var bl in _v.Blokker[i])
            {
                double w = (b - 5) / bl.Kolonner, y = bl.FraTime * Time, h = Math.Max(Timeblokk.MinHoeyde, (bl.TilTime - bl.FraTime) * Time - 2);
                Legg(_lerret, Blokk(bl, _v.Dager[i], w - 2, h), x + 3 + bl.Kolonne * w, y + 1);
            }
        }
        _naastrek = null;
        Naastrek();
        Oversikt();
    }

    private void Naastrek()
    {
        if (_v == null) return;
        if (_naastrek != null) _lerret.Children.Remove(_naastrek);
        _naastrek = null;
        int i = _v.Dager.ToList().FindIndex(d => Tid.SammeDag(d, M.Naa()));
        if (i < 0) return;
        double y = Tid.Klokketimer(M.Naa(), Tid.DagStart(M.Naa())) * Time, x = Marg + i * Kolonne;
        _naastrek = new Line { X1 = x, X2 = x + Kolonne, Y1 = y, Y2 = y, Stroke = Ui.P(Ui.Blaa), StrokeThickness = 2, IsHitTestVisible = false };
        _lerret.Children.Add(_naastrek);
    }

    private void Hodet()
    {
        _hode.Children.Clear();
        double b = Kolonne, topp = 40;
        var nav = M.Navigasjon;
        if (!Uke) topp = 6;
        else for (int i = 0; i < Dager; i++)
        {
            var dag = _v!.Dager[i];
            bool idag = Tid.SammeDag(dag, M.Naa());
            var tekst = Ui.T(b > 90 ? Norsk.StorForst(Norsk.UkedagerKort[i].TrimEnd('.')) + " " + Tid.Dagtall(dag) : Norsk.Ukedagsbokstaver[i] + " " + Tid.Dagtall(dag), 13, idag ? Ui.C(0xFFFFFF) : Ui.Tekst, bryt: false);
            var pille = new Border { Background = Ui.P(idag ? Ui.Blaa : Ui.Klar), CornerRadius = new(9), Padding = new(7, 1, 7, 2), Child = tekst, HorizontalAlignment = HorizontalAlignment.Left };
            var v = M.Vaer.Paa(dag);
            var rad = Ui.Delt(pille, v == null || b < 110 ? null : Ui.Rad(4, Ui.Ikon(Vaerikon.Glyf(v.Symbol), 12, Ui.Dempet), Ui.T(v.Tekst.Split(',')[0], 12, Ui.Dempet, bryt: false)), 2);
            rad.Background = Ui.P(Ui.Klar);
            string navn = Norsk.Dato(dag, "EEEE d. MMMM");
            Legg(_hode, new Trykkflate(rad, navn, () => { nav.VelgDag(dag); nav.Visning = Visning.Dag; }).Navn(navn, "Vis dagen" + (v == null ? "" : ". " + v.Ord + ", " + v.Temperatur)), Marg + i * b + 2, 8, b - 8, 26);
        }
        foreach (var bn in _v!.Baand)
        {
            double x0 = Marg + bn.X0 * b + 3, x1 = Marg + bn.X1 * b - 3;
            Legg(_hode, Baand(bn.Hendelse, x1 - x0), x0, topp + bn.Linje * (Timeblokk.Baandlinje + 1));
        }
        if (_v.Baand.Count > 0) { var t = Ui.T("hele dagen", 9, Ui.Dempet, bryt: false); Legg(_hode, t, 4, topp + 3); }
        _hode.Height = topp + _v.Baandlinjer * (Timeblokk.Baandlinje + 1) + 5;
        Legg(_hode, new Rectangle { Fill = Ui.P(Ui.C(0x3A3A3C)), IsHitTestVisible = false }, 0, _hode.Height - 1, _bredde, 1);
    }

    private FrameworkElement Gjor(UIElement innhold, Hendelse h, DateTimeOffset? dag, bool dras = true)
    {
        var t = new Trykkflate(innhold, h.Tittel + ", " + Naartekst.Lang(h, M.Naa()), () => skall.VisHendelse(h, dag)) { ContextFlyout = skall.Meny(h) };
        ToolTipService.SetToolTip(t, h.Tittel + "\n" + Naartekst.Lang(h, M.Naa()) + (h.Sted is { Length: > 0 } s ? "\n" + s : ""));
        t.RightTapped += (_, e) => e.Handled = true;
        t.PointerPressed += (_, e) => _tak = dag is { } d && h.Start >= Tid.DagStart(d) ? e.GetCurrentPoint(t).Position.Y / Time : 0;
        if (dras) Dratt.Gjor(t, h, M);
        return t;
    }

    private (Color Farge, bool Tpo, string Tittel) Utseende(Hendelse h)
    {
        var kal = M.Lager.Kalender(h.KalenderNokkel);
        return (h.ErForslag ? Ui.Oransje : Ui.Hex(kal?.Farge ?? "#4285F4"), JobbNotat.HarForslag(h.Notat) && JobbNotat.ErJobb(kal?.Navn), JobbNotat.KortTittel(h.Tittel, kal?.Navn));
    }

    private FrameworkElement Baand(Hendelse h, double bredde)
    {
        var (farge, tpo, tittel) = Utseende(h);
        var t = Ui.T(tittel, 12, Ui.C(0xFFFFFF), bryt: false); t.Margin = new(7, -1, 4, 0);
        var g = new Grid { Width = Math.Max(4, bredde), Height = Timeblokk.Baandlinje - 1, Clip = new RectangleGeometry { Rect = new(0, 0, Math.Max(4, bredde), Timeblokk.Baandlinje) } };
        g.Children.Add(new Border { Background = Ui.P(Ui.Gjennom(farge, 0.42)), CornerRadius = new(3), BorderBrush = Ui.P(tpo ? Ui.Oransje : Ui.Gjennom(farge, 0.75)), BorderThickness = new(tpo ? 1.5 : 0.75), Child = t });
        return Gjor(g, h, null);
    }

    private FrameworkElement Blokk(Timeblokk bl, DateTimeOffset dag, double bredde, double hoyde)
    {
        var h = bl.Hendelse;
        var (farge, tpo, tittel) = Utseende(h);
        var tekst = Ui.Stabel(0, Ui.Rad(4, bl.Fortsetter ? Ui.Ikon("\uE74A", 10, Ui.Dempet).Navn("Begynte dagen før") : null, tpo ? Ui.Ikon("\uE7BA", 11, Ui.Oransje) : null, null));
        var over = new TextBlock { Text = tittel, FontSize = 12, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, TextWrapping = hoyde > 40 ? TextWrapping.Wrap : TextWrapping.NoWrap, TextTrimming = TextTrimming.Clip, Foreground = Ui.P(Ui.C(0xFFFFFF)) };
        if (((StackPanel)tekst.Children[0]).Children.Count == 0) tekst.Children.Clear();
        tekst.Children.Add(over);
        if (hoyde > 32) tekst.Children.Add(Ui.T($"{Norsk.Klokke(h.Start)}–{Norsk.Klokke(h.Slutt)}", 11, Ui.C(0xD5D5D8), bryt: false));
        if (hoyde > 50 && h.Sted is { Length: > 0 } s) tekst.Children.Add(Ui.T(s, 11, Ui.C(0xD5D5D8)));
        tekst.Margin = new(8, hoyde < 22 ? 0 : 3, 4, 0);
        var g = new Grid { Width = Math.Max(6, bredde), Height = hoyde, Clip = new RectangleGeometry { Rect = new(0, 0, Math.Max(6, bredde), hoyde) } };
        g.Children.Add(new Border { Background = Ui.P(Ui.Bunn), CornerRadius = new(4) });
        g.Children.Add(new Border { Background = Ui.P(Ui.Gjennom(farge, h.ErForslag ? 0.12 : 0.32)), CornerRadius = new(4), BorderBrush = Ui.P(tpo ? Ui.Oransje : M.Navigasjon.Valgt == h.Id ? Ui.C(0xFFFFFF) : Ui.Klar), BorderThickness = new(tpo || M.Navigasjon.Valgt == h.Id ? 1.5 : 0) });
        if (h.ErForslag) g.Children.Add(new Rectangle { Stroke = Ui.P(Ui.Oransje), StrokeDashArray = [3, 2], RadiusX = 4, RadiusY = 4 });
        g.Children.Add(new Border { Background = Ui.P(farge), Width = 3, HorizontalAlignment = HorizontalAlignment.Left, CornerRadius = new(2, 0, 0, 2) });
        g.Children.Add(tekst);
        return Gjor(g, h, dag);
    }

    /// <summary>Dagen i klartekst ved siden av rutenettet. I et smalt vindu er det bare plass til rutenettet.</summary>
    private void Oversikt()
    {
        bool vis = !Uke && Flate.ActualWidth > 900;
        _oversikt.Visibility = vis ? Visibility.Visible : Visibility.Collapsed;
        if (!vis) return;
        var dag = M.Navigasjon.Dato;
        var alle = M.Lager.VisteHendelser(dag);
        var s = Ui.Stabel(2, new TextBlock { Text = "Dagen", FontFamily = Ui.Serif, FontSize = 19, Foreground = Ui.P(Ui.Topptekst) });
        if (M.Vaer.Paa(dag) is { } v) s.Children.Add(Ui.Rad(8, Ui.Ikon(Vaerikon.Glyf(v.Symbol), 15, Ui.Dempet), Ui.T(v.Ord + ", " + v.Temperatur, 13, Ui.Dempet)));
        s.Children.Add(new Border { Height = 8 });
        if (alle.Count == 0) s.Children.Add(Ui.T("Ingen hendelser denne dagen.", 13, Ui.Dempet));
        foreach (var h in alle) s.Children.Add(Hendelsesrad.Lag(skall, h, dag));
        s.Children.Add(new Border { Height = 8 });
        var ny = Ui.Knapp("\uE710", "Ny hendelse denne dagen", () => skall.NyttSkjema(Utkast.Paa(dag)));
        ny.HorizontalAlignment = HorizontalAlignment.Left;
        s.Children.Add(ny);
        s.Margin = new(18, 14, 18, 24);
        _oversikt.Content = s;
    }
}

/// <summary>En hendelse på en linje med tid, farge, navn og sted. Den samme i lista, søket, dagen, hendelsen og kurven.</summary>
internal static class Hendelsesrad
{
    public static FrameworkElement Lag(Skall skall, Hendelse h, DateTimeOffset dag, bool medDato = false, Action? trykk = null)
    {
        var m = skall.Motor;
        var kal = m.Lager.Kalender(h.KalenderNokkel);
        bool tpo = JobbNotat.HarForslag(h.Notat) && JobbNotat.ErJobb(kal?.Navn);
        var g = new Grid { ColumnSpacing = 10, Padding = new(6, 6, 6, 7), Background = Ui.P(m.Navigasjon.Valgt == h.Id ? Ui.Gjennom(Ui.Blaa, 0.2) : Ui.Klar), CornerRadius = new(5) };
        g.ColumnDefinitions.Add(new() { Width = new(medDato ? 150 : 88) }); g.ColumnDefinitions.Add(new() { Width = GridLength.Auto }); g.ColumnDefinitions.Add(new() { Width = new(1, GridUnitType.Star) });
        var tid = medDato ? Ui.Stabel(0, Ui.T(Norsk.StorForst(Norsk.Dato(h.Start, Tid.Lokal(h.Start).Year == Tid.Lokal(m.Naa()).Year ? "EEE d. MMM" : "EEE d. MMM yyyy")), 13), Ui.T(Listelogikk.Tidstekst(h, h.Start), 12, Ui.Dempet)) : (UIElement)Ui.T(h.ErForslag && h.HeleDagen ? "forslag" : Listelogikk.Tidstekst(h, dag), 13, Ui.Dempet);
        g.Children.Add(tid);
        var strek = new Border { Width = 4, CornerRadius = new(2), Background = Ui.P(h.ErForslag ? Ui.Oransje : Ui.Hex(kal?.Farge ?? "#4285F4")) };
        Grid.SetColumn(strek, 1); g.Children.Add(strek);
        bool andres = m.Lager.ErAndresJobbkalender(h.KalenderNokkel);
        var navn = Ui.Stabel(1, Ui.T(JobbNotat.KortTittel(h.Tittel, kal?.Navn), 14, tpo || h.ErForslag ? Ui.Oransje : null, fet: true),
            tpo ? Ui.T("Endret i TPO", 12, Ui.Oransje) : null, h.ErForslag ? Ui.T("Forslag fra Gjøreliste", 12, Ui.Oransje) : null,
            h.Sted is { Length: > 0 } s ? Ui.T(s, 12, Ui.Dempet) : null, andres || medDato ? Ui.T(kal?.Navn ?? "", 12, Ui.Dempet) : null);
        Grid.SetColumn(navn, 2); g.Children.Add(navn);
        return new Trykkflate(g, h.Tittel + ", " + Naartekst.Lang(h, m.Naa()), trykk ?? (() => skall.VisHendelse(h, medDato ? null : dag))) { ContextFlyout = trykk == null ? skall.Meny(h) : null };
    }
}
