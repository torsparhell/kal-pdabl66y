namespace Gjoremal.Prove;

/// <summary>«--bilde selvtest fil»: prøver det testene for motoren ikke når, i den ekte skjermen. Svarene skrives til fil.txt.</summary>
internal static class Selvtest
{
    private static bool _trykket;
    public static List<string> Svar { get; } = new();

    public static void TrykketFoerVinduet() => _trykket = true;

    private static void Sjekk(string hva, bool ok)
    {
        Svar.Add((ok ? "OK    " : "FEIL  ") + hva);
        if (!ok) Environment.ExitCode = 1;
    }

    /// <summary>All tekst som synes nå.</summary>
    private static List<string> Synlig(DependencyObject rot)
    {
        var ut = new List<string>();
        void Les(DependencyObject e)
        {
            if (e is UIElement { Visibility: Visibility.Collapsed }) return;
            if (e is TextBlock t) ut.Add(string.Concat(t.Inlines.OfType<Microsoft.UI.Xaml.Documents.Run>().Select(r => r.Text)) is { Length: > 0 } s ? s : t.Text);
            for (int i = 0; i < VisualTreeHelper.GetChildrenCount(e); i++) Les(VisualTreeHelper.GetChild(e, i));
        }
        Les(rot);
        return ut;
    }

    public static async Task KjorAsync(Skall s)
    {
        Motor m = s.Motor;
        ITaleskjerm tale = s;
        bool Ser(string tekst) => Synlig(s).Any(t => t.Contains(tekst, StringComparison.Ordinal));
        Task Litt() => Task.Delay(350);

        Sjekk("Trykk før vinduet var klart, ble gjort etterpå", _trykket);

        // Hjemmeting i møte
        await m.TikkAsync();
        await Litt();
        Sjekk("I møte: hjemmetingene er lagt sammen", m.BorteNa && Ser("hjemmeting – du er borte nå") && !Ser("Støvsug stua"));
        m.VisHjemmeLikevel();
        await Litt();
        Sjekk("I møte: et trykk viser dem på samme sted", Ser("Støvsug stua") && s.Liste.Liste == "idag");

        // Valget følger raden
        s.Liste.VelgId("t-posten");
        Sjekk("Raden er valgt", tale.Valgt == "t-posten");
        m.LeggBort("t-posten", new IkkeNaaValg("uke", "En ukes tid", "2027-01-02", false));
        Sjekk("Lagt bort: raden er ikke lenger valgt etter tegning", await Etter(() => tale.Valgt == null));
        await s.SiAsync("stryk");
        Sjekk("«Stryk» treffer ikke den skjulte oppgaven", m.Finn("t-posten")!.Apen && Ser("Velg en oppgave først."));
        s.Liste.VelgId("t-utleier");
        s.Liste.Sok("tannlegen");
        await Litt();
        Sjekk("Søk som skjuler raden, tar bort valget", tale.Valgt == null);
        s.Liste.Sok("");
        await Litt();

        // Krysset mens appen lukkes
        int foer = m.Topp().Poeng;
        s.Kryss("t-utleier");
        Sjekk("Kryss: haken står, og appen er opptatt", m.Finn("t-utleier")!.Apen && s.ErOpptatt);
        s.LagreNaa();
        int etter = m.Topp().Poeng;
        Sjekk("Lukket med en gang: oppgaven er gjort", m.Finn("t-utleier")!.Gjort && etter > foer);
        await Litt();
        Sjekk("Krysset teller bare én gang", m.Topp().Poeng == etter);

        // Angre
        await Etter(() => m.Angre == null, 5000);
        await s.SiAsync("angre");
        Sjekk("«Angre» uten noe å angre sier fra", Ser("Det er ikke noe å angre."));
        m.Handle.KryssAv("a-Melk");
        await s.SiAsync("angre");
        Sjekk("«Angre» tar handlelista", m.Handle.Varer.Any(v => v.Id == "a-Melk"));
        s.AapneSortering();
        s.Oppe!.Tast(VirtualKey.Left, false, false, false, false);
        int stroket = m.Oppgaver.Count(t => t.Stroket);
        await s.SiAsync("angre");
        Sjekk("«Angre» i sorteringen går ett kort tilbake", m.Oppgaver.Count(t => t.Stroket) == stroket - 1);
        s.TilLista();

        // Tale med en oppgave åpen
        s.AapneOppgave("t-tannlege");
        await s.SiAsync("husk å ta med kvitteringen");
        await Litt();
        Sjekk("«Husk» sier hva som ble laget", Ser("Ny oppgave: «Ta med kvitteringen»") && s.Oppe?.OppgaveId == "t-tannlege");
        await s.SiAsync("angre");
        Sjekk("  og kan angres", m.Oppgaver.All(t => t.Tittel != "Ta med kvitteringen"));
        await s.SiAsync("handle tannkrem og såpe");
        await Litt();
        Sjekk("«Handle» sier hva som ble lagt på", Ser("Lagt på handlelista: Tannkrem og såpe"));
        await s.SiAsync("angre");
        Sjekk("  og kan angres", m.Handle.Varer.All(v => v.Navn != "Tannkrem"));
        await s.SiAsync("finn bestill");
        Sjekk("«Finn» sier at den søker", Ser("Søker etter «bestill»") && s.Oppe == null);
        await s.SiAsync("angre");
        Sjekk("  og angre går tilbake til oppgaven", s.Oppe?.OppgaveId == "t-tannlege");
        s.TilLista();

        // Avvist
        s.AapneNy();
        await Litt();
        ((FalskSupabase)Appvert.Supabase).AvviserNye = true;
        m.NyOppgave("Ringe legen");
        await Litt();
        Sjekk("Avvist oppgave står i feltet igjen", m.Valg.NyKladd == "Ringe legen" && Felt(s.Oppe!.Innhold) == "Ringe legen");
        Sjekk("  og i banneret", m.Feil?.Tekst.Contains("«Ringe legen»", StringComparison.Ordinal) == true);
        ((FalskSupabase)Appvert.Supabase).AvviserNye = false;
    }

    private static string? Felt(DependencyObject e)
    {
        if (e is TextBox t) return t.Text;
        for (int i = 0; i < VisualTreeHelper.GetChildrenCount(e); i++) if (Felt(VisualTreeHelper.GetChild(e, i)) is string s) return s;
        return null;
    }

    private static async Task<bool> Etter(Func<bool> sant, int ms = 1000)
    {
        for (int i = 0; i < ms / 50; i++) { if (sant()) return true; await Task.Delay(50); }
        return sant();
    }
}
