namespace Almanakk.Skjerm;

/// <summary>Skjemaet for ny hendelse og redigering. Det som skrives, tas vare på til det er lagret eller avbrutt.</summary>
internal sealed class SkjemaSide : Side
{
    private readonly Skjema _s;
    private readonly Utkast _aapnet;
    private readonly List<Action> _tegn = [];
    private readonly List<(NumberBox Felt, string Navn)> _tall = [];
    private Datofelt? _start, _slutt;
    private bool _ferdig;
    private int _laster;

    public SkjemaSide(Skall skall, Utkast u, string? kalender) : base(skall)
    {
        _aapnet = u with { };
        _s = M.NyttSkjema(u, kalender);
    }

    public override string Navn => "Skjemaet";
    public override bool ErSkjema => true;

    protected override FrameworkElement Bygg()
    {
        var lagre = Ui.Knapp("\uE73E", _s.Lagreknapp, Lagre, Knappestil.Blaa, "Lagre (Ctrl+S)");
        _tegn.Add(() => lagre.IsEnabled = _s.KanLagre);
        var topp = Topp(lagre, Ui.Knapp(null, "Avbryt", Avbryt, Knappestil.Topp, "Lukker uten å ta vare på det du har skrevet"));
        var c = Ui.Stabel(16);
        c.Children.Add(new TextBlock { Text = _s.ErNy ? "Ny hendelse" : "Rediger hendelsen", FontFamily = Ui.Serif, FontSize = 27, Foreground = Ui.P(Ui.Tekst) });
        if (_s.FraKladd)
            c.Children.Add(Ui.Kort(Ui.Delt(Ui.T("Du fortsetter der du slapp."), Ui.Knapp(null, "Begynn på nytt", () => { Avbryt(); Skall.NyttSkjema(_aapnet, _s.KalenderNokkel); }))));

        var tittel = Ui.Tekstfelt(_s.U.Tittel, "Tittel. «Tannlege fredag kl 9» fyller ut tiden også", _s.SettTittel);
        tittel.FontSize = 18;
        tittel.Loaded += (_, _) => { if (_s.ErNy) tittel.Focus(FocusState.Programmatic); };
        var tolket = Ui.T("", 13, Ui.Lenke);
        _tegn.Add(() => { tolket.Text = _s.Tolket ?? ""; tolket.Visibility = _s.Tolket == null ? Visibility.Collapsed : Visibility.Visible; });
        c.Children.Add(Ui.Stabel(5, Ui.Felt("Tittel", tittel), tolket));
        var sted = Ui.Tekstfelt(_s.U.Sted, "Sted eller møtelenke", _s.SettSted);
        _tegn.Add(() => { if (sted.FocusState == FocusState.Unfocused && sted.Text != _s.U.Sted) sted.Text = _s.U.Sted; });
        c.Children.Add(Ui.Felt("Sted", sted));

        // Tid
        var hele = Ui.Bryter("Hele dagen", _s.U.HeleDagen, _s.SettHeleDagen);
        var start = new Datofelt("Starter"); var slutt = new Datofelt("Slutter");
        (_start, _slutt) = (start, slutt);
        start.Endret += d => _s.SettStart(d); slutt.Endret += d => _s.SettSlutt(d);
        var varighet = Ui.T("", 13, Ui.Dempet);
        _tegn.Add(() => { if (hele.IsOn != _s.U.HeleDagen) hele.IsOn = _s.U.HeleDagen; start.Vis(_s.U.Start, !_s.U.HeleDagen); slutt.Vis(_s.U.Slutt, !_s.U.HeleDagen); varighet.Text = _s.Varighet is { } v ? "Varighet " + v : ""; });
        var tider = Ui.Flyt(Ui.Felt("Starter", start), Ui.Felt("Slutter", slutt));
        tider.Mellomrom = 20;
        c.Children.Add(Ui.Stabel(8, hele, tider, varighet));

        c.Children.Add(Kalender());
        c.Children.Add(Rom());
        c.Children.Add(Gjentakelse());
        c.Children.Add(Ui.Felt("Varsel", Ui.Nedtrekk(Hendelse.Varselvalg.Concat([_s.U.Varsel]).Distinct().Select(v => (Hendelse.VarselTekst(v), v)).ToList(), _s.U.Varsel, _s.SettVarsel)));
        c.Children.Add(Deltakere());
        var vedlegg = new Border();
        _tegn.Add(() => vedlegg.Child = Vedleggsdel.Lag(Skall, _s.U.Vedlegg ?? _s.U.Eksisterende?.Vedlegg ?? Liste<Vedlegg>.Tom, () => _s.U, _s.Konto ?? Guid.Empty, EndreVedlegg, paa => _laster += paa ? 1 : -1));
        c.Children.Add(Ui.Stabel(4, Ui.T("Vedlegg", 12, Ui.Dempet), vedlegg));
        c.Children.Add(Ui.Felt("Notater", Ui.Tekstfelt(Notattekst.Redigerbar(_s.U.Notat), "Notater", _s.SettNotat, flere: true)));

        _s.Endret += Skall.Tegn;
        _ = Ui.Kjor("Skjemaet", _s.StartAsync);
        return Ramme(topp, Rull(c, 700));
    }

