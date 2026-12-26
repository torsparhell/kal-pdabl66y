namespace Almanakk.Skjerm;

/// <summary>Svarene på en spørreundersøkelse, og valget av tiden møtet blir.</summary>
internal sealed class UndersokelseSide(Skall skall, Guid id) : Side(skall)
{
    private readonly StackPanel _innhold = new() { Spacing = 0 };
    private readonly Grid _topp = new();
    private static readonly Color Groenn = Ui.C(0x5DCAA5);
    public override string Navn => "Undersøkelsen";

    protected override FrameworkElement Bygg() { _ = Ui.Kjor("Spørreundersøkelser", M.Forslag.HentVedVisningAsync); return Ramme(_topp, Rull(_innhold, 1000)); }

    public override void Oppdater()
    {
        _ = Flate;
        var l = M.Forslag;
        if (l.Finn(id) is not { } f) { if (!l.Laster && !l.Jobber) Skall.DispatcherQueue.TryEnqueue(() => Skall.Fjern(this)); return; }
        var hendelse = f.HendelseId == null ? null : M.Lager.AlleHendelser.FirstOrDefault(h => h.HendelseId == f.HendelseId);
        SettTopp(_topp, 
            f.Avgjort && f.Valgt is { } v ? Ui.Knapp("\uE787", "Vis i kalenderen", () => { Skall.TilKalenderen(); M.Navigasjon.GaaTil(v.Start); if (hendelse != null) Skall.VisHendelse(hendelse); }, Knappestil.Blaa) : null,
            Ui.Knapp("\uE72C", "Oppdater", l.HentAsync, Knappestil.Topp),
            f.Aapen ? Ui.Knapp(null, "Avlys", () => Skall.Velg("Tidene som er holdt av, fjernes fra kalenderen. Lenken slutter å virke.", [(Forslagslager.AvlysTekst, () => _ = Ui.Kjor("Avlys", () => l.AvlysAsync(f)))]), Knappestil.Topp) : null,
            Ui.Knapp(null, "Slett", () => Skall.Velg("Undersøkelsen forsvinner for godt.", [(Forslagslager.SlettTekst, () => _ = Ui.Kjor("Slett", async () => { if (await l.SlettAsync(f)) Skall.Fjern(this); }))]), Knappestil.Topp));

        var c = _innhold.Children;
        c.Clear();
        c.Add(new TextBlock { Text = f.Tittel, FontFamily = Ui.Serif, FontSize = 27, TextWrapping = TextWrapping.Wrap, Foreground = Ui.P(Ui.Tekst) });
        c.Add(Ui.T(string.Join(" · ", new[] { f.StatusTekst, Moteforslag.Varighet(f.VarighetMin), f.Sted, f.Aapen && f.Frist is { } fr ? "frist " + Norsk.Dato(fr, "EEEE d. MMMM 'kl.' HH:mm") : null }.Where(s => !string.IsNullOrEmpty(s))), 14, Ui.Dempet));
        if (!string.IsNullOrEmpty(f.Beskrivelse)) { var b = Ui.T(f.Beskrivelse, 14); b.Margin = new(0, 8, 0, 0); c.Add(b); }
        if (l.Jobber) c.Add(Ui.Rad(8, new ProgressRing { Width = 18, Height = 18, MinWidth = 18, MinHeight = 18 }, Ui.T("Arbeider", 13, Ui.Dempet)));
        if (l.Feil is { } feil) c.Add(Ui.Kort(Ui.Delt(Ui.T(feil, 13), Ui.Knapp(null, "OK", l.LukkFeil)), Ui.Oransje));
        if (f.Avgjort && f.Valgt is { } valgt) c.Add(Ui.Kort(Ui.T("Møtet er " + Tidstekst(valgt) + ".", 15, fet: true), Groenn));

        if (f.NyePaaLenken.Count > 0)
        {
            c.Add(Ui.Overskrift("Ny på lenken"));
            c.Add(Ui.T("De svarte uten å være invitert. Skal de få invitasjonen når tiden er valgt?", 13, Ui.Dempet));
            foreach (var s in f.NyePaaLenken)
                c.Add(Ui.Strekrad(Ui.Delt(Ui.Stabel(1, Ui.T(s.Navn, 14), Ui.T(s.Epost ?? "", 12, Ui.Dempet)), Ui.Rad(8, Ui.Knapp(null, "Legg til", () => l.GodkjennAsync(s, true), Knappestil.Blaa, "Får invitasjonen når du har valgt tiden"), Ui.Knapp(null, "Avvis", () => l.GodkjennAsync(s, false))))));
        }

        c.Add(Ui.Overskrift(f.Aapen ? "Når passer det?" : "Svarene"));
        c.Add(new ScrollViewer { Content = Tabell(f), HorizontalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollMode = ScrollMode.Auto, VerticalScrollBarVisibility = ScrollBarVisibility.Disabled, VerticalScrollMode = ScrollMode.Disabled });
        if (f.Svar.Count == 0) c.Add(Ui.T("Ingen har svart ennå.", 13, Ui.Dempet));
        if (f.HarIkkeSvart is { } mangler) { var t = Ui.T(mangler, 13, Ui.Dempet); t.Margin = new(0, 10, 0, 0); c.Add(t); }
        foreach (var s in f.Svar.Where(s => !string.IsNullOrWhiteSpace(s.Kommentar))) { var t = Ui.T($"{s.Navn}: «{s.Kommentar}»", 13); t.Margin = new(0, 8, 0, 0); c.Add(t); }

        if (f.Aapen) { c.Add(Ui.Overskrift("Lenken")); c.Add(Lenkeboks(f)); }
    }

