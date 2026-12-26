namespace Almanakk.Core.Tests;

public class TolkTests
{
    private static Hurtigtolk.Resultat T(string s, DateTimeOffset? dag = null) => Hurtigtolk.Tolk(s, Oppsett.Naa, dag);
    private static DateTimeOffset P(int m, int d, int t = 0, int min = 0) => Tid.Paa(2027, m, d, t, min);

    private static void Er(Hurtigtolk.Resultat r, string tittel, DateTimeOffset start, DateTimeOffset slutt, bool heldag = false, string sted = "", string? kalender = null)
    {
        Assert.Equal(tittel, r.Tittel);
        Assert.Equal(start, r.Start);
        Assert.Equal(slutt, r.Slutt);
        Assert.Equal(heldag, r.HeleDagen);
        Assert.Equal(sted, r.Sted);
        Assert.Equal(kalender, r.Kalenderhint);
    }

    [Fact] public void Styremote() => Er(T("Styremøte fredag kl 18–20 på Folkets hus /jobb"), "Styremøte", P(1, 8, 18), P(1, 8, 20), sted: "Folkets hus", kalender: "jobb");
    [Fact] public void Lunsj_med_varighet() => Er(T("Lunsj med Per i morgen 12:30 i 1 time"), "Lunsj med Per", P(1, 6, 12, 30), P(1, 6, 13, 30));
    [Fact] public void Halv_ett_er_halv_ett_paa_dagen() => Er(T("Lunsj med Per i morgen halv ett"), "Lunsj med Per", P(1, 6, 12, 30), P(1, 6, 13, 30));
    [Fact] public void Kvart_over_og_kvart_paa() { Assert.Equal(P(1, 6, 14, 15), T("Tannlege i morgen kvart over to").Start); Assert.Equal(P(1, 6, 13, 45), T("Tannlege i morgen klokka kvart på to").Start); }
    [Fact] public void Klokka_tolv_med_bokstaver() => Er(T("Lunsj i morgen klokka tolv"), "Lunsj", P(1, 6, 12), P(1, 6, 13));
    [Fact] public void Muntlig_tidsrom() => Er(T("Møte fredag halv ett til to"), "Møte", P(1, 8, 12, 30), P(1, 8, 14));
    [Fact] public void Halv_ni_i_kveld() => Assert.Equal(P(1, 5, 20, 30), T("Kino halv ni i kveld").Start);
    [Fact] public void Halv_pris_er_ikke_klokka() => Assert.False(T("Klær til halv pris").FantTid);
    [Fact] public void Natt_over_midnatt() => Er(T("Natt 22–06"), "Natt", P(1, 5, 22), P(1, 6, 6));
    [Fact] public void Ferie_er_heldags_til_og_med() => Er(T("Ferie 3.7–17.7"), "Ferie", P(7, 3), P(7, 17), heldag: true);
    [Fact] public void Kino_i_kveld() => Er(T("Kino i kveld"), "Kino", P(1, 5, 19), P(1, 5, 20));
    [Fact] public void Klokkeslett_som_har_vaert_er_i_morgen() => Er(T("Løpetur kl 8"), "Løpetur", P(1, 6, 8), P(1, 6, 9));
    [Fact] public void Dato_med_maaned() => Er(T("Tannlege 12. mars kl 9"), "Tannlege", P(3, 12, 9), P(3, 12, 10));
    [Fact] public void Uten_tid_bruker_dagen_som_vises() => Er(T("Handle", P(1, 20)), "Handle", P(1, 20), P(1, 20), heldag: true);
    [Fact] public void Vanlig_tekst_gir_ingen_tid() => Assert.False(T("Ring Per").FantTid);

    [Theory]
    [InlineData("")] [InlineData("/")] [InlineData("kl 99")] [InlineData("32.13")] [InlineData("99999999999:99")] [InlineData("–––")]
    public void Rare_tekster_krasjer_ikke(string s) => T(s);

