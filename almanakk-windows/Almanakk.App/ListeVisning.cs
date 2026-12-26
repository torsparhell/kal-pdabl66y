namespace Almanakk.Skjerm;

/// <summary>Lista: ett år tilbake og to fram, bare dager med hendelser. Radene lages først når de rulles fram.</summary>
internal sealed partial class ListeVisning(Skall skall)
{
    private ScrollViewer _rull = null!;
    private ItemsRepeater _rader = null!;
    private FrameworkElement? _flate;
    private List<Listelogikk.Rad> _vist = [];
    private (int, DateTime, string) _stand;
    private int _hopp = -1;
    private Motor M => skall.Motor;

    public FrameworkElement Flate => _flate ??= Bygg();

    private FrameworkElement Bygg()
    {
        _rader = new() { ItemTemplate = new Fabrikk(this), Layout = new StackLayout(), HorizontalAlignment = HorizontalAlignment.Left, Margin = new(28, 4, 28, 60) };
        _rull = new() { Content = _rader, HorizontalScrollMode = ScrollMode.Disabled, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled };
        _rull.ViewChanged += (_, _) => { if (_forst && Oeverst() is { } d) { M.Navigasjon.SynligMaaned = Tid.MaanedStart(d); if (M.Lager.Forslag is { } f && Listelogikk.ForbiForslaget(f.Start, d)) M.Lager.GlemForslag(); } };
        _rull.SizeChanged += (_, e) => _rader.Width = Math.Max(200, Math.Min(1000, e.NewSize.Width - 56));
        _rull.Loaded += (_, _) => { if (_hopp < 0) Hopp(); };
        return _rull;
    }

    private bool _forst;
    private DateTimeOffset? Oeverst()
    {
        for (int i = 0; i < _vist.Count; i++)
            if (_rader.TryGetElement(i) is FrameworkElement e && e.TransformToVisual(_rull).TransformPoint(new(0, e.ActualHeight)).Y > 8) return _vist[i].Dag;
        return null;
    }

    public void Oppdater()
    {
        var nav = M.Navigasjon;
        var stand = (M.Lager.Versjon, Tid.Lokal(M.Naa()).Date, M.Innstillinger.Verdi.AktivtSett + "|" + M.Innstillinger.Verdi.SkjulBursdager + M.Innstillinger.Verdi.SkjulteHendelser.Count + (M.Vaer.Paa(M.Naa())?.Symbol) + M.Innstillinger.Verdi.Sett.Sum(s => s.Kalendere.Count));
        if (stand != _stand)
        {
            _stand = stand;
            var topp = _forst ? Oeverst() : null;
            var naa = M.Naa();
            var alltid = new HashSet<DateTimeOffset> { Tid.DagStart(naa), Tid.DagStart(nav.Dato) };
            _vist = Listelogikk.Rader(Listelogikk.Dager(naa, nav.Dato), alltid, d => M.Lager.VisteHendelser(d).Count > 0);
            _rader.ItemsSource = _vist;
            if (topp is { } t && _hopp == nav.Hopp) TilDag(t);
        }
        if (_hopp != nav.Hopp && _rull.IsLoaded) Hopp();
    }

    private void Hopp() { _hopp = M.Navigasjon.Hopp; TilDag(M.Navigasjon.Dato); }

    private void TilDag(DateTimeOffset dag)
    {
        int i = _vist.FindIndex(r => r.Dag >= Tid.DagStart(dag));
        if (i < 0) return;
        _forst = false;
        _rull.UpdateLayout();
        var e = _rader.GetOrCreateElement(i);
        e.UpdateLayout();
        e.StartBringIntoView(new() { AnimationDesired = false, VerticalAlignmentRatio = 0 });
        skall.DispatcherQueue.TryEnqueue(Microsoft.UI.Dispatching.DispatcherQueuePriority.Low, () => _forst = true);
    }