    private static string Tidstekst(Moteforslag.Tidspunkt t) => $"{Norsk.Dato(t.Start, "EEEE d. MMMM")} {Norsk.Klokke(t.Start)}–{Norsk.Klokke(t.Slutt)}";

    public static FrameworkElement Lenkeboks(Moteforslag f) => Ui.Kort(Ui.Stabel(8, Ui.T("Send lenken til dem som skal svare. De trenger ingen innlogging.", 14), new TextBlock { Text = f.Lenke, FontSize = 13, Foreground = Ui.P(Ui.Lenke), TextWrapping = TextWrapping.WrapWholeWords, IsTextSelectionEnabled = true },
        Ui.Flyt(Ui.Knapp("\uE8C8", "Kopier lenken", () => Ui.Kopier(f.Lenke, "Lenken er kopiert"), Knappestil.Blaa), Ui.Knapp("\uE715", "Lag e-post", () => Ui.Aapne(f.Epostutkast), hjelp: "Åpner et utkast i e-postprogrammet. Du sender selv"), Ui.Knapp("\uE8A7", "Åpne siden", () => Ui.Aapne(f.Lenke)))));

    private Grid Tabell(Moteforslag f)
    {
        var g = new Grid { HorizontalAlignment = HorizontalAlignment.Left };
        g.ColumnDefinitions.Add(new() { Width = new(190) });
        int rader = f.Svar.Count + 2 + (f.Aapen ? 1 : 0);
        for (int i = 0; i < rader; i++) g.RowDefinitions.Add(new() { Height = GridLength.Auto });
        void Sett(FrameworkElement e, int r, int k) { Grid.SetRow(e, r); Grid.SetColumn(e, k); g.Children.Add(e); }
        for (int r = 1; r < rader; r++) { var s = new Border { BorderBrush = Ui.P(Ui.Linje), BorderThickness = new(0, 1, 0, 0) }; Grid.SetColumnSpan(s, f.Tider.Count + 1); Sett(s, r, 0); }
        var beste = f.Beste;
        for (int n = 0; n < f.Tider.Count; n++)
        {
            var t = f.Tider[n];
            g.ColumnDefinitions.Add(new() { Width = new(128) });
            if (t.Id == (f.Avgjort ? f.ValgtTid : beste?.Id)) { var bak = new Border { Background = Ui.P(Ui.Gjennom(Groenn, 0.13)), CornerRadius = new(6) }; Grid.SetRowSpan(bak, rader); Sett(bak, 0, n + 1); }
            var topp = Ui.Stabel(0, Ui.T(Norsk.StorForst(Norsk.Dato(t.Start, "EEE d. MMM")), 14, fet: true), Ui.T($"{Norsk.Klokke(t.Start)}–{Norsk.Klokke(t.Slutt)}", 12, Ui.Dempet));
            foreach (var x in topp.Children.OfType<FrameworkElement>()) x.HorizontalAlignment = HorizontalAlignment.Center;
            topp.Margin = new(4, 8, 4, 8);
            Sett(topp, 0, n + 1);
            for (int r = 0; r < f.Svar.Count; r++)
            {
                var (tegn, farge) = Moteforslag.SvarPaa(f.Svar[r], t) switch { "ja" => ("Ja", Groenn), "kanskje" => ("Kanskje", Ui.Oransje), "nei" => ("Nei", Ui.Dempet), _ => ("–", Ui.Dempet) };
                var e = Ui.T(tegn, 13, farge); e.HorizontalAlignment = HorizontalAlignment.Center;
                Sett(e, r + 1, n + 1);
            }
            var sum = Ui.T(f.Tellingstekst(t), 12, fet: true); sum.HorizontalAlignment = HorizontalAlignment.Center; sum.Margin = new(0, 9, 0, 9);
            Sett(sum, f.Svar.Count + 1, n + 1);
            if (!f.Aapen) continue;
            var velg = Ui.Knapp(null, "Velg", () => Skall.Velg($"Møtet blir {Tidstekst(t)}. Ingenting er sendt ennå.", M.Forslag.Valg(f, t).Select(v => (v.Tekst, (Action)(() => _ = Ui.Kjor("Velg tiden", async () => { if (await M.Forslag.AvgjorAsync(f, t, v.Verdi) != null) Skall.Si("Møtet er laget"); }))))), t.Id == beste?.Id ? Knappestil.Blaa : Knappestil.Vanlig, navn: "Velg " + Tidstekst(t));
            velg.HorizontalAlignment = HorizontalAlignment.Center; velg.Margin = new(0, 8, 0, 10);
            velg.IsEnabled = !M.Forslag.Jobber;
            Sett(velg, rader - 1, n + 1);
        }
        for (int r = 0; r < f.Svar.Count; r++) { var t = Ui.T(f.Svar[r].Navn, 14); t.Margin = new(0, 8, 8, 8); Sett(t, r + 1, 0); }
        Sett(Ui.T("Til sammen", 12, Ui.Dempet), f.Svar.Count + 1, 0);
        return g;
    }
}
