namespace Almanakk.Core.Tests;

public class LayoutTests
{
    private static DateTimeOffset P(int d, int t = 0, int min = 0) => Tid.Paa(2027, 1, d, t, min);
    private static Hendelse H(string id, DateTimeOffset s, DateTimeOffset e, bool heldag = false) => new() { KalenderNokkel = "k", HendelseId = id, Tittel = id, Start = s, Slutt = e, HeleDagen = heldag };
    private static Func<DateTimeOffset, IReadOnlyList<Hendelse>> Dager(params Hendelse[] h)
    {
        var i = Kalenderlager.Indeks(h);
        return d => i.GetValueOrDefault(Tid.Lokal(d).Date) ?? [];
    }
    private static Ukerad Uke(Innstillinger inn, int linjer, params Hendelse[] h) => Ukerad.Lag(P(4), linjer, Dager(h), _ => Nattbaand.Jobbkalender, inn);

    [Fact]
    public void Overlapp_deler_bredden_og_ny_gruppe_begynner_paa_nytt()
    {
        var b = Timeblokk.Legg([H("a", P(5, 9), P(5, 11)), H("b", P(5, 10), P(5, 12)), H("c", P(5, 11), P(5, 12)), H("d", P(5, 13), P(5, 14))], P(5)).ToDictionary(x => x.Hendelse.HendelseId);
        Assert.Equal((0, 2), (b["a"].Kolonne, b["a"].Kolonner));
        Assert.Equal((1, 2), (b["b"].Kolonne, b["b"].Kolonner));
        Assert.Equal((0, 2), (b["c"].Kolonne, b["c"].Kolonner));
        Assert.Equal((0, 1), (b["d"].Kolonne, b["d"].Kolonner));
    }

    [Fact]
    public void Nattevakt_deles_mellom_dagene_i_timerutenettet()
    {
        var v = Timevisning.Lag(P(5), true, Dager(H("natt", P(5, 22), P(6, 6)), H("ferie", P(4), P(7), true)));
        var (foerste, andre) = (Assert.Single(v.Blokker[1]), Assert.Single(v.Blokker[2]));
        Assert.Equal((22, 24, false), (foerste.FraTime, foerste.TilTime, foerste.Fortsetter));
        Assert.Equal((0, 6, true), (andre.FraTime, andre.TilTime, andre.Fortsetter));
        var b = Assert.Single(v.Baand);
        Assert.Equal((0, 3, 1), ((int)b.X0, (int)b.X1, v.Baandlinjer));
    }

    [Fact]
    public void Heldags_har_eksklusiv_sluttdato()
    {
        var d = Dager(H("to dager", P(5), P(7), true));
        Assert.Single(d(P(5)));
        Assert.Single(d(P(6)));
        Assert.Empty(d(P(7)));
        Assert.Empty(Dager(H("kveld", P(5, 20), P(6)))(P(6)));   // slutter kl. 00:00
    }

    [Fact]
    public void Klikk_og_slipp_i_rutenettet()
    {
        Assert.Equal(P(5, 9, 30), Timeblokk.KlikketTid(9.9, P(5)));
        Assert.Equal(P(5, 23, 30), Timeblokk.KlikketTid(24, P(5)));
        Assert.Equal(P(5, 9, 45), Timeblokk.SluppetTid(9.7, P(5)));
    }

    [Fact]
    public void Nattvakt_midtstilles_over_midnatt_og_to_netter_deler_linje()
    {
        var u = Uke(new(), 5, H("n1", P(5, 22), P(6, 6)), H("n2", P(6, 22), P(7, 6)));
        Assert.All(u.Baand, b => { Assert.Equal(0, b.Linje); Assert.Equal(1, b.X1 - b.X0, 6); });
        Assert.InRange(u.Baand[0].X0, 1.5, 1.7);
        // Begynner etter midnatt: hører til natta før
        Assert.Equal(0.6, Assert.Single(Uke(new(), 5, H("tidlig", P(5, 0, 15), P(5, 7))).Baand).X0, 6);
    }

