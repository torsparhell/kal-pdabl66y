using Microsoft.UI.Xaml.Printing;
using Windows.Graphics.Printing;

namespace Almanakk.Skjerm;

/// <summary>Slik arket blir, og knappen som åpner utskriften i Windows. Der kan «Microsoft Print to PDF» velges.</summary>
internal sealed class UtskriftSide(Skall skall) : Side(skall)
{
    private Core.Utskrift _u = null!;
    private PrintManager? _styrer;
    private PrintDocument? _dokument;
    public override string Navn => "Skriv ut";

    protected override FrameworkElement Bygg()
    {
        _u = Core.Utskrift.Lag(M.Navigasjon, M.Lager);
        var topp = Topp(Ui.Knapp("\uE749", "Skriv ut eller lagre som PDF", SkrivUt, Knappestil.Blaa));
        var ark = new Border { Background = Ui.P(Ui.C(0xFFFFFF)), Padding = new(24), Child = Ark(), HorizontalAlignment = HorizontalAlignment.Left };
        var visning = new Viewbox { Child = ark, Stretch = Stretch.Uniform, StretchDirection = StretchDirection.DownOnly, HorizontalAlignment = HorizontalAlignment.Left };
        visning.Navn("Forhåndsvisning av arket");
        return Ramme(topp, Rull(Ui.Stabel(12, Ui.T($"Ett ark, {(_u.Liggende ? "liggende" : "stående")}. Velg «Microsoft Print to PDF» som skriver for å lagre som PDF.", 13, Ui.Dempet), visning), 1200));
    }

    public override void Lagre() => _ = Ui.Kjor("Skriv ut", SkrivUt);
    public override void Lukket() { if (_styrer != null) _styrer.PrintTaskRequested -= Bestilt; _styrer = null; }

    private async Task SkrivUt()
    {
        if (Program.Prove) { Skall.Si("Prøvemodus skriver ikke ut."); return; }
        if (!PrintManager.IsSupported()) { Skall.Si("Windows har ingen skriver å bruke."); return; }
        if (_styrer == null)
        {
            _dokument = new();
            Border? ferdig = null;
            _dokument.Paginate += (_, e) =>
            {
                var s = e.PrintTaskOptions.GetPageDescription(0);
                ferdig = Side(s);
                _dokument.SetPreviewPageCount(1, PreviewPageCountType.Final);
            };
            _dokument.GetPreviewPage += (_, _) => _dokument.SetPreviewPage(1, ferdig);
            _dokument.AddPages += (_, e) => { _dokument.AddPage(Side(e.PrintTaskOptions.GetPageDescription(0))); _dokument.AddPagesComplete(); };
            _styrer = PrintManagerInterop.GetForWindow(Appvert.Vindushandtak);
            _styrer.PrintTaskRequested += Bestilt;
        }
        await PrintManagerInterop.ShowPrintUIForWindowAsync(Appvert.Vindushandtak);
    }

    private Border Side(PrintPageDescription s) => new()
    {
        Width = s.PageSize.Width, Height = s.PageSize.Height, Background = Ui.P(Ui.C(0xFFFFFF)),
        Padding = new(Math.Max(28, s.ImageableRect.X), Math.Max(28, s.ImageableRect.Y), Math.Max(28, s.PageSize.Width - s.ImageableRect.Right), Math.Max(28, s.PageSize.Height - s.ImageableRect.Bottom)),
        Child = new Viewbox { Child = Ark(), Stretch = Stretch.Uniform, VerticalAlignment = VerticalAlignment.Top },
    };

    private void Bestilt(PrintManager m, PrintTaskRequestedEventArgs e)
    {
        var kilde = _dokument!.DocumentSource;
        PrintTask? jobb = null;
        jobb = e.Request.CreatePrintTask("Almanakk " + _u.Tittel, a =>
        {
            a.SetSource(kilde);
            jobb!.Options.Orientation = _u.Liggende ? PrintOrientation.Landscape : PrintOrientation.Portrait;
        });
        jobb.Completed += (_, a) => { if (a.Completion == PrintTaskCompletion.Failed) Appvert.PaaVinduet("Skriv ut", () => Feilbanner.Vis("Skriv ut", "", "Utskriften ble ikke ferdig.")); };
    }

