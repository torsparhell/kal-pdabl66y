namespace Gjoremal;

/// <summary>Innstillingene. Alt virker med en gang.</summary>
internal sealed class InnstillingerSide : Side
{
    private readonly ScrollViewer _rull;
    private readonly StackPanel _flate = Ui.Kolonne(0);
    private readonly Dictionary<string, (string Sig, UIElement E)> _kjent = new();
    private readonly string? _del;
    private readonly HashSet<string> _apne = new();
    private Stemmepanel? _stemme;
    private bool _alleHistorikk, _loggUt;

    public InnstillingerSide(Skall s, string? del = null) : base(s)
    {
        _del = del;
        if (del == "historikk") _alleHistorikk = true;
        _rull = Rull(_flate, 760);
    }

    public override string Navn => "Innstillinger";
    public override FrameworkElement Innhold => _rull;

    public override void Vist()
    {
        if (_del == null) return;
        // Rett til delen knappen handler om, etter at siden er målt
        Bevegelse.Om(0.15, () =>
        {
            if (_kjent.GetValueOrDefault("h:" + _del).E is FrameworkElement e)
                _rull.ChangeView(null, Math.Max(0, e.TransformToVisual(_flate).TransformPoint(new(0, 0)).Y), null, true);
        });
    }

    private Action<Action<Innstillinger>> Endre => M.EndreInnstillinger;

