namespace Almanakk.Skjerm;

/// <summary>Innstillingene, i de samme delene som på Mac pluss stemmen.</summary>
internal sealed class InnstillingerSide(Skall skall, string del) : Side(skall)
{
    public static readonly string[] Deler = ["Kontoer", "Kalendere", "Generelt", "Synk", "Stemme"];
    private string _del = Deler.Contains(del) ? del : "Kontoer";
    private readonly Flytpanel _faner = new() { Midtstilt = true, Mellomrom = 8, Linjeavstand = 8 };
    private readonly StackPanel _innhold = new() { Spacing = 8 };
    private ScrollViewer _rull = null!;
    private string _tegnet = "";
    private Stemmepanel? _stemme;

    public override string Navn => "Innstillinger";

    protected override FrameworkElement Bygg()
    {
        var topp = Topp();
        var tittel = new TextBlock { Text = "Innstillinger", FontFamily = Ui.Serif, FontSize = 27, Foreground = Ui.P(Ui.Topptekst), Margin = new(0, 8, 0, 8) };
        // Raden må løses fra toppen før den legges i en ny stabel
        var rad = topp.Child;
        topp.Child = null;
        topp.Child = Ui.Stabel(0, rad, tittel, _faner);
        return Ramme(topp, _rull = Rull(_innhold, 720));
    }

    public void Bytt(string del) { _del = del; _tegnet = ""; _rull?.ChangeView(null, 0, null, true); Oppdater(); }
    public override void Lukket() { if (_stemme != null) _stemme.Lytter = false; }

    public override void Oppdater()
    {
        _ = Flate;
        // Bare det som vises, avgjør om siden tegnes på nytt: ellers mister navnefeltene markøren mens Tor skriver
        string naa = _del + "|" + Stempel();
        if (naa == _tegnet) return;
        _tegnet = naa;
        _faner.Children.Clear();
        foreach (string d in Deler) _faner.Children.Add(Ui.Valgknapp(null, d, d == _del, () => Bytt(d), iToppen: true));
        if (_stemme != null && _del != "Stemme") { _stemme.Lytter = false; _stemme = null; }
        _innhold.Children.Clear();
        switch (_del)
        {
            case "Kontoer": Kontoer(); break;
            case "Kalendere": Kalendere(); break;
            case "Generelt": Generelt(); break;
            case "Synk": Synk(); break;
            default: Stemmen(); break;
        }
    }

    private string Stempel()
    {
        var (l, v) = (M.Lager, M.Innstillinger.Verdi);
        return _del switch
        {
            "Kontoer" => M.ErInnlogget + string.Join(",", l.Kontoer.Select(k => k.Epost + l.TrengerInnlogging.Contains(k.Id) + string.Join("", Enum.GetValues<Googledel>().Select(d => M.Tilgang.Status(k.Id, d))))),
            "Kalendere" => string.Join(",", l.SynligeKalendere.Select(k => k.Id)) + v.Standardkalender + string.Join(";", v.Sett.Select(s => s.Id + (s.Ikon ?? "") + string.Join(",", s.Kalendere))),
            "Generelt" => $"{v.SkjulBursdager}{v.Vaktslutt}{v.VaktsluttStil}{v.KortDobbelttur}{v.SkjulteHendelser.Count}{v.Varsler}{v.VarselMinutter}{v.VisVaer}{v.Vaersted}{M.Vaer.Sted}{M.Vaer.Feil}",
            "Synk" => $"{M.ErInnlogget}{M.Konto}{M.Oppsett.Jobber}{M.Oppsett.Feil}{M.Oppsett.SistSynket}{l.VenterPaaSending}|{l.Avviste.Count}",
            _ => "",
        };
    }

    private void Legg(params UIElement?[] e) => Ui.Fyll(_innhold, e);
    private static TextBlock Hjelp(string t) => Ui.T(t, 13, Ui.Dempet);