    // ---- Arket ----

    private static readonly Color Svart = Ui.C(0x111111), Graa = Ui.C(0x666666), Strek = Ui.C(0xBBBBBB);

    private FrameworkElement Ark()
    {
        bool maaned = _u.Visning is Visning.Maaned or Visning.Liste, dag = _u.Visning == Visning.Dag;
        double skrift = dag ? 13 : maaned ? 9 : 10;
        var g = new Grid();
        if (!dag) g.ColumnDefinitions.Add(new() { Width = new(26) });
        int f = dag ? 0 : 1;
        for (int i = 0; i < _u.Uker[0].Count; i++) g.ColumnDefinitions.Add(new() { Width = new(1, GridUnitType.Star) });
        g.RowDefinitions.Add(new() { Height = GridLength.Auto });
        void Sett(FrameworkElement e, int r, int k) { Grid.SetRow(e, r); Grid.SetColumn(e, k); g.Children.Add(e); }
        if (!dag) for (int i = 0; i < 7; i++) { var t = Ui.T(Norsk.StorForst(Norsk.Ukedager[i]), 10, Graa); t.Margin = new(4, 0, 0, 4); Sett(t, 0, i + 1); }
        for (int r = 0; r < _u.Uker.Count; r++)
        {
            g.RowDefinitions.Add(new() { Height = GridLength.Auto, MinHeight = dag ? 640 : maaned ? 96 : 520 });
            if (!dag) { var nr = Ui.T(Tid.Ukenummer(_u.Uker[r][0].Dato).ToString(), 9, Graa); nr.VerticalAlignment = VerticalAlignment.Top; nr.Margin = new(0, 5, 0, 0); Sett(nr, r + 1, 0); }
            for (int i = 0; i < _u.Uker[r].Count; i++)
            {
                var d = _u.Uker[r][i];
                var s = Ui.Stabel(maaned ? 2 : 4, dag ? null : Ui.T(d.Tekst, maaned ? 11 : 13, d.IPerioden ? Svart : Graa, fet: true));
                foreach (var l in d.Linjer)
                {
                    var tekst = new TextBlock { FontSize = skrift, TextWrapping = TextWrapping.Wrap, Foreground = Ui.P(d.IPerioden ? Svart : Graa) };
                    if (l.Tid != null) tekst.Inlines.Add(new Microsoft.UI.Xaml.Documents.Run { Text = l.Tid + " ", Foreground = Ui.P(Graa) });
                    tekst.Inlines.Add(new Microsoft.UI.Xaml.Documents.Run { Text = l.Tittel + (maaned || l.Sted == null ? "" : ", " + l.Sted) });
                    var merke = new Border { Width = 6, Height = 6, CornerRadius = new(l.Heldags ? 1 : 3), Background = Ui.P(Ui.Hex(l.Farge)), VerticalAlignment = VerticalAlignment.Top, Margin = new(0, skrift / 2 - 0.5, 0, 0) };
                    var rad = Ui.Ikonrad(merke, tekst, null);
                    rad.ColumnSpacing = 4;
                    s.Children.Add(rad);
                }
                if (dag && d.Linjer.Count == 0) s.Children.Add(Ui.T("Ingen hendelser", 13, Graa));
                Sett(new Border { BorderBrush = Ui.P(Strek), BorderThickness = new(dag ? 0 : 0.5), Padding = new(dag ? 0 : 5, 4, 4, 5), Child = s }, r + 1, i + f);
            }
        }
        var ark = Ui.Stabel(10, Ui.Stabel(0, new TextBlock { Text = _u.Tittel, FontSize = 24, FontWeight = Microsoft.UI.Text.FontWeights.Bold, Foreground = Ui.P(Svart), TextWrapping = TextWrapping.Wrap }, Ui.T(_u.Settnavn, 11, Graa)), g);
        ark.Width = _u.Bredde;
        return ark;
    }
}