    public override void Oppdater()
    {
        var b = new List<Bit>();
        void H(string nokkel, string tekst) => b.Add(new("h:" + nokkel, tekst, () => Ui.Overskrift(tekst, 19).Med(0, b.Count == 0 ? 0 : 26, 0, 6)));
        void L(string nokkel, string sig, Func<UIElement> lag) => b.Add(new(nokkel, sig, lag));
        void Bry(string nokkel, string navn, bool paa, Action<bool> bytt) => L(nokkel, paa + "", () => Linje(navn, Ui.Bryter(paa, navn, bytt)));
        Innstillinger i = M.Innstillinger;

        b.Add(new("tittel", "", () => Ui.Overskrift("Innstillinger", 25)));
        H("visning", "Lista");
        L("topp", i.Topp, () => Linje("Toppen", Ui.Velger(new[] { ("tavle", "Poengtavla"), ("strekning", "Dagens strekning") }, i.Topp == "strekning" ? "strekning" : "tavle", v => Endre(x => x.Topp = v), "Toppen")));
        L("antall", i.Antall + "", () => Linje("Vis " + i.Antall + " om gangen, og 5 til på store skjermer", Ui.Rad(6,
            Ui.Knapp("–", i.Antall > 3 ? () => Endre(x => x.Antall = i.Antall - 1) : null, null, Stil.Ramme, "Færre").Navn("Færre om gangen"), Ui.Knapp("+", i.Antall < 15 ? () => Endre(x => x.Antall = i.Antall + 1) : null, null, Stil.Ramme, "Flere").Navn("Flere om gangen"))));
        Bry("stor", "Første oppgave stor", i.ForsteStor, v => Endre(x => x.ForsteStor = v));
        Bry("samlet", "Husarbeid i samme liste", i.Samlet, v => Endre(x => x.Samlet = v));
        Bry("innbokser", "Vis innbokser under gjøremålene", i.Innbokser, v => Endre(x => x.Innbokser = v));
        L("likt", "", () => Ui.T("Innstillingene er de samme på iPhone, Mac og nettsiden.", 12, Ui.Graa).Med(0, 8));

        H("plakat", "Plakat på fridager");
        Bry("ferie", "Feriemodus", i.Plakat.Feriemodus, v => M.EndrePlakat(p => p.Feriemodus = v));
        L("fridager", string.Join(",", i.Plakat.Av) + i.Plakat.Bursdag, () => Fridager(i.Plakat));

        H("uke", "Ukevisning");
        L("ukehvor", M.Valg.Ukevisning, () => Linje("Vis uka", Ui.Velger(new[] { ("begge", "Begge steder"), ("lista", "Bare i lista"), ("oppgaven", "Bare i oppgaven") }, M.Valg.Ukevisning, v => { M.Valg.Ukevisning = v; S.Bestill(); }, "Vis uka")));
        foreach (string k in M.Valg.KjenteKalendere)
            Bry("kal:" + k, k, !M.Valg.SkjulteKalendere.Contains(k), v => { M.Valg.SkjulteKalendere = v ? M.Valg.SkjulteKalendere.Where(x => x != k).ToList() : M.Valg.SkjulteKalendere.Append(k).ToList(); S.Bestill(); });

        H("vekt", "Hvor mye teller");
        foreach (var (del, navn) in Innstillinger.Deler)
        {
            (double, string)[] valg = { (0, "Teller ikke"), (0.5, "Halvt"), (1, "Vanlig"), (1.5, "Mye"), (2, "Dobbelt") };
            double v = i.Vekt(del);
            L("vekt:" + del, v + "", () => Linje(navn, Valgknapp(navn, valg.FirstOrDefault(x => x.Item1 == v).Item2 ?? "Vanlig", valg, v, ny => Endre(x => x.SettVekt(del, ny)))));
        }
        L("vektfot", "", () => Ui.Kolonne(2, Ui.T("Opptil 100 poeng", 13, Ui.Topptekst), Ui.T("• Din prioritet: 10 / 30 / 50\n• Frist: opptil 20\n• Claudes hast: opptil 20\n• Ventetid: opptil 10", 13, Ui.Graa)).Med(0, 9));

        H("spill", "Spill og eksperimenter");
        foreach (Eksperiment e in Eksperiment.Alle)
        {
            string modus = M.Modus(e);
            bool apen = _apne.Contains(e.Nokkel);
            L("e:" + e.Nokkel, modus + apen + M.Aktiv(e) + (apen ? M.Maling(e) + string.Join(",", M.Maling(e).Siste) : ""), () => Eksperimentet(e, modus, apen));
        }

        H("laert", "Det Claude har lært");
        if (M.Laert.Count == 0) L("ingenlaert", "", () => Ui.T("Ingenting ennå. Si «Ikke lag flere sånne» når du stryker en oppgave.", 13, Ui.Graa).Med(0, 6));
        foreach (Laert r in M.Laert)
            L("l:" + r.Id, r.Tekst, () => Ui.Linje(Ui.Kolonner("*a", 12, Ui.Kolonne(1, Ui.T(r.Regel), r.Dato == null ? null : Ui.T("Lært " + Tekst.DagOgMaaned(r.Dato), 12, Ui.Graa)), Ui.Knapp("Glem", () => M.Glem(r.Id)).Navn("Glem: " + r.Regel))));

        H("historikk", "Historikk");
        IReadOnlyList<Historikkrad> alle = M.Historikk();
        if (alle.Count == 0) L("ingenhist", "", () => Ui.T("Ingenting ennå.", 13, Ui.Graa).Med(0, 6));
        foreach (Historikkrad r in alle.Take(_alleHistorikk ? 200 : 3))
            L("hi:" + r.Id, r.ToString(), () => Ui.Linje(Ui.Kolonner("a*a", 12, Ui.Ikon(Ui.Fra(r.Symbol), 14, Ui.Lys), Ui.Kolonne(1, Ui.T(r.Tekst), Ui.T(r.NaarTekst, 12, Ui.Graa)),
                r.Angret ? Ui.T("Angret", 13, Ui.Graa) : r.KanAngres ? Ui.Knapp(r.Id.StartsWith("c-", StringComparison.Ordinal) ? "Fjern" : "Angre", () => M.AngreHistorikk(r)).Navn("Angre: " + r.Tekst) : null)));
        if (alle.Count > 3) L("allehist", _alleHistorikk + "", () => Ui.Knapp(_alleHistorikk ? "Vis færre" : "Vis hele historikken", () => { _alleHistorikk = !_alleHistorikk; Oppdater(); }, _alleHistorikk ? "opp" : "ned", Stil.Lenke).Plass(HorizontalAlignment.Left).Med(-10, 6));

        H("konto", "Konto");
        L("kontorad", M.Innlogget + M.Konto + _loggUt + (_loggUt && M.HarVentende), Kontoen);

        H("stemme", "Stemme");
        L("stemmepanel", "", () => _stemme ??= new Stemmepanel { Lytter = !Program.Prove, VisTittel = false });

        H("om", "Om Gjøremål");
        L("omtekst", UpdateService.Felles.DenneVersjonen, () => Ui.Kolonne(8,
            Ui.T("Versjon " + UpdateService.Felles.DenneVersjonen + (Program.Prove ? " · prøvemodus med oppdiktede data" : ""), 14),
            new OppdateringsKnapp { HorizontalAlignment = HorizontalAlignment.Left },
            Ui.T("Ordlistene i pausespillene er laget fra wordfreq av Robyn Speer m.fl., CC BY-SA 4.0.", 13, Ui.Graa),
            Ui.T("Noen av ikonene er fra Tabler Icons, MIT-lisens.", 13, Ui.Graa),
            Ui.Flyt(Ui.Knapp("wordfreq", () => S.AapneUt(new Uri("https://github.com/rspeer/wordfreq")), "ut"), Ui.Knapp("CC BY-SA 4.0", () => S.AapneUt(new Uri("https://creativecommons.org/licenses/by-sa/4.0/deed.no")), "ut"))));
        Ui.Bytt(_flate, _kjent, b);
    }