    [Fact]
    public void Vaktslutt_paa_mandag_folger_valget()
    {
        var vakt = H("natt fra søndag", P(3, 21), P(4, 5));
        Assert.Empty(Uke(new() { Vaktslutt = Vaktslutt.Skjult }, 5, vakt).Baand);
        var kort = Assert.Single(Uke(new() { Vaktslutt = Vaktslutt.Avkortet }, 5, vakt).Baand);
        Assert.True(kort.Slutten && kort.X0 == 0 && kort.X1 < 1);
        Assert.True(Assert.Single(Uke(new() { Vaktslutt = Vaktslutt.HeleTeksten }, 5, vakt).Baand).X1 > kort.X1);
        // Natt til neste mandag hører til søndagen i denne uka
        Assert.Equal(7, Assert.Single(Uke(new(), 5, H("neste", P(11, 0, 30), P(11, 7))).Baand).X1);
    }

    [Fact]
    public void Kort_dobbelttur()
    {
        var tur = H("tur", P(5, 14), P(6, 11));
        Assert.Equal(2 + Nattbaand.DobbeltturSlutt, Assert.Single(Uke(new() { KortDobbelttur = true }, 5, tur).Baand).X1);
        Assert.Equal(3, Assert.Single(Uke(new() { KortDobbelttur = false }, 5, tur).Baand).X1);
    }

    [Fact]
    public void Maaned_teller_det_det_ikke_er_plass_til()
    {
        var u = Uke(new(), 3, H("ferie", P(5), P(6), true), H("a", P(5, 8), P(5, 9)), H("b", P(5, 9), P(5, 10)), H("c", P(5, 10), P(5, 11)));
        var r = u.Dager[1];
        Assert.Equal((1, 1, "2 til"), (r.Reservert, r.Viste.Count, r.TilTekst));
        Assert.Null(u.Dager[0].TilTekst);
        Assert.Equal(P(1), Ukerad.SynligMaaned(Ukerad.ToppFor(P(15))));
        Assert.Equal("1. jan.", new Dagrute(P(1), [], 0, 0).Tekst(Tid.Paa(2026, 12, 1)));
    }

    [Fact]
    public void Baand_overlapper_aldri_paa_samme_linje()
    {
        var u = Uke(new(), 9, H("a", P(4), P(8), true), H("b", P(5), P(6), true), H("c", P(6), P(11), true), H("n", P(8, 22), P(9, 6)));
        foreach (var l in u.Baand.GroupBy(b => b.Linje))
            foreach (var (x, y) in l.OrderBy(b => b.X0).Zip(l.OrderBy(b => b.X0).Skip(1))) Assert.True(x.X1 <= y.X0 + 0.001);
    }

    [Fact]
    public void Lista_viser_tom_maaned_en_gang_og_tid_per_dag()
    {
        var dager = Listelogikk.Dager(P(5));
        Assert.Equal(1096, dager.Count);
        var rader = Listelogikk.Rader(dager, new HashSet<DateTimeOffset> { P(5) }, d => Tid.SammeDag(d, P(8)));
        Assert.Equal(2, rader.Count(r => Tid.SammeMaaned(r.Dag, P(5))));
        Assert.Equal("Ingen hendelser i februar", rader.Single(r => Tid.SammeMaaned(r.Dag, Tid.Paa(2027, 2, 1))).TomTekst);
        var v = H("vakt", P(5, 16), P(6, 0, 30));
        Assert.Equal("16:00–00:30", Listelogikk.Tidstekst(v, P(5)));
        Assert.Equal("til 00:30", Listelogikk.Tidstekst(v, P(6)));
        var lang = H("tur", P(5, 16), P(8, 12));
        Assert.Equal(["fra 16:00", "hele dagen", "til 12:00"], new[] { P(5), P(6), P(8) }.Select(d => Listelogikk.Tidstekst(lang, d)));
        Assert.Contains(Tid.Paa(2031, 5, 5), Listelogikk.Dager(P(5), Tid.Paa(2031, 5, 5)));
    }

    [Fact]
    public void Navigasjon_blar_og_gir_titler()
    {
        var inn = new Innstillingslager(Path.Combine(Oppsett.Mappe(), "i.json"));
        var n = new Navigasjon(inn, () => Oppsett.Naa) { Visning = Visning.Dag };
        Assert.Equal("Tirsdag 5. januar 2027", n.Tittel);
        n.Bla(1);
        Assert.Equal(P(6), n.Dato);
        n.Visning = Visning.Uke;
        Assert.Equal("Uke 1 · Januar 2027", n.Tittel, ignoreCase: true);
        n.Visning = Visning.Maaned;
        n.SynligMaaned = Tid.Paa(2027, 6, 1);
        n.Bla(1);
        Assert.Equal(("Juli 2027", 2), (n.Tittel, n.Hopp));
    }
}
