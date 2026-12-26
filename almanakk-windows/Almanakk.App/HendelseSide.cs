namespace Almanakk.Skjerm;

/// <summary>Hendelsen fyller vinduet, i rekkefølgen fra skissen.</summary>
internal sealed class HendelseSide(Skall skall, Hendelse h) : Side(skall)
{
    private Hendelse _h = h;
    private StackPanel _innhold = null!;
    private Grid _topp = null!;
    private ScrollViewer _rull = null!;
    private Regel? _regel;
    private bool _alleDeltakere, _heleEposten;
    private Kalenderlager.TpoResultat? _tpoSvar;
    private string? _apen;

    public override string Navn => "Hendelsen";
    public override Hendelse? Valgt => _h;
    public bool Gjelder(Hendelse h) => h.Id == _h.Id;

    protected override FrameworkElement Bygg()
    {
        _innhold = new() { Spacing = 0 };
        _topp = new();
        _rull = Rull(_innhold, 1100);
        return Ramme(_topp, _rull);
    }

    public void Bytt(Hendelse h)
    {
        (_h, _regel, _alleDeltakere, _heleEposten, _tpoSvar) = (h, null, false, false, null);
        _rull?.ChangeView(null, 0, null, true);
        Oppdater();
    }

    public override void Oppdater()
    {
        _ = Flate;
        if (Skall.Finn(_h) is not { } h) { Skall.DispatcherQueue.TryEnqueue(() => Skall.Fjern(this)); return; }
        _h = h;
        if (_apen != h.Id)
        {
            _apen = h.Id;
            _ = Ui.Kjor("Hendelsen", () => M.AapneAsync(h));
            if (h.Gjentas) _ = Ui.Kjor("Gjentakelse", async () => { var r = await M.Lager.GjentakelseAsync(h); if (_h.Id == h.Id) { _regel = r; Oppdater(); } });
        }
        Tegn();
    }

    /// <param name="oppe">Ikonet står ved første linje når teksten er lang.</param>
    private static UIElement Rad(string glyf, string navn, UIElement tekst, UIElement? hoyre = null, bool oppe = false)
    {
        var i = Ui.Ikon(glyf, 15, Ui.Dempet).Navn(navn);
        if (oppe) { i.VerticalAlignment = VerticalAlignment.Top; i.Margin = new(0, 3, 0, 0); if (hoyre is FrameworkElement k) k.VerticalAlignment = VerticalAlignment.Top; }
        return Ui.Strekrad(Ui.Ikonrad(i, tekst, hoyre));
    }