    public override void Oppdater() { _ = Flate; if (!_ferdig) foreach (var t in _tegn) t(); }

    private UIElement Kalender()
    {
        var f = Ui.Flyt();
        _tegn.Add(() =>
        {
            f.Children.Clear();
            var l = M.Lager;
            foreach (var k in l.Hurtigkalendere) f.Children.Add(Ui.Valgknapp(null, l.Hurtignavn(k), _s.KalenderNokkel == k.Id, () => _s.VelgKalender(k.Id), hjelp: k.Navn));
            var andre = l.AndreKalendere;
            var valgt = andre.FirstOrDefault(k => k.Id == _s.KalenderNokkel);
            if (andre.Count > 0)
            {
                var b = Ui.Knapp(null, valgt?.Navn ?? "Andre", () => { }, valgt != null ? Knappestil.Blaa : Knappestil.Vanlig, "Velg en annen kalender");
                var m = new MenuFlyout();
                foreach (var k in andre)
                {
                    var p = new ToggleMenuFlyoutItem { Text = k.Navn + " · " + l.Epost(k), IsChecked = k.Id == _s.KalenderNokkel };
                    p.Click += (_, _) => Appvert.Vern("Kalender", () => _s.VelgKalender(k.Id));
                    m.Items.Add(p);
                }
                b.Flyout = m;
                f.Children.Add(b);
            }
            if (l.Kalendere.Count == 0) f.Children.Add(Ui.T("Ingen kalendere er hentet. Logg inn i Innstillinger.", 13, Ui.Oransje));
        });
        return Ui.Stabel(4, Ui.T("Kalender", 12, Ui.Dempet), f);
    }

    private UIElement Rom()
    {
        var s = Ui.Stabel(4);
        _tegn.Add(() =>
        {
            s.Children.Clear();
            s.Visibility = _s.VisRom ? Visibility.Visible : Visibility.Collapsed;
            if (!_s.VisRom) return;
            s.Children.Add(Ui.T("Book møterom", 12, Ui.Dempet));
            foreach (var r in _s.Rom)
            {
                bool booket = r.ErBooket(_s.U);
                s.Children.Add(Ui.Strekrad(Ui.Delt(Ui.Stabel(1, Ui.T(r.Rom.Navn, 14), r.Tekst(_s.U) is { } t ? Ui.T(t, 12, t.StartsWith("Opptatt") ? Ui.Oransje : Ui.Dempet) : null), Ui.Knapp(null, booket ? "Fjern" : "Book", () => _s.VeksleRom(r), booket ? Knappestil.Vanlig : Knappestil.Blaa))));
            }
            var bo = Ui.Knapp(null, "Åpne Loopbooking", () => Ui.Aapne(Romstatus.Loopbooking), Knappestil.Lenke);
            bo.HorizontalAlignment = HorizontalAlignment.Left;
            s.Children.Add(bo);
        });
        return s;
    }

