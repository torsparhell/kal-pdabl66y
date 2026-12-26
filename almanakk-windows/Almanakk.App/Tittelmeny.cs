using Microsoft.UI.Xaml.Controls.Primitives;

namespace Almanakk.Skjerm;

/// <summary>Menyen bak tittelen: det samme som sidemenyen på Mac. Liten kalender, sett, spørreundersøkelser og kalendere per konto.</summary>
internal sealed class Tittelmeny
{
    private readonly Skall _skall;
    private readonly StackPanel _innhold = new() { Spacing = 2, Width = 320 };
    private DateTimeOffset _maaned;
    private bool _aapen;
    public Flyout Flyt { get; }
    private Motor M => _skall.Motor;

    public Tittelmeny(Skall skall)
    {
        _skall = skall;
        var stil = new Style(typeof(FlyoutPresenter));
        stil.Setters.Add(new Setter(FrameworkElement.MaxHeightProperty, 700.0));
        stil.Setters.Add(new Setter(FrameworkElement.MaxWidthProperty, 400.0));
        stil.Setters.Add(new Setter(Control.PaddingProperty, new Thickness(16, 12, 20, 16)));
        Flyt = new() { Content = _innhold, Placement = FlyoutPlacementMode.BottomEdgeAlignedLeft, FlyoutPresenterStyle = stil };
        Flyt.Opening += (_, _) => { _aapen = true; _maaned = Tid.MaanedStart(M.Navigasjon.Dato); Tegn(); _ = Ui.Kjor("Spørreundersøkelser", M.Forslag.HentVedVisningAsync); };
        Flyt.Closed += (_, _) => _aapen = false;
    }

    /// <summary>Den samme menyen som et bilde i prøvemodus: en flyt er et eget vindu og blir ikke med på bildet.</summary>
    internal FrameworkElement TilBilde() { _maaned = Tid.MaanedStart(M.Navigasjon.Dato); Flyt.Content = null; Tegn(); return new Border { Child = _innhold, Background = Ui.P(Ui.C(0x2B2B2B)), Padding = new(16, 12, 20, 16), CornerRadius = new(8), BorderBrush = Ui.P(Ui.Kant), BorderThickness = new(1), HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top }; }

    public void Oppdater() { if (_aapen) Tegn(); }

    private static TextBlock Del(string t) => new() { Text = t, FontFamily = Ui.Serif, FontSize = 15, Foreground = Ui.P(Ui.Topptekst), Margin = new(0, 14, 0, 4) };

    private Button Rad(string? glyf, UIElement tekst, bool valgt, string navn, Action gjor)
    {
        var b = new Button { Content = Ui.Ikonrad(Ui.Ikon(valgt ? "\uE73E" : glyf ?? "\uE787", 13, valgt ? Ui.Lenke : Ui.Dempet), tekst, null), HorizontalAlignment = HorizontalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Stretch, Padding = new(6, 5, 6, 6) };
        Ui.Stil(b, Ui.Klar, Ui.Tekst, Ui.Klar);
        b.Click += (_, _) => Appvert.Vern(navn, gjor);
        return b.Navn(navn + (valgt ? ", valgt" : ""));
    }

    private void Tegn()
    {
        var c = _innhold.Children;
        c.Clear();
        c.Add(Kalender());

        c.Add(Del("Kalendersett"));
        var inn = M.Innstillinger.Verdi;
        c.Add(Rad(null, Ui.T("Alle kalendere"), inn.AktivtSett == null, "Alle kalendere", () => M.Innstillinger.VelgSett(null)));
        foreach (var s in inn.Sett) c.Add(Rad(Settikon.Glyf(s.Ikon), Ui.T(s.Navn), inn.AktivtSett == s.Id, s.Navn, () => M.Innstillinger.VelgSett(s.Id)));

        c.Add(Del("Spørreundersøkelser"));
        if (!M.ErInnlogget) c.Add(Ui.T("Logg inn for å se dem.", 13, Ui.Dempet));
        foreach (var f in M.Forslag.IMenyen)
            c.Add(Rad("\uE9D5", Ui.Stabel(0, Ui.T(f.Tittel), Ui.T(f.StatusTekst, 12, f.NyePaaLenken.Count > 0 ? Ui.Oransje : Ui.Dempet)), false, f.Tittel + ", " + f.StatusTekst, () => { Flyt.Hide(); _skall.AapneUndersokelse(f); }));
        if (M.ErInnlogget && M.Forslag.IMenyen.Count == 0) c.Add(Ui.T(M.Forslag.Laster ? "Henter undersøkelsene" : "Ingen åpne undersøkelser.", 13, Ui.Dempet));
        c.Add(Ui.Knapp("\uE710", "Ny spørreundersøkelse", () => { Flyt.Hide(); _skall.NyUndersokelse(); }, Knappestil.Lenke));

        var alle = M.Lager.SynligeKalendere.Select(k => k.Id).ToList();
        var aktivt = inn.Sett.FirstOrDefault(s => s.Id == inn.AktivtSett);
        foreach (var konto in M.Lager.Kontoer)
        {
            var kal = M.Lager.SynligeKalendere.Where(k => k.KontoId == konto.Id).ToList();
            c.Add(Del(konto.Epost));
            if (M.Lager.TrengerInnlogging.Contains(konto.Id)) c.Add(Ui.T("Må logges inn på nytt i Brev på iPhone.", 12, Ui.Oransje));
            else if (kal.Count == 0) c.Add(Ui.T("Ingen kalendere er hentet ennå.", 12, Ui.Dempet));
            foreach (var k in kal)
            {
                var h = new CheckBox { IsChecked = aktivt?.Kalendere.Contains(k.Id) ?? true, MinWidth = 0, Content = Ui.Rad(8, Ui.Prikk(Ui.Hex(k.Farge), 10), new TextBlock { Text = k.Navn, TextWrapping = TextWrapping.Wrap, MaxWidth = 240, FontSize = 13 }) };
                h.Click += (_, _) => Appvert.Vern(k.Navn, () => M.Innstillinger.Veksle(k.Id, alle));
                c.Add(h.Navn(k.Navn));
            }
        }
        if (M.Lager.Kontoer.Count == 0) { c.Add(Del("Kalendere")); c.Add(Ui.T("Logg inn for å se kalenderne.", 13, Ui.Dempet)); }
    }

