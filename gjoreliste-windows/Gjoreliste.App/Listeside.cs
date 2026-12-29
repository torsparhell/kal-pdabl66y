namespace Gjoremal;

/// <summary>Toppen og lista under. Alle listene vises her; hver husker hvor den var rullet.</summary>
internal sealed class Listeside : UserControl
{
    /// <summary>Listene på Ctrl+1 til Ctrl+7.</summary>
    public static readonly string[] Lister = { "idag", "husarbeid", "senere", "lagtbort", "venter", "gjort", "handle" };

    private readonly Skall _s;
    private readonly HovedTopp _topp;
    private readonly StackPanel _flate = new();
    private readonly ScrollViewer _rull;
    private readonly Dictionary<string, (string Sig, UIElement E)> _kjent = new();
    private readonly Dictionary<string, double> _plass = new();
    private readonly Dictionary<string, SiFelt> _si = new();
    private readonly Handlevisning _handle;
    private string _sok = "", _vist = "";
    private int _ekstra, _maks = 60, _gjortDager = Motor.Gjortsteg;
    private string? _valgt;
    private readonly HashSet<string> _apneVenter = new();

    public Listeside(Skall s)
    {
        _s = s;
        Liste = s.Motor.Valg.Liste is { Length: > 0 } l ? l : "idag";
        _topp = new HovedTopp(s, this);
        _handle = new Handlevisning(s);
        _rull = new ScrollViewer { Content = _flate, HorizontalScrollMode = ScrollMode.Disabled, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        _flate.Padding = new Thickness(0, 0, 0, 70);
        _rull.ViewChanged += (_, _) =>
        {
            _plass[Liste] = _rull.VerticalOffset;
            if (_harFlere && _rull.VerticalOffset > _rull.ScrollableHeight - 500) { _harFlere = false; _maks += 60; s.Bestill(); }
        };
        var g = new Grid { Background = Ui.Flate };
        g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        Grid.SetRow(_rull, 1);
        Content = Ui.Fyll(g, _topp, _rull);
    }

    private bool _harFlere;
    private Motor M => _s.Motor;
    public string Liste { get; private set; }
    public HovedTopp Topp => _topp;
    public ScrollViewer Rulleflate => _rull;
    /// <summary>Falsk = innloggingen fyller vinduet.</summary>
    public bool HarInnhold => M.Innlogget || M.Oppgaver.Count > 0;
    /// <summary>Den valgte raden, bare så lenge den tegnes i lista: tale og taster skal aldri treffe noe Tor ikke ser.</summary>
    public string? Valgt => _valgt != null && M.Finn(_valgt) != null && Rader.Any(r => r.Id == _valgt) ? _valgt : null;

    public string Navn => Liste switch
    {
        "idag" => "I dag", "gjoremal" => "Gjøremål", "husarbeid" => "Husarbeid", "senere" => "Senere i dag", "lagtbort" => "Lagt bort", "venter" => "Venter", "gjort" => "Gjort", "handle" => "Handleliste",
        _ => Liste.StartsWith("p:", StringComparison.Ordinal) ? M.Prosjekter.GetValueOrDefault(Liste[2..], Liste[2..]) : "I dag",
    };

    // ---- Menyen ----

    public void Sidemeny(IList<MenuFlyoutItemBase> m)
    {
        Sidetall t = M.Sidetall();
        void P(string liste, string navn, int? n, string ikon, string tast) => m.Punkt(navn + (n > 0 ? "   " + n : ""), () => Vis(liste), Liste == liste ? "hake" : ikon, tast);
        // Aldri hele bunken som tall
        P("idag", "I dag", null, "ferdig", "Ctrl+1");
        P("husarbeid", "Husarbeid", t.Husarbeid, "hus", "Ctrl+2");
        P("senere", "Senere i dag", t.Senere, "klokke", "Ctrl+3");
        P("lagtbort", "Lagt bort", t.LagtBort, "maane", "Ctrl+4");
        P("venter", "Venter", M.VenterTall().Alle, "venter", "Ctrl+5");
        P("gjort", "Gjort", t.Gjort, "hake", "Ctrl+6");
        P("handle", "Handleliste", M.Handle.Varer.Count, "kurv", "Ctrl+7");
        var (prosjekter, skjult) = M.SideProsjekter(Liste.StartsWith("p:", StringComparison.Ordinal) ? Liste[2..] : null);
        if (prosjekter.Count > 0) { m.Strek(); m.Tittel("Prosjekter"); }
        foreach (Sideprosjekt p in prosjekter) P("p:" + p.Nokkel, p.Navn, p.Antall, "mappe", "");
        if (skjult || M.Valg.VisAlleProsjekter) m.Punkt(M.Valg.VisAlleProsjekter ? "Vis færre prosjekter" : "Vis alle prosjekter", () => { M.Valg.VisAlleProsjekter = !M.Valg.VisAlleProsjekter; _s.Bestill(); });
        m.Strek();
        if (M.SorteringsListe().Count > 0) m.Punkt("Sorter nye", _s.AapneSortering, "sorter", "Ctrl+Shift+S");
        m.Punkt("Pausespill", () => _s.Aapne(new PausespillSide(_s)), "spill");
        if (M.PlakatTattNed is { } plakat) m.Punkt("Sett opp plakaten «" + plakat.Tittel + "»", () => { M.SettPlakat(false); Vis("idag"); }, "fly");
        m.Punkt("Innstillinger", _s.AapneInnstillinger, "innstillinger", "Ctrl+komma");
    }

    public void Vis(string liste)
    {
        if (_topp.Soketekst.Length > 0) _topp.Soketekst = "";
        if (liste == "handleliste") liste = "handle";
        if (Liste == liste) { _rull.ChangeView(null, 0, null); return; }
        _plass[Liste] = _rull.VerticalOffset;
        Liste = liste;
        M.Valg.Liste = liste;
        FjernValg();
        (_ekstra, _maks) = (0, 60);
        _s.Bestill();
    }

    public void Sok(string tekst) => _topp.Soketekst = tekst;
    public void FokusSok() => _topp.FokusSok();
    public void SokEndret(string tekst)
    {
        _sok = tekst.Trim();
        _maks = 60;
        _s.Bestill();
    }

    // ---- Valgt rad ----

    private IEnumerable<Oppgaverad> Rader => _flate.Children.OfType<Oppgaverad>();

    public void VelgId(string? id)
    {
        _valgt = id;
        foreach (Oppgaverad r in Rader) r.ErValgt = r.Id == id;
    }

    public void FjernValg()
    {
        if (_valgt == null && _sok.Length > 0) _topp.Soketekst = "";
        VelgId(null);
    }

    public bool Velg(int retning)
    {
        List<Oppgaverad> r = Rader.ToList();
        if (r.Count == 0) return false;
        int i = r.FindIndex(x => x.Id == _valgt);
        Oppgaverad ny = r[i < 0 ? (retning > 0 ? 0 : r.Count - 1) : Math.Clamp(i + retning, 0, r.Count - 1)];
        VelgId(ny.Id);
        ny.Focus(FocusState.Keyboard);
        ny.StartBringIntoView();
        return true;
    }

    /// <summary>Etter «Tilbake»: raden som ble åpnet, har fokus, og lista står der den sto.</summary>
    public void FokusTilbake()
    {
        double y = _plass.GetValueOrDefault(Liste);
        Bevegelse.Om(0.02, () =>
        {
            _rull.ChangeView(null, y, null, true);
            if (Rader.FirstOrDefault(r => r.Id == _valgt) is Oppgaverad r) r.Focus(FocusState.Programmatic);
        });
    }

    // ---- Tegning ----

    public void Oppdater()
    {
        _topp.Oppdater();
        _harFlere = false;
        var b = new List<Bit>();
        string vis = _sok.Length > 0 ? "sok" : Liste;
        if (!HarInnhold) b.Add(new("logginn", "", () => new Innloggingsskjema(_s, stor: true)));
        else if (_sok.Length > 0) Sokeliste(b);
        else if (Liste == "idag") { if (M.Plakat is { } p) Plakat(b, p); else IDag(b); }
        else if (Liste == "venter") Venter(b);
        else if (Liste == "gjort") Gjort(b);
        else if (Liste == "handle") { _handle.Oppdater(); b.Add(new("handle", "", () => _handle)); }
        else Vanlig(b);

        bool nyListe = _vist != vis;
        _vist = vis;
        if (nyListe) { _flate.Children.Clear(); _kjent.Clear(); }
        HashSet<string> foer = _kjent.Keys.ToHashSet();
        Ui.Bytt(_flate, _kjent, b);
        if (!nyListe && foer.Count > 0)
            foreach (var (nokkel, k) in _kjent.Where(k => !foer.Contains(k.Key) && k.Key.StartsWith("o:", StringComparison.Ordinal)).Take(8)) Bevegelse.Inn(k.E);
        if (_valgt != null && Rader.All(r => r.Id != _valgt)) _valgt = null;
        foreach (Oppgaverad r in Rader) r.ErValgt = r.Id == _valgt;
        if (nyListe)
        {
            double y = _sok.Length > 0 ? 0 : _plass.GetValueOrDefault(vis);
            Bevegelse.Om(0.02, () => _rull.ChangeView(null, y, null, true));
        }
        foreach (string id in _si.Keys.Where(id => !M.ErApnet(id)).ToList()) _si.Remove(id);
    }

    private void Rad(List<Bit> b, Oppgave t, bool kort = false, bool stor = false)
    {
        bool apen = M.ErApnet(t.Id);
        b.Add(new("o:" + t.Id, Oppgaverad.Sig(_s, t, kort, stor), () => new Oppgaverad(_s, t, kort, stor, apen && t.Apen && !Motor.ErHusarbeid(t) ? Si(t.Id) : null)));
    }

    private SiFelt Si(string id) => _si.TryGetValue(id, out SiFelt? f) ? f : _si[id] = new SiFelt(_s, id);

    private static void Overskrift(List<Bit> b, string tekst, string nokkel = "") =>
        b.Add(new("h:" + nokkel + tekst, "", () => Ui.Overskrift(tekst).Med(Ui.Marg, 15, Ui.Marg, 6)));

    private static void Lenke(List<Bit> b, string nokkel, string tekst, string ikon, Action trykk) => b.Add(new(nokkel, tekst, () =>
    {
        Button k = Ui.Knapp(tekst, trykk, ikon, Stil.Lenke, str: 14);
        k.HorizontalAlignment = HorizontalAlignment.Left;
        return k.Med(Ui.Marg - 8, 7, Ui.Marg, 7);
    }));

    private static void Tomt(List<Bit> b, string tekst, params (string, string, Action)[] knapper) => b.Add(new("tom", tekst, () =>
    {
        StackPanel p = Ui.Kolonne(12, Ui.Overskrift(tekst, 19));
        if (knapper.Length > 0) p.Children.Add(Ui.Flyt(knapper.Select(k => (UIElement)Ui.Knapp(k.Item1, k.Item3, k.Item2)).ToArray()));
        return p.Med(Ui.Marg, 26, Ui.Marg, 16);
    }));

    private void IDag(List<Bit> b)
    {
        bool samlet = M.Innstillinger.Samlet;
        Hjemmedel hjem = M.Hjemmedel();
        if (hjem.Rader.Count > 0 || hjem.Sammenlagt != null)
        {
            Overskrift(b, "Dagens hjemmeting");
            if (hjem.Sammenlagt is string borte) Lenke(b, "borte", borte, "ned", M.VisHjemmeLikevel);
            foreach (Oppgave t in hjem.Rader) Rad(b, t);
            if (hjem.Andre is string andre) Lenke(b, "andrehjem", andre, "oppdater", M.VisAndreHjemmeting);
        }

        Dagsliste d = M.DagensListe(_ekstra);
        Overskrift(b, samlet ? "Gjøremål og husarbeid" : "Gjøremål");
        if (M.Handle.Tittel is string handle)
            b.Add(new("handlerad", handle + M.Handle.Undertekst, () => Handlerad(handle, M.Handle.Undertekst)));
        foreach (Listerad r in d.Rader) Rad(b, r.Oppgave, r.ErKort, r.Stor);
        if (d.ErTom)
        {
            if (M.Laster && M.Oppgaver.Count == 0) b.Add(new("laster", "", () => Ui.Rad(10, Ui.Spinner(18), Ui.T("Henter oppgavene", 14, Ui.Graa)).Med(Ui.Marg, 20)));
            else Tomt(b, "Alt er gjort. Ta fri.", ("Pausespill", "spill", () => _s.Aapne(new PausespillSide(_s))), ("Ny oppgave", "pluss", _s.AapneNy));
        }
        if (d.Igjen > 0) Lenke(b, "flere", "Vis " + d.Igjen + " til", "ned", () => { _ekstra += 5; _s.Bestill(); });
        if (d.KanVisFaerre || (_ekstra > 0 && d.Igjen > 0)) Lenke(b, "faerre", "Vis færre", "opp", () => { _ekstra = 0; _s.Bestill(); });

        IReadOnlyList<Oppgave> sorter = M.SorteringsListe();
        if (sorter.Count > 0) Lenke(b, "sorter", "Sorter " + Tekst.Antall(Math.Min(sorter.Count, Motor.Rundestorrelse), "ny oppgave", "nye oppgaver"), "sorter", _s.AapneSortering);

        if (M.Innstillinger.Innbokser && M.Tellere.Count > 0)
        {
            Overskrift(b, "Innbokser");
            foreach (Teller t in M.Tellere) b.Add(new("t:" + t.Id, t.Tekst, () => Innboks(t)));
        }

        if (M.VenterTall().PurrIDag is > 0 and var purr) Lenke(b, "purr", "Purr på " + Tekst.Antall(purr, "som ikke har svart", "som ikke har svart"), "venter", () => Vis("venter"));

        IReadOnlyList<Oppgave> senere = M.SenereIDag();
        if (senere.Count > 0)
        {
            Overskrift(b, "Senere i dag");
            foreach (Oppgave t in senere) Rad(b, t);
        }
    }

    private UIElement Handlerad(string tittel, string under)
    {
        var tekst = new TextBlock { TextWrapping = TextWrapping.Wrap, FontSize = 14, Foreground = Ui.Tekst, VerticalAlignment = VerticalAlignment.Center };
        tekst.Inlines.Add(Ui.Bit(tittel + " "));
        tekst.Inlines.Add(Ui.Bit(under, Ui.Graa));
        return Bred(Ui.Kolonner("a*a", 11, Ui.Ikon("kurv", 16, Ui.Lys).Med(-1, 0, 2), tekst, Ui.Kapsel("+" + Handleliste.Poeng)), tittel + ": " + under, () => Vis("handle"));
    }

    /// <summary>En rad i full bredde som er én knapp.</summary>
    private static Button Bred(UIElement innhold, string navn, Action trykk)
    {
        var b = new Button
        {
            Content = innhold, HorizontalAlignment = HorizontalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Stretch, CornerRadius = new CornerRadius(0),
            Padding = new Thickness(Ui.Marg, 9, Ui.Marg, 9), MinHeight = 38,
        };
        Ui.Farg(b, Stil.Ren, egenOver: Ui.RadOver, egenRamme: Ui.Skille);
        b.BorderThickness = new Thickness(0, 0, 0, 1);
        b.Navn(navn);
        b.Click += (_, _) => trykk();
        return b;
    }

    private UIElement Innboks(Teller t)
    {
        var ring = new Ring(38, 5, t.Ferdig ? "" : t.Tall.ToString());
        if (t.Ferdig) ring.Children.Add(Ui.Ikon("hake", 14, Ui.Lys).Plass(HorizontalAlignment.Center));
        ring.Sett(t.Ferdig ? 1 : t.Maal > 0 ? Math.Min(1, t.Tatt / (double)t.Maal) : 0);
        Uri? u = Uri.TryCreate(t.Apne, UriKind.Absolute, out Uri? x) ? x : null;
        Button? apne = u != null || t.AppNavn == "Brev" ? Ui.Knapp("Åpne " + t.AppNavn, () => _s.AapneUt(u ?? new Uri("brev://")), "ut") : null;
        return Ui.Linje(Ui.Kolonner("a*aa", 11, ring, Ui.Kolonne(1, Ui.T(t.Navn), Ui.T(t.Linje + " · " + t.PoengTekst, 12, Ui.Graa)), t.PoengIDag > 0 ? Ui.Kapsel("+" + t.PoengIDag) : null, apne).Med(Ui.Marg, 0, Ui.Marg));
    }

    private void Vanlig(List<Bit> b)
    {
        (IReadOnlyList<Oppgave> liste, string tom) = Liste switch
        {
            "gjoremal" => (M.Gjoremal(), "Alt er gjort. Ta fri."),
            "husarbeid" => (M.Husarbeidsliste(), "Ikke noe husarbeid nå."),
            "senere" => (M.SenereIDag(), "Ingenting senere i dag."),
            "lagtbort" => (M.LagtBort(), "Ingenting er lagt bort."),
            _ => (M.Prosjektliste(Liste.StartsWith("p:", StringComparison.Ordinal) ? Liste[2..] : Liste), "Ingen åpne oppgaver i prosjektet."),
        };
        Mange(b, liste);
        if (liste.Count == 0) Tomt(b, tom, ("Pausespill", "spill", () => _s.Aapne(new PausespillSide(_s))), ("Til I dag", "ferdig", () => Vis("idag")));
    }

    private void Mange(List<Bit> b, IReadOnlyList<Oppgave> liste)
    {
        foreach (Oppgave t in liste.Take(_maks)) Rad(b, t);
        _harFlere = liste.Count > _maks;
    }

    private void Sokeliste(List<Bit> b)
    {
        IReadOnlyList<Oppgave> treff = M.Sok(_sok);
        if (treff.Count == 0) { Tomt(b, "Ingen oppgaver med «" + _sok + "».", ("Lag oppgaven «" + _sok + "»", "pluss", () => { string t = _sok; _topp.Soketekst = ""; M.NyOppgave(t); })); return; }
        Overskrift(b, Tekst.Antall(treff.Count, "treff", "treff"));
        Mange(b, treff);
    }

    // ---- Venter ----

    private void Venter(List<Bit> b)
    {
        IReadOnlyList<Venterrad> rader = M.VenterListe();
        if (rader.Count == 0) { Tomt(b, "Du venter ikke på noen."); return; }
        foreach (Venterrad r in rader)
        {
            bool apen = _apneVenter.Contains(r.Id);
            b.Add(new("v:" + r.Id, r + M.PurrTekst(r) + apen, () => Venterrad(r, apen)));
        }
        b.Add(new("venterfot", "", () => Ui.T("Dette er ikke dine oppgaver. Gi en oppgave til noen med «Gi til» i oppgaven.", 12, Ui.Graa).Med(Ui.Marg, 14, Ui.Marg)));
    }

    private UIElement Venterrad(Venterrad r, bool apen)
    {
        var (kort, punkter) = r.Deler;
        var linje = new TextBlock { TextWrapping = TextWrapping.Wrap, FontSize = 14, Foreground = Ui.Tekst };
        linje.Inlines.Add(Ui.Bit(r.Hvem, fet: true));
        linje.Inlines.Add(Ui.Bit(" · " + kort));
        bool naa = string.CompareOrdinal(r.PurrDag, M.IDag) <= 0;
        StackPanel p = Ui.Kolonne(5, linje, Ui.T(M.PurrTekst(r) + (r.Gitt ? " · Gitt av deg" : ""), 12, naa ? Ui.Lys : Ui.Graa));
        if (apen)
            foreach (string s in punkter)
            {
                var (dato, resten) = Tekst.DatoForst(s);
                p.Children.Add(Ui.Kolonner("a*", 9, Ui.T(dato.Length > 0 ? dato : "•", 13, Ui.Lys).Plass(HorizontalAlignment.Left, VerticalAlignment.Top), Ui.T(resten, 13)));
            }
        Flytpanel k = r.Gitt
            ? Ui.Flyt(Ui.Knapp("Ferdig", () => M.GittBortFerdig(r), "hake", Stil.Hoved), Ui.Knapp("Tilbake til meg", () => M.TilbakeTilMeg(r), "tilbake"), Ui.Knapp("Ikke purr", () => M.IkkePurr(r)))
            : Ui.Flyt(Ui.Knapp("Har svart", () => M.HarSvart(r), "hake", Stil.Hoved), Ui.Knapp("Purr senere", () => M.PurrSenere(r), "klokke"), Ui.Knapp("Ikke purr", () => M.IkkePurr(r)));
        if (punkter.Count > 0) k.Children.Add(Ui.Knapp(apen ? "Vis mindre" : "Vis mer", () => { if (!_apneVenter.Remove(r.Id)) _apneVenter.Add(r.Id); _s.Bestill(); }, apen ? "opp" : "ned", Stil.Ren));
        p.Children.Add(k.Med(0, 4));
        return Ui.Linje(p.Med(Ui.Marg, 2, Ui.Marg, 2));
    }

    // ---- Gjort ----

    private void Gjort(List<Bit> b)
    {
        Gjortside g = M.Gjort(_gjortDager);
        if (g.Dager.Count == 0 || g.Dager[0].Dag != M.IDag) b.Add(new("ingengjort", "", () => Ui.T("Ingenting gjort ennå i dag. Den første gir poeng.", 14, Ui.Topptekst).Med(Ui.Marg, 16, Ui.Marg)));
        int n = 0;
        foreach (Gjortdag d in g.Dager)
        {
            if (n >= _maks) { _harFlere = true; break; }
            b.Add(new("gd:" + d.Dag, d.Overskrift + d.Poeng, () => Ui.Overskrift(d.Overskrift).Med(Ui.Marg, 15, Ui.Marg, 6)));
            foreach (Gjortrad r in d.Rader) { n++; b.Add(new("g:" + d.Dag + r.Id, r.ToString(), () => Gjortrad(r))); }
        }
        if (!_harFlere)
        {
            if (g.Fotnote.Length > 0) b.Add(new("gfot", g.Fotnote, () => Ui.T(g.Fotnote, 12, Ui.Graa).Med(Ui.Marg, 12, Ui.Marg)));
            if (g.NesteVist is int neste) Lenke(b, "eldre", "Vis eldre", "ned", () => { _gjortDager = neste; _s.Bestill(); });
        }
    }

    private UIElement Gjortrad(Gjortrad r)
    {
        TextBlock t = Ui.T(Tekst.UtenTody(r.Tekst).Tittel, 14, r.Stroket ? Ui.Graa : Ui.Tekst);
        string under = string.Join(" · ", new[] { M.Tid.Les(r.Tid) is DateTimeOffset naar ? "kl. " + M.Tid.Kl(naar) : null, r.Ekstra }.Where(x => !string.IsNullOrEmpty(x)));
        StackPanel tekst = Ui.Kolonne(1, t, under.Length > 0 ? Ui.T(under, 12, Ui.Graa) : null);
        Button? apne = r.OppgaveId != null && M.Finn(r.OppgaveId) != null ? Ui.Knapp("Åpne", () => _s.AapneOppgave(r.OppgaveId), null, Stil.Ren) : null;
        Button? angre = r.AngreId != null ? Ui.Knapp("Angre", () => M.AngreGjort(r)) : null;
        apne?.Navn("Åpne «" + r.Tekst + "»");
        angre?.Navn("Angre «" + r.Tekst + "»");
        return Ui.Linje(Ui.Kolonner("a*aaa", 11, Ui.Ikon(r.Stroket ? "lukk" : "hake", 12, r.Stroket ? Ui.Graa : Ui.Lys).Med(2, 0, 2), tekst, r.Poeng > 0 ? Ui.Kapsel("+" + r.Poeng) : null, apne, angre).Med(Ui.Marg, 0, Ui.Marg), luft: 6);
    }

    // ---- Plakaten ----

    private void Plakat(List<Bit> b, Plakat p)
    {
        IReadOnlyList<Oppgave> ring = M.PlakatOppgaver();
        b.Add(new("plakat", p + string.Join(",", ring.Select(t => t.Id + t.Tittel)), () =>
        {
            TextBlock stor = Ui.Overskrift(p.Tittel, 46);
            stor.TextAlignment = TextAlignment.Center;
            StackPanel k = Ui.Kolonne(18, Ui.Ikon("stjerne", 34, Ui.Lys), stor, Ui.T("Gjøremålene har fri", 17).Plass(HorizontalAlignment.Center));
            foreach (Oppgave t in ring) k.Children.Add(Ui.Knapp(t.Tittel, () => _s.Kryss(t.Id), "telefon", Stil.Topp, str: 15).Plass(HorizontalAlignment.Center));
            k.Children.Add(Ui.Knapp("Ta ned plakaten", () => M.SettPlakat(true), null, Stil.Ramme).Plass(HorizontalAlignment.Center).Med(0, 16));
            Bevegelse.Inn(k, 16);
            return k.Med(Ui.Marg, 90, Ui.Marg, 60);
        }));
    }
}

/// <summary>E-post og passord. Midt i vinduet ved første oppstart, og i Innstillinger senere.</summary>
internal sealed class Innloggingsskjema : UserControl
{
    public Innloggingsskjema(Skall s, bool stor)
    {
        TextBox epost = Ui.Skrivefelt("E-post", s.Motor.Konto ?? "");
        epost.IsSpellCheckEnabled = false;
        var passord = new PasswordBox { PlaceholderText = "Passord", CornerRadius = new CornerRadius(5), MinHeight = 32 }.Navn("Passord");
        Ui.Feltfarger(passord, Ui.P(0x242427), Ui.Graa, Ui.P(0x3A3A3D));
        TextBlock feil = Ui.T("", 13, Ui.Oransje);
        feil.Visibility = Visibility.Collapsed;
        AutomationProperties.SetLiveSetting(feil, Microsoft.UI.Xaml.Automation.Peers.AutomationLiveSetting.Assertive);
        Button inn = Ui.Knapp("Logg inn", null, null, Stil.Hoved, str: 14);
        inn.HorizontalAlignment = HorizontalAlignment.Stretch;
        async Task Logg_()
        {
            if (!inn.IsEnabled) return;
            inn.IsEnabled = false;
            Ui.Innhold(inn, "Logger inn");
            feil.Visibility = Visibility.Collapsed;
            string? svar = await s.Motor.LoggInnAsync(epost.Text.Trim(), passord.Password);
            passord.Password = "";
            Ui.Innhold(inn, "Logg inn");
            inn.IsEnabled = true;
            if (svar != null)
            {
                feil.Text = svar;
                feil.Visibility = Visibility.Visible;
                passord.Focus(FocusState.Programmatic);
            }
            else if (s.Motor.VenterPaaKode)
            {
                VisRiktig();
                kodefeil.Visibility = Visibility.Collapsed;
                kode.Focus(FocusState.Programmatic);
            }
            s.Bestill();
        }
        inn.Click += (_, _) => Skall.Kjor("Innlogging", Logg_);
        void Enter(object _, KeyRoutedEventArgs e) { if (e.Key == VirtualKey.Enter) { e.Handled = true; Skall.Kjor("Innlogging", Logg_); } }
        epost.KeyDown += Enter;
        passord.KeyDown += Enter;
        StackPanel p = Ui.Kolonne(11);

        // Koden fra kode-appen, etter riktig passord (tofaktor, Tor 29.12.2026)
        TextBox kode = Ui.Skrivefelt("");
        TextBlock kodefeil = Ui.T("", 13, Ui.Oransje);
        kodefeil.Visibility = Visibility.Collapsed;
        StackPanel k = Ui.Kolonne(11, Ui.Overskrift(Kodefelt.Tittel, stor ? 28 : 20), Ui.T(Kodefelt.Forklaring, 14, Ui.Graa), kode, kodefeil);
        Button tilbake = Ui.Knapp("Tilbake", () => { s.Motor.AvbrytKode(); VisRiktig(); passord.Focus(FocusState.Programmatic); });
        tilbake.HorizontalAlignment = HorizontalAlignment.Left;
        k.Children.Add(tilbake);
        void VisRiktig()
        {
            bool venter = s.Motor.VenterPaaKode;
            p.Visibility = venter ? Visibility.Collapsed : Visibility.Visible;
            k.Visibility = venter ? Visibility.Visible : Visibility.Collapsed;
        }
        Kodefelt.Koble(kode, kodefeil, tall => s.Motor.BekreftKodeAsync(tall), () =>
        {
            VisRiktig();
            if (!s.Motor.Innlogget && !s.Motor.VenterPaaKode)
            {
                feil.Text = kodefeil.Text;
                feil.Visibility = Visibility.Visible;
            }
            s.Bestill();
        });
        if (stor)
        {
            p.Children.Add(Ui.Overskrift("Logg inn", 28));
            p.Children.Add(Ui.T("Samme e-post og passord som i Gjøreliste på iPhone. Uten innlogging kan ikke appen hente eller lagre oppgavene.", 14, Ui.Graa).Med(0, 0, 0, 6));
        }
        Ui.Fyll(p, epost, passord, feil, inn);
        var begge = new Grid();
        foreach (StackPanel del in new[] { p, k })
        {
            del.MaxWidth = 380;
            del.HorizontalAlignment = stor ? HorizontalAlignment.Center : HorizontalAlignment.Left;
            if (stor) del.Med(Ui.Marg, 60, Ui.Marg);
            else del.Width = 380;
            begge.Children.Add(del);
        }
        k.Width = 380;
        Content = begge;
        VisRiktig();
        if (stor) Loaded += (_, _) => (s.Motor.VenterPaaKode ? kode : epost).Focus(FocusState.Programmatic);
    }
}