    [Fact]
    public void Tittelen_fyller_ut_skjemaet_og_tar_det_tilbake()
    {
        var u = Utkast.Paa(P(1, 6));
        var t = new TittelTolkning(u with { });
        u.Tittel = "Styremøte fredag kl 18–20 på Folkets hus";
        t.Oppdater(u, [], Oppsett.Naa);
        Assert.Equal((P(1, 8, 18), P(1, 8, 20), "Folkets hus"), (u.Start, u.Slutt, u.Sted));
        Assert.Equal("Styremøte", t.FerdigTittel(u.Tittel));
        u.Tittel = "Styremøte";
        t.Oppdater(u, [], Oppsett.Naa);
        Assert.Equal((P(1, 6, 9), P(1, 6, 10), ""), (u.Start, u.Slutt, u.Sted));
    }

    [Fact]
    public void Feil_ukedag_gir_advarsel()
    {
        var a = Assert.Single(Datosjekk.Finn("Møte fredag 7. januar", Oppsett.Naa, Oppsett.Naa));
        Assert.Contains("torsdag", a.Advarsel);
        Assert.Empty(Datosjekk.Finn("Møte torsdag 7. januar", Oppsett.Naa, Oppsett.Naa));
    }

    [Fact]
    public void Regel_leses_og_skrives_uten_aa_miste_ukjente_deler()
    {
        var r = Regel.Les("RRULE:FREQ=MONTHLY;BYDAY=2TU;BYSETPOS=1;WKST=MO;UNTIL=20270601T215959Z")!;
        Assert.Equal("RRULE:FREQ=MONTHLY;BYDAY=2TU;BYSETPOS=1;WKST=MO;UNTIL=20270601T215959Z", r.Skriv(false));
        Assert.Null(Regel.Les("RRULE:FREQ=HOURLY"));
        Assert.Null(Regel.Les("tull"));
        Assert.Equal("Annenhver uke (man, ons), 1 gang", Regel.Les("FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE;COUNT=1")!.Beskrivelse);
        Assert.Equal("Hvert år", Regel.Les("FREQ=YEARLY")!.Beskrivelse);
        Assert.Equal("RRULE:FREQ=DAILY;UNTIL=20270110", (new Regel { Til = P(1, 10) }).Skriv(true));
    }

    [Fact]
    public void Regel_flyttes_med_ukedagen()
    {
        Assert.Equal(["TU", "TH"], Regel.Les("FREQ=WEEKLY;BYDAY=MO,WE")!.Flyttet(P(1, 4), P(1, 5)).Dager);
        Assert.Equal(["2WE"], Regel.Les("FREQ=MONTHLY;BYDAY=2TU")!.Flyttet(P(1, 12), P(1, 13)).Dager);
    }

    [Fact]
    public void Lenker()
    {
        var f = Assert.IsType<Kalenderlenke.Forslag>(Kalenderlenke.Les("almanakk://forslag?dato=2027-01-08&kl=14:30&tittel=Ring%20legen&id=abc")).Verdi;
        Assert.Equal((P(1, 8, 14, 30), false, "Ring legen", "gjoreliste://task/abc"), (f.Start, f.HeleDagen, f.Tittel, f.Lenke));
        Assert.True(Assert.IsType<Kalenderlenke.Forslag>(Kalenderlenke.Les("almanakk://forslag?dato=2027-01-08")).Verdi.HeleDagen);
        Assert.Null(Kalenderlenke.Les("almanakk://forslag?dato=1890-01-08"));
        Assert.Null(Kalenderlenke.Les("https://example.com"));
        Assert.Null(Kalenderlenke.Les("almanakk://forslag?dato=2027-01-08&kl=77:00"));
        Assert.IsType<Kalenderlenke.Ny>(Kalenderlenke.Les("almanakk://new"));
        Assert.Equal("a|b", Assert.IsType<Kalenderlenke.TilHendelse>(Kalenderlenke.Les("almanakk://event?id=a%7Cb&dato=1799000000")).Id);
    }
}