    private void Kontoer()
    {
        if (!M.ErInnlogget)
        {
            Legg(new Innlogging { Tittel = "Logg inn i Almanakk", Forklaring = "Bruk den samme kontoen som i Gjøreliste. Da kommer kalenderne fra alle Google-kontoene dine." });
            return;
        }
        Legg(Ui.Overskrift("Google-kontoer"));
        if (M.Lager.Kontoer.Count == 0) Legg(Hjelp("Ingen kontoer er hentet ennå."));
        foreach (var k in M.Lager.Kontoer)
        {
            int n = M.Lager.Kalendere.Count(x => x.KontoId == k.Id);
            var linjer = Ui.Stabel(3, Ui.T(k.Epost, 15), Hjelp((string.IsNullOrEmpty(k.Navn) ? "" : k.Navn + " · ") + Norsk.Antall(n, "kalender", "kalendere")));
            if (M.Lager.TrengerInnlogging.Contains(k.Id)) linjer.Children.Add(Ui.T("Må logges inn på nytt i Brev på iPhone.", 13, Ui.Oransje));
            foreach (var d in Enum.GetValues<Googledel>()) if (M.Tilgang.Tekst(k.Id, d) is { } t) linjer.Children.Add(Ui.T(t, 13, Ui.Oransje));
            Legg(Ui.Strekrad(linjer));
        }
        Legg(new Border { Height = 6 }, Hjelp("En ny Google-konto legges til i Brev på iPhone. Den dukker opp her av seg selv neste gang kalenderen hentes."), Venstre(Ui.Knapp("\uE72C", "Hent kontoene på nytt", M.OppdaterAsync)));
    }

    private static Button Venstre(Button b) { b.HorizontalAlignment = HorizontalAlignment.Left; b.Margin = new(0, 6, 0, 0); return b; }

    private void Kalendere()
    {
        var l = M.Lager; var inn = M.Innstillinger;
        Legg(Ui.Overskrift("Standardkalender"), Hjelp("Nye hendelser havner her når du ikke velger noe annet."));
        if (l.Kalendere.Count == 0) { Legg(Hjelp("Logg inn for å velge kalendere.")); return; }
        Legg(Ui.Nedtrekk(l.Skrivbare.Select(k => (k.Navn + " · " + l.Epost(k), k.Id)).ToList(), l.Standard?.Id ?? "", v => inn.Endre(i => i.Standardkalender = v), 380).Navn("Standardkalender"));

        Legg(Ui.Overskrift("Kalendersett"), Hjelp("Et sett viser bare kalenderne du velger. Sett med ikon får egen knapp øverst i kalenderen."));
        foreach (var s in inn.Verdi.Sett.ToList())
        {
            Kalendersett Naa() => inn.Verdi.Sett.FirstOrDefault(x => x.Id == s.Id) ?? s;
            var navn = Ui.Tekstfelt(s.Navn, "Navn på settet", t => { if (Naa().Navn != t) inn.EndreSett(Naa() with { Navn = t }); });
            var kal = Ui.Flyt(l.SynligeKalendere.Select(k => (UIElement?)Ui.Hake(k.Navn, s.Kalendere.Contains(k.Id), paa =>
                inn.EndreSett(Naa() with { Kalendere = paa ? [.. Naa().Kalendere, k.Id] : Naa().Kalendere.Where(x => x != k.Id).TilListe() }))).ToArray());
            kal.Mellomrom = 18; kal.Linjeavstand = 0;
            var ikoner = Ui.Flyt([Ui.Valgknapp(null, "Ingen knapp", s.Ikon == null, () => inn.EndreSett(Naa() with { Ikon = null })),
                .. Kalendersett.Ikoner.Select(i =>
                {
                    var b = Ui.Valgknapp(Settikon.Glyf(i.Symbol), "", s.Ikon == i.Symbol, () => inn.EndreSett(Naa() with { Ikon = i.Symbol }));
                    return (UIElement?)b.Navn(i.Navn + (s.Ikon == i.Symbol ? ", valgt" : ""), i.Navn);
                })]);
            Legg(Ui.Kort(Ui.Stabel(10, Ui.Delt(navn, Ui.Knapp("\uE74D", "Slett settet", () =>
            {
                var gammelt = Naa();
                inn.SlettSett(s.Id);
                Skall.SiMedAngre($"Settet «{gammelt.Navn}» er slettet", () => inn.Endre(v => { if (v.Sett.All(x => x.Id != gammelt.Id)) v.Sett.Add(gammelt); }));
            })), kal, Hjelp("Ikon på hurtigknappen"), ikoner)));
        }
        Legg(Venstre(Ui.Knapp("\uE710", "Nytt kalendersett", () => inn.NyttSett(l.SynligeKalendere.Select(k => k.Id)))));
    }