    private void Tegn()
    {
        var l = M.Lager;
        var h = _h;
        var kal = l.Kalender(h.KalenderNokkel);
        bool andres = l.ErAndresJobbkalender(h.KalenderNokkel), kan = l.KanEndres(h);

        var knapper = new List<UIElement?>();
        if (!andres)
        {
            if (h.BliMed is { } lenke) knapper.Add(Ui.Knapp("\uE714", "Bli med", () => Ui.Aapne(lenke), Knappestil.Blaa, "Åpner møtet"));
            if (kan) knapper.Add(Ui.Knapp("\uE70F", "Rediger", () => Skall.Rediger(h), Knappestil.Topp, "Rediger (Ctrl+E)"));
            knapper.Add(Ui.Knapp(null, "Dupliser", () => Skall.Dupliser(h), Knappestil.Topp, "Dupliser til en eller flere dager (Ctrl+D)"));
            knapper.Add(Ui.Knapp(null, "Del", () => Skall.DelAsync(h), Knappestil.Topp, "Lagre som kalenderfil"));
            if (kan) knapper.Add(Ui.Knapp(null, "Slett", () => Skall.Slett(h), Knappestil.Topp, "Slett (Delete)"));
        }
        SettTopp(_topp, [.. knapper]);

        var c = _innhold.Children;
        c.Clear();
        c.Add(new TextBlock { Text = h.Tittel, FontFamily = Ui.Serif, FontSize = 27, TextWrapping = TextWrapping.Wrap, Foreground = Ui.P(Ui.Tekst), IsTextSelectionEnabled = true });
        var tid = Ui.T(Naartekst.Lang(h, M.Naa()), 14); tid.Margin = new(0, 8, 0, 0); c.Add(tid);
        if (h.OverMidnatt) c.Add(Ui.T("Over midnatt", 13, Ui.Dempet));
        if (h.Gjentas) c.Add(Ui.T(_regel?.Beskrivelse ?? "Gjentas", 13, Ui.Dempet));

        if (l.KanSvare(h))
        {
            var svar = h.MittSvar();
            var tekst = Ui.T(h.InvitertAv() ?? "Du er invitert", 13, Ui.Dempet);
            var rad = Ui.Flyt([tekst, .. MotesvarUtvidelser.Alle.Select(s => Ui.Valgknapp(null, s.Tittel(), svar == s, () => _ = Ui.Kjor("Svar", () => l.SvarAsync(h, s)), hjelp: "Arrangøren ser svaret. Ingen får e-post"))]);
            tekst.Height = 20; tekst.Margin = new(0, 7, 4, 0);
            rad.Margin = new(0, 12, 0, 0);
            c.Add(rad);
        }
        c.Add(new Border { Height = 14 });

        foreach (var f in M.Endringer.For(h)) c.Add(Endring(f));
        Tpo(c, h, kal);

        if (h.Sted is { Length: > 0 } sted)
            c.Add(Rad("\uE7B7", "Sted", Ui.Lenketekst(sted), Reisetid.Kartlenke(h) is { } kart ? Ui.Knapp(null, "Kart", () => Ui.Aapne(kart), hjelp: "Vis veien i nettleseren", navn: "Vis veien i kartet") : null));
        if (h.Deltakere.Count > 0) c.Add(Deltakere(h));
        if (!andres)
        {
            var vedlegg = h.Vedlegg ?? Liste<Vedlegg>.Tom;
            if (kan || vedlegg.Count > 0) c.Add(Rad("\uE723", "Vedlegg", Vedleggsdel.Lag(Skall, vedlegg, () => Utkast.Rediger(h), h.KontoId, kan ? f => l.EndreVedlegg(h, f) : null)));
        }
        c.Add(Rad("\uE787", "Kalender", Ui.Rad(8, Ui.Prikk(Ui.Hex(kal?.Farge ?? "#888888"), 10), Ui.T((kal?.Navn ?? "Ukjent kalender") + (kan ? "" : " (bare lesing)") + (l.Konto(h.KontoId) is { } konto && kal?.Navn != konto.Epost ? " · " + konto.Epost : "")))));
        if (h.Varsel is { } v1 && v1 >= 0) c.Add(Rad("\uEA8F", "Varsel", Ui.T(Hendelse.VarselTekst(v1))));

        Eposten(c, h);
        Notatet(c, h, kal);

        c.Add(Ui.Overskrift("Samme dag"));
        var andre = l.Hendelser(h.Start).Where(x => x.Id != h.Id).ToList();
        if (andre.Count == 0) c.Add(Ui.T("Ingen andre hendelser denne dagen.", 13, Ui.Dempet));
        foreach (var x in andre) c.Add(Hendelsesrad.Lag(Skall, x, h.Start));
        var ny = Ui.Knapp("\uE710", "Ny hendelse denne dagen", () => Skall.NyttSkjema(Utkast.Paa(h.Start)));
        ny.HorizontalAlignment = HorizontalAlignment.Left; ny.Margin = new(0, 10, 0, 0);
        c.Add(ny);
    }

    private UIElement Deltakere(Hendelse h)
    {
        static string Svar(Deltaker d) => d.Status switch { "accepted" => "ja", "tentative" => "kanskje", "declined" => "nei", _ => "ikke svart" };
        var andre = h.Deltakere.Where(d => !d.Meg).ToList();
        string Kort(Deltaker d) { string f = d.Visningsnavn.Split(' ', '@')[0]; return andre.Count(x => x.Visningsnavn.Split(' ', '@')[0] == f) > 1 ? d.Visningsnavn : f; }
        UIElement tekst = _alleDeltakere
            ? Ui.Stabel(5, h.Deltakere.Select(d => (UIElement?)Ui.T($"{d.Visningsnavn}{(d.Meg ? " (deg)" : "")}: {Svar(d)}{(d.Arrangor ? ", arrangør" : "")}{(string.IsNullOrEmpty(d.Navn) ? "" : " · " + d.Epost)}")).ToArray())
            : Ui.T(andre.Count > 8 ? $"{h.Deltakere.Count} deltakere · {h.Deltakere.Count(d => d.Status == "accepted")} ja" : string.Join(" · ", andre.Select(d => Kort(d) + ": " + Svar(d))));
        return Rad("\uE716", Norsk.Antall(h.Deltakere.Count, "deltaker", "deltakere"), tekst, Ui.Knapp(null, _alleDeltakere ? "Vis færre" : "Vis alle", () => { _alleDeltakere = !_alleDeltakere; Tegn(); }, hjelp: "Navn, adresse og svar"), oppe: _alleDeltakere);
    }