    private FrameworkElement Kalender()
    {
        var nav = M.Navigasjon;
        var navn = Ui.T(Norsk.StorForst(Norsk.Dato(_maaned, "MMMM yyyy")), 14, fet: true);
        var knapper = Ui.Rad(2, Ui.Rund("\uE76B", "Forrige måned", () => { _maaned = Tid.LeggTilMaaneder(_maaned, -1); Tegn(); }, farge: Ui.Tekst), Ui.Rund("\uE76C", "Neste måned", () => { _maaned = Tid.LeggTilMaaneder(_maaned, 1); Tegn(); }, farge: Ui.Tekst));
        return Ui.Stabel(4, Ui.Delt(navn, knapper), Minikalender(_maaned, d => Tid.SammeDag(d, nav.Dato), M.Naa(), d => { nav.GaaTil(d); Flyt.Hide(); }));
    }

    /// <summary>En liten måned. Brukes også når en hendelse dupliseres til flere dager.</summary>
    public static Grid Minikalender(DateTimeOffset maaned, Func<DateTimeOffset, bool> valgt, DateTimeOffset naa, Action<DateTimeOffset> trykk, double hoyde = 32, Func<DateTimeOffset, UIElement?>? under = null)
    {
        var g = new Grid();
        g.ColumnDefinitions.Add(new() { Width = new(26) });
        for (int i = 0; i < 7; i++) g.ColumnDefinitions.Add(new() { Width = new(1, GridUnitType.Star) });
        g.RowDefinitions.Add(new() { Height = new(24) });
        for (int i = 0; i < 7; i++) { var t = Ui.T(Norsk.Ukedagsbokstaver[i], 11, Ui.Dempet); t.HorizontalAlignment = HorizontalAlignment.Center; Grid.SetColumn(t, i + 1); g.Children.Add(t); }
        var dag = Tid.Mandag(maaned);
        for (int u = 1; dag < Tid.LeggTilMaaneder(maaned, 1); u++)
        {
            g.RowDefinitions.Add(new() { Height = new(hoyde) });
            var nr = Ui.T(Tid.Ukenummer(dag).ToString(), 10, Ui.Dempet); Grid.SetRow(nr, u); g.Children.Add(nr);
            for (int i = 0; i < 7; i++, dag = Tid.LeggTilDager(dag, 1))
            {
                var d = dag;
                bool her = Tid.SammeMaaned(d, maaned), idag = Tid.SammeDag(d, naa), v = valgt(d);
                var t = Ui.T(Tid.Dagtall(d).ToString(), hoyde > 40 ? 14 : 12, bryt: false);
                t.HorizontalAlignment = HorizontalAlignment.Center;
                var b = new Button { Content = under?.Invoke(d) is { } un ? Ui.Stabel(0, t, un) : t, HorizontalAlignment = HorizontalAlignment.Stretch, VerticalAlignment = VerticalAlignment.Stretch, Padding = new(0), Margin = new(1), CornerRadius = new(hoyde > 40 ? 6 : 14), Opacity = her ? 1 : 0.45 };
                Ui.Stil(b, v ? Ui.Blaa : Ui.Klar, idag && !v ? Ui.Lenke : Ui.Tekst, idag ? Ui.Blaa : Ui.Klar);
                b.Click += (_, _) => Appvert.Vern("Dag", () => trykk(d));
                b.Navn(Norsk.Dato(d, "EEEE d. MMMM") + (v ? ", valgt" : ""));
                Grid.SetRow(b, u); Grid.SetColumn(b, i + 1);
                g.Children.Add(b);
            }
        }
        return g;
    }
}