    private FrameworkElement Rad(Listelogikk.Rad r)
    {
        var dag = r.Dag;
        var g = new Grid { ColumnSpacing = 14, Padding = new(0, 10, 0, 10), BorderBrush = Ui.P(Ui.Linje), BorderThickness = new(0, 0, 0, 1) };
        g.ColumnDefinitions.Add(new() { Width = new(118) }); g.ColumnDefinitions.Add(new() { Width = new(1, GridUnitType.Star) });
        var hoyre = Ui.Stabel(0);
        var alle = r.TomMaaned ? [] : M.Lager.VisteHendelser(dag);
        if (r.TomMaaned)
            g.Children.Add(new TextBlock { Text = Norsk.StorForst(Norsk.Dato(dag, "MMMM")), FontFamily = Ui.Serif, FontSize = 18, Foreground = Ui.P(Ui.Dempet) });
        else
        {
            bool idag = Tid.SammeDag(dag, M.Naa());
            var v = M.Vaer.Paa(dag);
            var dato = Ui.Stabel(1, new TextBlock { Text = Norsk.Dato(dag, "d. MMM"), FontFamily = Ui.Serif, FontSize = 20, Foreground = Ui.P(idag ? Ui.Lenke : Ui.Tekst) },
                Ui.T(idag ? "i dag" : Norsk.Dato(dag, "EEEE"), 12, idag ? Ui.Lenke : Ui.Dempet), v == null ? null : Ui.Rad(4, Ui.Ikon(Vaerikon.Glyf(v.Symbol), 11, Ui.Dempet), Ui.T(v.Tekst, 11, Ui.Dempet)));
            var flate = new Trykkflate(new Border { Background = Ui.P(Ui.Klar), Child = dato }, Norsk.Dato(dag, "EEEE d. MMMM"), () => { M.Navigasjon.VelgDag(dag); M.Navigasjon.Visning = Visning.Dag; }) { VerticalAlignment = VerticalAlignment.Top };
            g.Children.Add(flate.Navn(Norsk.Dato(dag, "EEEE d. MMMM"), "Vis dagen"));
        }
        foreach (var h in alle) hoyre.Children.Add(Hendelsesrad.Lag(skall, h, dag));
        if (alle.Count == 0) { var t = Ui.T(r.TomTekst, 13, Ui.Dempet); t.Margin = new(6, 6, 0, 6); hoyre.Children.Add(t); }
        Grid.SetColumn(hoyre, 1);
        g.Children.Add(hoyre);
        return g;
    }

    private sealed partial class Fabrikk(ListeVisning l) : IElementFactory
    {
        public UIElement GetElement(ElementFactoryGetArgs a) => l.Rad((Listelogikk.Rad)a.Data);
        public void RecycleElement(ElementFactoryRecycleArgs a) { }
    }
}

/// <summary>Treffene i søket: det som kommer først, og «Tidligere» under.</summary>
internal sealed class SokVisning(Skall skall)
{
    private readonly StackPanel _innhold = new() { Spacing = 2, Margin = new(28, 8, 28, 60), HorizontalAlignment = HorizontalAlignment.Left };
    private FrameworkElement? _flate;
    public FrameworkElement Flate => _flate ??= Bygg();
    private ScrollViewer Bygg()
    {
        var s = new ScrollViewer { Content = _innhold, HorizontalScrollMode = ScrollMode.Disabled, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled };
        s.SizeChanged += (_, e) => _innhold.Width = Math.Max(200, Math.Min(1000, e.NewSize.Width - 56));
        return s;
    }
    private Motor M => skall.Motor;

    public void Sok(string tekst) => _ = Ui.Kjor("Søk", () => M.Sok.SettAsync(tekst));

    public void Oppdater()
    {
        var s = M.Sok;
        var c = _innhold.Children;
        c.Clear();
        var (kommer, foer) = (s.Kommende, s.Tidligere);
        void Del(string navn, IReadOnlyList<Hendelse> l)
        {
            if (l.Count == 0) return;
            c.Add(Ui.Overskrift(navn));
            foreach (var h in l) c.Add(Ui.Strekrad(Hendelsesrad.Lag(skall, h, h.Start, medDato: true)));
        }
        Del("Kommende", kommer);
        Del("Tidligere", foer);
        if (s.Feil is { } f) c.Add(Ui.Strekrad(Ui.Delt(Ui.T(f, 13, Ui.Oransje), Ui.Knapp(null, "Prøv igjen", () => Sok(s.Tekst)))));
        if (s.Mangler is { } m) c.Add(Ui.T(m, 13, Ui.Dempet));
        if (s.Soker) c.Add(Ui.Rad(10, new ProgressRing { Width = 18, Height = 18, MinWidth = 18, MinHeight = 18 }, Ui.T("Søker i hele kalenderen", 13, Ui.Dempet)));
        else if (kommer.Count + foer.Count == 0) c.Add(Ui.T(s.Tekst.Trim().Length < 2 ? "Skriv minst to tegn." : $"Ingen hendelser med «{s.Tekst.Trim()}».", 14, Ui.Dempet));
    }
}