    private UIElement Endring(Endringsforslag f)
    {
        var s = Ui.Stabel(6, Ui.Rad(8, Ui.Ikon("\uE715", 14, Ui.Oransje), Ui.T(f.Overskrift, 14, Ui.Oransje, fet: true)), Ui.T(f.Undertekst, 12, Ui.Dempet));
        foreach (var e in f.Endringer)
        {
            var t = Ui.Stabel(1, Ui.T(e.Navn, 12, Ui.Dempet), e.Overstroket is { } g ? new TextBlock { Text = g, FontSize = 13, TextDecorations = Windows.UI.Text.TextDecorations.Strikethrough, Foreground = Ui.P(Ui.Dempet), TextWrapping = TextWrapping.Wrap } : null, Ui.T(e.Vist, 14));
            var hake = new CheckBox { IsChecked = e.Valgt, Content = t, MinWidth = 0 };
            hake.Click += (_, _) => { _valgte[f.Nokkel] = (_valgte.GetValueOrDefault(f.Nokkel) ?? f).Veksle(e.Felt); Tegn(); };
            hake.IsChecked = (_valgte.GetValueOrDefault(f.Nokkel) ?? f).Endringer.First(x => x.Felt == e.Felt).Valgt;
            s.Children.Add(hake.Navn($"{e.Navn}: {e.Vist}"));
        }
        var naa = _valgte.GetValueOrDefault(f.Nokkel) ?? f;
        var oppdater = Ui.Knapp(null, "Oppdater hendelsen", async () =>
        {
            var tekst = await M.Endringer.OppdaterAsync(_h, naa);
            if (tekst == null) return;
            M.Endringer.Fjern(f);
            Skall.Si(tekst);
        }, Knappestil.Blaa, "Deltakerne får ikke beskjed");
        oppdater.IsEnabled = Endringsliste.KanOppdatere(naa);
        s.Children.Add(Ui.Flyt(oppdater, f.Epostlenke is { } l ? Ui.Knapp(null, "Åpne e-posten", () => Ui.Aapne(l)) : null,
            Ui.Knapp(null, "Sett", async () =>
            {
                M.Endringer.Fjern(f);
                Skall.SiMedAngre("Merket som sett", () => _ = Ui.Kjor("Angre", async () => { await M.Endringer.AngreAsync(f); await M.Endringer.HentAsync(_h); }));
                await M.Endringer.AvvisAsync(f);
            }, hjelp: "Tar bort forslaget uten å endre hendelsen")));
        if (!oppdater.IsEnabled) s.Children.Add(Ui.T("Velg minst én linje for å oppdatere.", 12, Ui.Dempet));
        return Ui.Kort(s, Ui.Oransje);
    }
    private readonly Dictionary<string, Endringsforslag> _valgte = [];

    private void Tpo(UIElementCollection c, Hendelse h, Kalender? kal)
    {
        if (_tpoSvar is { } svar) c.Add(Ui.Kort(Ui.Delt(Ui.T(svar.Tekst), svar.KanAngres() ? Ui.Knapp("\uE7A7", "Angre", () => { _tpoSvar = null; svar.Angre(); }) : null)));
        if (!JobbNotat.ErJobb(kal?.Navn) || !M.Lager.KanEndres(h)) return;
        foreach (var f in JobbNotat.Forslag(h.Notat))
        {
            var g = new Grid { ColumnSpacing = 14, RowSpacing = 3 };
            g.ColumnDefinitions.Add(new() { Width = GridLength.Auto }); g.ColumnDefinitions.Add(new() { Width = new(1, GridUnitType.Star) });
            void Linje(int r, string navn, string tekst, bool fet = false) { g.RowDefinitions.Add(new() { Height = GridLength.Auto }); var a = Ui.T(navn, 13, Ui.Dempet); var b = Ui.T(tekst, 14, fet: fet); Grid.SetRow(a, r); Grid.SetRow(b, r); Grid.SetColumn(b, 1); g.Children.Add(a); g.Children.Add(b); }
            Linje(0, "Før", TpoForslag.Foer(h));
            Linje(1, "Nå", f.Naa, fet: true);
            var s = Ui.Stabel(8, Ui.Rad(8, Ui.Ikon("\uE7BA", 14, Ui.Oransje), Ui.T("Endret i TPO", 14, Ui.Oransje, fet: true)), g);
            foreach (string t in f.Innhold.Where(t => !f.Naa.Contains(t))) s.Children.Add(Ui.T(t, 13, Ui.Dempet));
            void Svar(Func<Hendelse, TpoForslag, Kalenderlager.TpoResultat?> gjor) { if (gjor(h, f) is { } r) { _tpoSvar = r; if (r.NyId != null && M.Lager.Hendelse(r.NyId) is { } n) _h = n; Oppdater(); } }
            s.Children.Add(Ui.Flyt(Ui.Knapp(null, f.Godtaknapp, () => Svar(M.Lager.GodtaTpo), Knappestil.Blaa, f.Slett ? "Vakta slettes fra kalenderen" : "Kalenderen får den nye vakta"),
                Ui.Knapp(null, "Avvis", () => Svar(M.Lager.AvvisTpo), hjelp: "Vakta står som før, og du får et gjøremål om å skrive til Tjenestekontoret")));
            c.Add(Ui.Kort(s, Ui.Oransje));
        }
    }

