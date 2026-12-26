namespace Gjoremal;

/// <summary>Uka fra kalenderen rundt en avtale: sju kolonner, forslaget med grønn ramme, og «Godta» eller «Behold».</summary>
internal sealed class Ukevisning : UserControl
{
    private readonly Skall _s;
    private readonly string _id;
    private readonly StackPanel _flate = Ui.Kolonne(9);
    private string? _dag;
    private bool _smal;

    public static string Sig(Kalenderuke u) => u.Dag + u.Hentet + u.Forklaring + string.Join("|", u.Dager.Select(d => d.Dag + string.Join(",", d.Hendelser)));

    public Ukevisning(Skall s, string id)
    {
        (_s, _id) = (s, id);
        Content = _flate;
        SizeChanged += (_, e) => { bool smal = e.NewSize.Width < 520; if (smal != _smal) { _smal = smal; Tegn(); } };
        Tegn();
        if (s.Motor.Finn(id) is Oppgave t && s.Motor.Uke(t) is Kalenderuke u) Skall.Kjor("Kalenderen", async () =>
        {
            if (!await s.Motor.HentUkeAsync(u.Dag)) _hentefeil = true;
            Tegn();
        });
    }

    private bool _hentefeil;

    private void Tegn()
    {
        _flate.Children.Clear();
        Motor m = _s.Motor;
        if (m.Finn(_id) is not { Avtale: { } a } t || m.Uke(t) is not Kalenderuke u) return;
        _flate.Children.Add(Ui.Kolonne(1, Ui.T(u.Overskrift, 14, Ui.Tekst, fet: true), Ui.T(u.Forklaring, 13, Ui.Graa)));
        if (!u.Hentet) _flate.Children.Add(_hentefeil ? Ui.T("Fikk ikke hentet kalenderen.", 13, Ui.Oransje) : Ui.Rad(8, Ui.Spinner(), Ui.T("Henter uka", 13, Ui.Graa)));
        else
        {
            Grid uke = Ui.Kolonner("*******", 4, u.Dager.Select(d => (UIElement?)Dag(d)).ToArray());
            _flate.Children.Add(uke);
            string vis = _dag ?? u.Dag;
            if (u.Dager.FirstOrDefault(d => d.Dag == vis) is { } valgt)
            {
                StackPanel p = Ui.Kolonne(3, Ui.T(Tekst.StorForst(m.Tid.Lang(vis)), 13, Ui.Topptekst));
                foreach (Ukerad h in valgt.Hendelser) p.Children.Add(Ui.T((h.Klokke ?? "Hele dagen") + "  " + h.Tittel + (h.Kalender == null ? "" : " · " + h.Kalender), 13));
                if (valgt.Hendelser.Count == 0) p.Children.Add(Ui.T("Ingenting i kalenderen.", 13, Ui.Graa));
                _flate.Children.Add(p);
            }
        }
        if (!t.Apen) return;
        string dagen = _dag ?? u.Dag;
        Button? almanakk = Almanakk.Finnes ? Ui.Knapp("Åpne i Almanakk", () => _s.AapneUt(Almanakk.Lenke(dagen, t)), "kalender") : null;
        if (a.Valg.Count > 0)
        {
            StackPanel p = Ui.Kolonne(6);
            foreach (AvtaleValg v in a.Valg)
            {
                bool valgt = a.Valgt == v.Id;
                p.Children.Add(Ui.Kolonner("*a", 10, Ui.T(v.Tittel + (v.Tid == null ? "" : " · " + v.Tid), 14), Ui.Knapp(valgt ? "Angre" : "Behold", () => { m.VelgAvtale(_id, valgt ? null : v.Id); Tegn(); }, valgt ? "hake" : null, valgt ? Stil.Ramme : Stil.Hoved)));
            }
            if (a.Valgt != null) p.Children.Add(Ui.T("Claude lager utkast til å flytte den du ikke beholdt.", 12, Ui.Graa));
            _flate.Children.Add(p);
            if (almanakk != null) _flate.Children.Add(Ui.Flyt(almanakk));
        }
        else
        {
            bool ja = a.Godtatt != null;
            _flate.Children.Add(Ui.Flyt(ja ? Ui.Rad(6, Ui.Ikon("hake", 13, Ui.Lys), Ui.T("Godtatt. Claude lager e-postutkastet.", 13, Ui.Topptekst)) : null,
                Ui.Knapp(ja ? "Angre" : "Godta", () => { m.GodtaDato(_id, !ja); Tegn(); }, ja ? null : "hake", ja ? Stil.Ramme : Stil.Hoved), almanakk));
        }
    }

    private Button Dag(UkedagIKalender d)
    {
        bool valgt = d.Dag == _dag;
        StackPanel p = Ui.Kolonne(3, Ui.T(d.Ukedag + " " + d.Dato, 12, d.Foreslatt ? Ui.Lys : Ui.Graa, fet: d.Foreslatt));
        if (_smal)
        {
            if (d.Hendelser.Count > 0) p.Children.Add(Ui.T(new string('•', Math.Min(4, d.Hendelser.Count)), 14, Ui.Lys));
        }
        else
        {
            foreach (Ukerad h in d.Hendelser.Take(3)) p.Children.Add(Ui.T((h.Klokke == null ? "" : h.Klokke + " ") + h.Tittel, 11));
            if (d.Hendelser.Count > 3) p.Children.Add(Ui.T("+" + (d.Hendelser.Count - 3), 11, Ui.Graa));
        }
        var b = new Button
        {
            Content = p, HorizontalAlignment = HorizontalAlignment.Stretch, VerticalAlignment = VerticalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Left,
            VerticalContentAlignment = VerticalAlignment.Top, MinHeight = _smal ? 48 : 84, MinWidth = 0, Padding = new Thickness(6, 5, 4, 6), CornerRadius = new CornerRadius(6),
        };
        Ui.Farg(b, Stil.Ramme);
        if (d.Foreslatt) (b.BorderBrush, b.BorderThickness) = (Ui.Lys, new Thickness(2));
        if (valgt) b.Background = Ui.Over;
        b.Navn(_s.Motor.Tid.Lang(d.Dag) + ", " + Tekst.Antall(d.Hendelser.Count, "avtale", "avtaler") + (d.Foreslatt ? ", foreslått" : ""));
        b.Click += (_, _) => { _dag = d.Dag; Tegn(); };
        return b;
    }
}