    private static UIElement Linje(string navn, UIElement hoyre)
    {
        Border b = Ui.Linje(hoyre is StackPanel { Children.Count: > 2 } ? Ui.Kolonne(7, Ui.T(navn), hoyre) : Ui.Kolonner("*a", 12, Ui.T(navn), hoyre), luft: 7);
        b.MinHeight = 44;
        return b;
    }

    private static Button Valgknapp<V>(string hva, string verdi, IEnumerable<(V, string)> valg, V naa, Action<V> velg)
    {
        Button k = Ui.Knapp(verdi, null, null, Stil.Ramme, pil: true);
        k.Navn(hva + ": " + verdi);
        k.Flyout = Menyer.Sen(m => { foreach (var (v, n) in valg) m.Punkt(n, () => velg(v), Equals(v, naa) ? "hake" : null); }, FlyoutPlacementMode.BottomEdgeAlignedRight);
        return k;
    }

    private UIElement Fridager(PlakatValg p)
    {
        StackPanel k = Ui.Kolonne(0);
        foreach (PlakatDag d in PlakatDag.Alle)
        {
            UIElement hoyre = Ui.Bryter(!p.Av.Contains(d.Nokkel), "Plakat " + d.Navn, v => M.EndrePlakat(x => x.Av = v ? x.Av.Where(a => a != d.Nokkel).ToList() : x.Av.Append(d.Nokkel).ToList()));
            if (d.Nokkel == "bursdag")
            {
                string dato = p.Bursdag.Length == 5 && Tid.Prov("2028-" + p.Bursdag) is not null ? Tekst.DagOgMaaned("2028-" + p.Bursdag) : "Velg dato";
                Button velg = Ui.Knapp(dato, null, "kalender");
                velg.Navn("Bursdagsdato: " + dato);
                var maned = new ComboBox { MinWidth = 130, ItemsSource = Enumerable.Range(1, 12).Select(m => System.Globalization.CultureInfo.GetCultureInfo("nb-NO").DateTimeFormat.GetMonthName(m)).ToList() }.Navn("Måned");
                var dag = new ComboBox { MinWidth = 76 }.Navn("Dag");
                void Dager() { int valgt = Math.Max(0, dag.SelectedIndex); int n = DateTime.DaysInMonth(2028, Math.Max(0, maned.SelectedIndex) + 1); dag.ItemsSource = Enumerable.Range(1, n).ToList(); dag.SelectedIndex = Math.Min(valgt, n - 1); }
                maned.SelectedIndex = p.Bursdag.Length == 5 && int.TryParse(p.Bursdag[..2], out int m0) ? Math.Clamp(m0 - 1, 0, 11) : 0;
                Dager();
                if (p.Bursdag.Length == 5 && int.TryParse(p.Bursdag[3..], out int d0)) dag.SelectedIndex = Math.Clamp(d0 - 1, 0, dag.Items.Count - 1);
                maned.SelectionChanged += (_, _) => Dager();
                var f = new Flyout();
                f.Content = Ui.Rad(8, dag, maned, Ui.Knapp("Lagre", () => { f.Hide(); M.EndrePlakat(x => x.Bursdag = (maned.SelectedIndex + 1).ToString("00") + "-" + (dag.SelectedIndex + 1).ToString("00")); }, null, Stil.Hoved));
                velg.Flyout = f;
                hoyre = Ui.Rad(10, velg, hoyre);
            }
            k.Children.Add(Linje(d.Navn, hoyre));
        }
        return k;
    }