    private void Eposten(UIElementCollection c, Hendelse h)
    {
        switch (M.Epost.For(h))
        {
            case Eposttilstand.Henter: c.Add(Rad("\uE715", "E-post", Ui.T("Leter etter e-posten med invitasjonen", 13, Ui.Dempet))); break;
            case Eposttilstand.ManglerTilgang m: c.Add(Rad("\uE715", "E-post", Ui.T($"{m.Konto.Epost} har ikke gitt tilgang til e-post, så invitasjonen kan ikke vises her.", 13, Ui.Dempet))); break;
            case Eposttilstand.Funnet { Epost: var e }:
                string kort = e.ErLang && !_heleEposten ? string.Join("\n", e.Tekst.Split('\n').Take(6)) : e.Tekst;
                if (kort.Length > 400 && !_heleEposten) kort = kort[..(kort.LastIndexOf(' ', 400) is > 0 and var p ? p : 400)];
                c.Add(Rad("\uE715", "Opprinnelig e-post", Ui.Stabel(5, Ui.T(e.Emne, 14, fet: true), Ui.T($"{(e.FraNavn == "" ? e.FraAdresse : e.FraNavn)} · {Norsk.Dato(e.Dato, "d. MMMM 'kl.' HH:mm")}", 12, Ui.Dempet), Ui.Lenketekst(kort),
                    e.Vedlegg.Count == 0 ? null : Ui.T("Vedlegg i e-posten: " + string.Join(", ", e.Vedlegg), 12, Ui.Dempet)),
                    Hoyre(e.ErLang ? Ui.Knapp(null, _heleEposten ? "Vis mindre" : "Vis hele e-posten", () => { _heleEposten = !_heleEposten; Tegn(); }) : null,
                        Ui.Knapp(null, "Åpne i Brev", () => { if (e.Brevlenke is { } l) Ui.Aapne(l); else Skall.Si(Epost.UtenLenke); })), oppe: true));
                break;
        }
    }

    private static StackPanel Hoyre(params UIElement?[] knapper) { var s = Ui.Stabel(6, knapper); foreach (var k in s.Children.OfType<FrameworkElement>()) k.HorizontalAlignment = HorizontalAlignment.Right; return s; }

    private void Notatet(UIElementCollection c, Hendelse h, Kalender? kal)
    {
        if (string.IsNullOrWhiteSpace(h.Notat) || (M.Epost.For(h) is Eposttilstand.Funnet && Epostoppslag.NotatErEpost(h.Notat))) return;
        if (!JobbNotat.ErJobb(kal?.Navn)) { c.Add(Rad("\uE70B", "Notat", Ui.Lenketekst(Notattekst.Lesbar(h.Notat)), oppe: true)); return; }
        var rader = JobbNotat.Rader(h.Notat, h.Tittel);
        if (rader.Count == 0) return;
        c.Add(Rad("\uE7C0", "Vakta", Ui.Stabel(3, rader.Select(r => (UIElement?)(r.Type switch
        {
            Notatrad.Luft => new Border { Height = 6 }, Notatrad.Overskrift => Ui.T(r.Tekst, 15, fet: true), Notatrad.Viktig => Ui.T(r.Tekst, 14, fet: true),
            Notatrad.Varsel => Ui.T(r.Tekst, 14, Ui.Oransje, fet: true), Notatrad.Avvik => Ui.T(r.Tekst, 13, Ui.Oransje), _ => Ui.T(r.Tekst, 14),
        })).ToArray()), oppe: true));
    }
}