    private void Generelt()
    {
        var inn = M.Innstillinger; var v = inn.Verdi;
        Legg(Ui.Overskrift("I kalenderen"), Ui.Bryter("Vis bursdager", !v.SkjulBursdager, p => inn.Endre(i => i.SkjulBursdager = !p)),
            Ui.Bryter("Kort slutt på dobbeltturer", v.KortDobbelttur, p => inn.Endre(i => i.KortDobbelttur = p)),
            Ui.Felt("Slutten på en nattevakt som går over i ny uke", Ui.Nedtrekk(new[] { ("Skjult", Vaktslutt.Skjult), ("Avkortet", Vaktslutt.Avkortet), ("Hele teksten", Vaktslutt.HeleTeksten) }, v.Vaktslutt, x => inn.Endre(i => i.Vaktslutt = x))));
        if (v.Vaktslutt != Vaktslutt.Skjult)
            Legg(Ui.Felt("Utseende på slutten", Ui.Nedtrekk(new[] { ("Skravert", VaktsluttStil.Skravert), ("Lysere", VaktsluttStil.Lysere), ("Vanlig", VaktsluttStil.Vanlig) }, v.VaktsluttStil, x => inn.Endre(i => i.VaktsluttStil = x))));
        if (v.SkjulteHendelser.Count > 0)
            Legg(Ui.Delt(Ui.T(Norsk.Antall(v.SkjulteHendelser.Count, "hendelse er skjult", "hendelser er skjult")), Ui.Knapp(null, "Vis igjen", M.Lager.VisAlleSkjulte)));

        Legg(Ui.Overskrift("Varsler"), Ui.Bryter("Vis varsler i Windows", v.Varsler, p => inn.Endre(i => i.Varsler = p, synkes: false)));
        if (v.Varsler) Legg(Ui.Felt("Standard for hendelser uten eget varsel", Ui.Nedtrekk(Innstillinger.Varselvalg.Select(m => (Hendelse.VarselTekst(m), m)).ToList(), v.VarselMinutter, m => inn.Endre(i => i.VarselMinutter = m, synkes: false))));
        Legg(Hjelp("Varslene kommer også når Almanakk er lukket."));

        Legg(Ui.Overskrift("Vær"), Ui.Bryter("Vis været fra Yr", v.VisVaer, p => { inn.Endre(i => i.VisVaer = p, synkes: false); _ = Ui.Kjor("Vær", () => M.Vaer.OppdaterAsync(true)); }));
        if (!v.VisVaer) return;
        void Velg(Vaersted? s) { inn.Endre(i => i.Vaersted = s, synkes: false); _ = Ui.Kjor("Vær", () => M.Vaer.OppdaterAsync(true)); }
        Legg(Ui.T(v.Vaersted is { } sted ? "Sted: " + sted.Navn : "Sted: der PC-en er" + (M.Vaer.Sted is { } her ? $" ({her})" : ""), 14));
        if (M.Vaer.Feil is { } feil) Legg(Ui.T(feil, 13, Ui.Oransje));
        var treff = Ui.Stabel(2);
        var sok = Ui.Tekstfelt("", "Skriv et sted i Norge", _ => { });
        async Task Sok()
        {
            if (sok.Text.Trim() == "") return;
            var funn = await M.Vaertjeneste.SokAsync(sok.Text.Trim());
            treff.Children.Clear();
            if (funn.Count == 0) treff.Children.Add(Hjelp("Fant ikke noe sted med det navnet."));
            foreach (var f in funn) { var b = Ui.Knapp("\uE707", f.Navn, () => Velg(f), Knappestil.Lenke, "Vis været her"); b.HorizontalAlignment = HorizontalAlignment.Left; treff.Children.Add(b); }
        }
        sok.KeyDown += (_, e) => { if (e.Key == VirtualKey.Enter) { e.Handled = true; _ = Ui.Kjor("Stedsøk", Sok); } };
        Legg(Ui.Delt(sok.Navn("Søk etter sted for været"), Ui.Knapp("\uE721", "Søk", Sok), 8), treff, v.Vaersted == null ? null : Venstre(Ui.Knapp("\uE81D", "Bruk stedet der PC-en er", () => Velg(null))));
    }