    private UIElement Eksperimentet(Eksperiment e, string modus, bool apen)
    {
        StackPanel p = Ui.Kolonne(6, Ui.T(e.Navn, 14, fet: true), Ui.T(apen ? e.Forklaring : e.Kort, 13, Ui.Graa),
            Ui.Flyt(Ui.Velger(new[] { ("auto", "Auto"), ("pa", "På"), ("av", "Av") }, modus, v => M.SettModus(e, v), e.Navn), Ui.T(M.Aktiv(e) ? "På nå" : "Av nå", 12, M.Aktiv(e) ? Ui.Lys : Ui.Graa),
                Ui.Knapp(apen ? "Vis mindre" : "Vis mer", () => { if (!_apne.Remove(e.Nokkel)) _apne.Add(e.Nokkel); Oppdater(); }, apen ? "opp" : "ned", Stil.Ren).Navn((apen ? "Vis mindre om " : "Vis mer om ") + e.Navn)));
        if (apen)
        {
            Spillstatistikk m = M.Maling(e);
            static string T(double d) => d.ToString("0.#", System.Globalization.CultureInfo.GetCultureInfo("nb-NO"));
            p.Children.Add(Ui.Flyt(Ui.Ikon("ja", 13, Ui.Lys), Ui.T(m.Opp.ToString(), 13), Ui.Ikon("nei", 13, Ui.Graa), Ui.T(m.Ned.ToString(), 13), Ui.T(m.Ignorert + " uten svar", 13, Ui.Graa),
                m.Utlost > 0 ? Ui.T("Utløst " + Tekst.Antall(m.Utlost, "gang", "ganger"), 13, Ui.Graa) : null));
            if (m.Fortsatte is double f) p.Children.Add(Ui.T("Etterpå fortsatte du " + T(f * 100) + " % av gangene" + (m.Vanlig is double v ? ", mot vanligvis " + T(v * 100) + " %" : "") + ".", 13));
            if (m.SnittPaa is double a) p.Children.Add(Ui.T("Snitt " + T(a) + " om dagen på (" + Tekst.Antall(m.DagerPaa, "dag", "dager") + ")" + (m.SnittAv is double c ? ", " + T(c) + " av (" + Tekst.Antall(m.DagerAv, "dag", "dager") + ")" : "") + ".", 13));
        }
        return Ui.Linje(p, luft: 10);
    }

    private UIElement Kontoen()
    {
        if (!M.Innlogget) return Ui.Kolonne(8, Ui.T("Logg inn for å hente og lagre oppgavene. Det er samme konto som på iPhone.", 13, Ui.Graa), new Innloggingsskjema(S, stor: false)).Med(0, 6);
        if (!_loggUt) return Ui.Linje(Ui.Kolonner("*a", 12, Ui.T("Logget inn som " + M.Konto), Ui.Knapp("Logg ut", () => { _loggUt = true; Oppdater(); })));
        void Ut(bool forkast) => Skall.Kjor("Logg ut", async () => { if (await M.LoggUtAsync(forkast)) { _loggUt = false; S.TilLista(); } S.Bestill(); });
        return M.HarVentende
            ? Ui.Kolonne(8, Ui.T(M.VentendeTekst + " Logger du ut nå, forsvinner det som ikke er sendt.", 14), Ui.Flyt(
                Ui.Knapp("Send først", () => Skall.Kjor("Sending", async () => { if (await M.SendVentendeAsync()) Ut(false); else Oppdater(); }), null, Stil.Hoved), Ui.Knapp("Logg ut og forkast", () => Ut(true)), Ui.Knapp("Avbryt", () => { _loggUt = false; Oppdater(); }, null, Stil.Ren)))
            : Ui.Kolonne(8, Ui.T("Oppgavene fjernes fra denne PC-en, men ligger trygt på serveren.", 14), Ui.Flyt(Ui.Knapp("Logg ut", () => Ut(false), null, Stil.Hoved), Ui.Knapp("Avbryt", () => { _loggUt = false; Oppdater(); }, null, Stil.Ren)));
    }
}