    private UIElement Gjentakelse()
    {
        var valg = Ui.Nedtrekk(GjentakelseValg.Alle.Select(v => (v.Tittel, v.Valg)).ToList(), _s.Gjentas, _s.SettGjentas);
        var henter = Ui.T("Henter gjentakelsen", 13, Ui.Dempet);
        var mer = Ui.Stabel(10);
        string sist = "";
        _tegn.Add(() =>
        {
            valg.IsEnabled = _s.RegelHentet;
            henter.Visibility = _s.RegelHentet ? Visibility.Collapsed : Visibility.Visible;
            int i = GjentakelseValg.Alle.ToList().FindIndex(v => v.Valg == _s.Gjentas);
            if (valg.SelectedIndex != i) valg.SelectedIndex = i;
            var r = _s.U.Gjentakelse;
            // Tegnes bare på nytt når formen endres, ellers mister feltene fokus mens Tor skriver
            string naa = r == null ? "" : $"{_s.Gjentas}{r.Hyppighet}{r.Sluttvalg}{string.Join(",", r.Dager)}";
            if (naa == sist) return;
            sist = naa;
            mer.Children.Clear();
            _tall.Clear();
            if (r == null) return;
            if (_s.Gjentas == Gjentas.Egendefinert)
            {
                var antall = new NumberBox { Value = r.Intervall, Minimum = 1, Maximum = 99, SpinButtonPlacementMode = NumberBoxSpinButtonPlacementMode.Compact, Width = 90 }.Navn("Hver, antall");
                _tall.Add((antall, "Antallet i gjentakelsen"));
                antall.ValueChanged += (_, e) => { if (!double.IsNaN(e.NewValue)) _s.EndreRegel(x => x with { Intervall = (int)e.NewValue }); };
                mer.Children.Add(Ui.Rad(8, Ui.T("Hver"), antall, Ui.Nedtrekk(Enum.GetValues<Hyppighet>().Select(h => (Regel.EnhetTittel(h), h)).ToList(), r.Hyppighet, h => _s.EndreRegel(x => x with { Hyppighet = h, Dager = Liste<string>.Tom, Annet = Liste<Regel.Regeldel>.Tom }), 140).Navn("Enhet")));
                if (r.Hyppighet == Hyppighet.Ukentlig)
                    mer.Children.Add(Ui.Rad(6, GjentakelseValg.Ukedager.Select((d, n) => (UIElement?)Ui.Valgknapp(null, d.Bokstav, r.Dager.Contains(d.Kode), () => _s.EndreRegel(x => x.Veksle(d.Kode))).Navn(Norsk.Ukedager[n] + (r.Dager.Contains(d.Kode) ? ", valgt" : ""))).ToArray()));
            }
            var slutt = Ui.Rad(8, Ui.T("Slutter"), Ui.Nedtrekk(new[] { ("Aldri", Sluttvalg.Aldri), ("På en dato", Sluttvalg.PaaDato), ("Etter et antall ganger", Sluttvalg.EtterAntall) }, r.Sluttvalg, v => _s.EndreRegel(x => x.MedSlutt(v, M.Naa())), 180).Navn("Gjentakelsen slutter"));
            if (r.Til is { } til) { var d = new Datofelt("Siste dag"); d.Vis(til, false); d.Endret += x => _s.EndreRegel(y => y with { Til = Tid.Kl(x, 23, 59) }); slutt.Children.Add(d); }
            if (r.Antall is { } n) { var a = new NumberBox { Value = n, Minimum = 1, Maximum = 500, Width = 100, SpinButtonPlacementMode = NumberBoxSpinButtonPlacementMode.Compact }.Navn("Antall ganger"); _tall.Add((a, "Antall ganger")); a.ValueChanged += (_, e) => { if (!double.IsNaN(e.NewValue)) _s.EndreRegel(x => x with { Antall = (int)e.NewValue }); }; slutt.Children.Add(a); }
            mer.Children.Add(slutt);
        });
        var tekst = Ui.T("", 13, Ui.Dempet);
        _tegn.Add(() =>
        {
            tekst.Text = _s.U.Gjentakelse?.Beskrivelse ?? "";
            tekst.Visibility = tekst.Text == "" ? Visibility.Collapsed : Visibility.Visible;
            mer.Visibility = mer.Children.Count == 0 ? Visibility.Collapsed : Visibility.Visible;
        });
        return Ui.Stabel(8, Ui.Felt("Gjentakelse", valg), henter, mer, tekst);
    }

    private UIElement Deltakere()
    {
        var liste = Ui.Stabel(2); var forslag = Ui.Stabel(2);
        var felt = Ui.Tekstfelt("", "Navn eller e-postadresse", t => _s.NyDeltaker = t);
        var feil = Ui.T("", 12, Ui.Oransje);
        void LeggTil(string t, string? navn = null) { if (_s.LeggTilDeltaker(t, navn)) { felt.Text = ""; felt.Focus(FocusState.Programmatic); } }
        felt.KeyDown += (_, e) => { if (e.Key == VirtualKey.Enter && felt.Text.Trim() != "") { e.Handled = true; LeggTil(felt.Text); } };
        _tegn.Add(() =>
        {
            liste.Children.Clear();
            foreach (var d in _s.U.Deltakere)
                liste.Children.Add(Ui.Delt(Ui.T(d.Visningsnavn + (string.IsNullOrEmpty(d.Navn) ? "" : " · " + d.Epost) + (d.Meg ? " (deg)" : ""), 14), d.Meg ? null : Ui.Knapp("\uE711", "", () => _s.FjernDeltaker(d), Knappestil.Lenke, "Fjern " + d.Visningsnavn)));
            forslag.Children.Clear();
            foreach (var p in _s.Personforslag) { var b = Ui.Knapp("\uE710", p.Navn == "" ? p.Adresse : p.Navn + " · " + p.Adresse, () => LeggTil(p.Adresse, p.Navn), Knappestil.Lenke); b.HorizontalAlignment = HorizontalAlignment.Left; forslag.Children.Add(b); }
            feil.Text = _s.Deltakerfeil ?? "";
            feil.Visibility = _s.Deltakerfeil == null ? Visibility.Collapsed : Visibility.Visible;
        });
        return Ui.Stabel(5, Ui.T("Deltakere", 12, Ui.Dempet), liste, Ui.Delt(felt.Navn("Legg til deltaker"), Ui.Knapp(null, "Legg til", () => { if (felt.Text.Trim() != "") LeggTil(felt.Text); }), 8), forslag, feil,
            Ui.T("Invitasjonen sendes fra Google-kontoen kalenderen ligger på. Du blir spurt før noe sendes.", 12, Ui.Dempet));
    }