    private void Synk()
    {
        Legg(Ui.Overskrift("Konto"));
        if (!M.ErInnlogget)
        {
            Legg(new Innlogging { Tittel = "Logg inn", Forklaring = "Den samme kontoen som i Gjøreliste. Kalendersettene og valgene dine følger med fra Mac og iPhone." });
            return;
        }
        Legg(Ui.T(M.Konto ?? "Innlogget", 15), Hjelp("Kalendersett, standardkalender og visningsvalg er like på iPhone, Mac og Windows."));
        if (M.Lager.VenterPaaSending is > 0 and var n) Legg(Ui.T(Norsk.Antall(n, "endring", "endringer") + " er ikke sendt til Google ennå.", 13, Ui.Oransje));
        if (M.Lager.Avviste.Count is > 0 and var nei) Legg(Ui.T("Google avviste " + Norsk.Antall(nei, "endring", "endringer") + ". Du kan prøve igjen fra kalenderen.", 13, Ui.Oransje));
        if (M.Oppsett.Feil is { } f) Legg(Ui.T(f, 13, Ui.Oransje));
        Legg(Hjelp(M.Oppsett.Jobber ? "Synker nå" : M.Oppsett.SistSynket is { } t ? "Sist synket " + Norsk.Dato(t, "d. MMMM 'kl.' HH:mm") : "Ikke synket ennå"));
        var rad = Ui.Flyt(Ui.Knapp("\uE895", "Synk nå", M.Oppsett.SynkAsync, Knappestil.Blaa), Ui.Knapp(null, "Logg ut", () =>
        {
            var ikke = M.IkkeSendt;
            Skall.Velg(ikke.Count > 0
                    ? $"{Norsk.Antall(ikke.Count, "endring", "endringer")} er ikke sendt, og går tapt hvis du logger ut nå: {string.Join(", ", ikke.Take(5))}{(ikke.Count > 5 ? $" og {ikke.Count - 5} til" : "")}."
                    : "Kalenderen fjernes fra denne PC-en. Ingenting slettes hos Google.",
                [(ikke.Count > 0 ? "Logg ut og kast endringene" : "Logg ut", () => _ = Ui.Kjor("Logg ut", M.LoggUtAsync))]);
        }));
        rad.Margin = new(0, 8, 0, 0);
        Legg(rad, Ui.Overskrift("Versjon"), Ui.T("Almanakk " + UpdateService.Felles.DenneVersjonen), new OppdateringsKnapp { HorizontalAlignment = HorizontalAlignment.Left });
    }

    private void Stemmen()
    {
        _stemme = new() { Lytter = !Program.Prove };
        Legg(_stemme, Ui.Overskrift("Dette kan du si"));
        foreach (var (si, hva) in new[]
        {
            ("«Lunsj med Per i morgen halv ett»", "legges inn med en gang, med Angre"), ("«Vis uke», «neste», «gå til fredag»", "blar i kalenderen"), ("«Hva har jeg i morgen», «vis fredag»", "viser dagen"),
            ("«Flytt møtet i morgen», «avlys tannlegen», «inviter Per til møtet»", "åpner hendelsen, og du gjør resten med knappene"), ("«Bytt til jobb», «alle kalendere»", "bytter kalendersett"),
            ("«Rediger», «dupliser», «slett», «flytt til dagen etter»", "gjelder hendelsen som er åpen"), ("«Svar ja», «bli med», «vis veien»", "svarer på eller åpner møtet"),
            ("«Søk etter tannlege», «når er tannlegen», «finn et tidspunkt»", "søker, eller lager en spørreundersøkelse"), ("«Lagre», «avbryt», «angre», «skriv ut»", "som knappene"),
        }) Legg(Ui.Strekrad(Ui.Stabel(1, Ui.T(si, 14), Hjelp(hva))));
        Legg(Hjelp("Er tiden usikker, for eksempel «klokka sju», blir ingenting lagt inn: hurtigfeltet åpnes ferdig utfylt. Stemmen sender aldri noe til deltakere."));
    }
}