    // ---- Lagre, avbryte og lukke ----

    private void EndreVedlegg(Func<IReadOnlyList<Vedlegg>, IEnumerable<Vedlegg>> endring)
    {
        var foer = _s.U.Vedlegg ?? _s.U.Eksisterende?.Vedlegg ?? Liste<Vedlegg>.Tom;
        var etter = endring(foer).ToList();
        if (_ferdig) { if (etter.Except(foer).FirstOrDefault() is { } v) Skall.Si($"«{v.Tittel}» ligger i Google Disk, men er ikke lagt ved: skjemaet ble avbrutt."); return; }
        _s.SettVedlegg(etter);
    }

    /// <summary>Det som står i feltene nå, også det Tor nettopp skrev. Gir det som er feil, eller null.</summary>
    private string? LesFelt()
    {
        if (_start is not { } start || _slutt is not { } slutt) return null;
        string? feil = start.LesNaa();
        var sluttFoer = slutt.Verdi;
        feil ??= slutt.LesNaa();
        if (feil == null && !_s.U.HeleDagen && slutt.Verdi != sluttFoer && slutt.Verdi < _s.U.Start) feil = "Slutten er før starten.";
        foreach (var (felt, navn) in _tall)
        {
            if (!felt.IsLoaded || felt.Text.Trim() == (double.IsNaN(felt.Value) ? "" : felt.Value.ToString())) continue;
            if (int.TryParse(felt.Text.Trim(), out int n) && n >= felt.Minimum && n <= felt.Maximum) felt.Value = n;
            else feil ??= $"{navn} må være et tall fra {felt.Minimum} til {felt.Maximum}.";
        }
        return feil;
    }

    public override void Lagre()
    {
        if (_ferdig) return;
        if (LesFelt() is { } feil) { Skall.Si(feil + " Ingenting er lagret."); return; }
        Lagre(null, null);
    }

    private void Lagre(Omfang? omfang, bool? send, bool flytt = false)
    {
        if (_ferdig) return;
        if (_laster > 0) { Skall.Si("Vent til vedlegget er lastet opp. Ingenting er lagret ennå."); return; }
        switch (_s.Lagre(omfang, send, flytt))
        {
            case Lagresteg.BekreftFlytting b: Skall.Velg(b.Tekst + " Ingenting er lagret ennå.", [(b.Knapp, () => Lagre(omfang, send, true))]); break;
            case Lagresteg.VelgOmfang v: Skall.Velg("Hendelsen gjentas. Hva skal endres?", v.Valg.Select(x => (x.Tekst, (Action)(() => Lagre(x.Verdi, send, flytt))))); break;
            case Lagresteg.VelgSending v: Skall.Velg("Skal deltakerne få e-post? " + v.Gjester.Replace("\n", ". ") + ". Ingenting er lagret ennå.", v.Valg.Select(x => (x.Tekst, (Action)(() => Lagre(omfang, x.Verdi, flytt))))); break;
            case Lagresteg.Stoppet s: Skall.Si(s.Tekst); break;
            case Lagresteg.Lagret l:
                _ferdig = true;
                Skall.Fjern(this);
                if (M.Lager.Hendelse(l.Id) is not { } h) { Skall.Si("Lagret"); break; }
                if (Skall.Aktiv is HendelseSide side) side.Bytt(h); else { M.Navigasjon.GaaTil(h.Start); M.Navigasjon.Velg(h); }
                Skall.Si(_s.ErNy ? $"«{h.Tittel}» er lagt inn" : $"«{h.Tittel}» er lagret");
                break;
        }
    }

    public void Avbryt() { _s.Avbryt(); _ferdig = true; Skall.Fjern(this); }
    public void LagreKladd() { if (_ferdig) return; LesFelt(); _s.LagreKladd(); }

    public override void Lukket()
    {
        _s.Endret -= Skall.Tegn;
        if (_ferdig) return;
        _s.LagreKladd();
        bool tomt = _s.ErNy && _s.U.Tittel.Trim() == "" && _s.U.Sted.Trim() == "" && _s.U.Notat.Trim() == "" && _s.U.Deltakere.Count == 0;
        if (!tomt && !_s.U.Likt(_aapnet with { Gjentakelse = _s.U.Gjentakelse, GjentakelseHentet = _s.U.GjentakelseHentet }))
            Skall.Si("Ikke lagret i kalenderen, men det du skrev er tatt vare på i ett døgn");
    }
}
