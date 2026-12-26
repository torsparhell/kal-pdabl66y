namespace Almanakk.Core.Tests;

/// <summary>Det Tor sier, og hva det blir. Nå er tirsdag 5. januar 2027 kl. 15.</summary>
public class TaleTests
{
    private static DateTimeOffset P(int m, int d, int t = 0, int min = 0) => Tid.Paa(2027, m, d, t, min);
    private static Hurtigtolk.Resultat T(string s, bool tale = true) => Hurtigtolk.Tolk(s, P(1, 5, 15), P(1, 5), tale);
    private static string Tekst(Hurtigtolk.Resultat r) => r.HeleDagen ? Norsk.Dato(r.Start, "d.M") : Norsk.Dato(r.Start, "d.M HH:mm") + "-" + Norsk.Klokke(r.Slutt);

    [Theory]
    // Setningene fra gjennomgangen
    [InlineData("Middag klokka åtte i kveld", "Middag", "5.1 20:00-21:00")]
    [InlineData("Middag i kveld klokka åtte", "Middag", "5.1 20:00-21:00")]
    [InlineData("Kino kl 8 i kveld", "Kino", "5.1 20:00-21:00")]
    [InlineData("Møte i morgen klokka to", "Møte", "6.1 14:00-15:00")]
    [InlineData("Lunsj i morgen klokka ett", "Lunsj", "6.1 13:00-14:00")]
    [InlineData("Møte i morgen klokka tre om ettermiddagen", "Møte", "6.1 15:00-16:00")]
    [InlineData("Møte i morgen fra ett til halv tre", "Møte", "6.1 13:00-14:30")]
    [InlineData("Møte i morgen fra to til fire", "Møte", "6.1 14:00-16:00")]
    [InlineData("Kino i kveld halv åtte til ti", "Kino", "5.1 19:30-22:00")]
    [InlineData("Møte i morgen kvart på tre til kvart over fire", "Møte", "6.1 14:45-16:15")]
    [InlineData("Tannlege i morgen klokka halv fire", "Tannlege", "6.1 15:30-16:30")]
    [InlineData("Møte i morgen klokka ti over to", "Møte", "6.1 14:10-15:10")]
    [InlineData("Møte i morgen fem på halv tre", "Møte", "6.1 14:25-15:25")]
    [InlineData("Møte i morgen klokka fjorten", "Møte", "6.1 14:00-15:00")]
    [InlineData("Møte i morgen klokka fjorten tretti", "Møte", "6.1 14:30-15:30")]
    [InlineData("Møte fredag to til fire", "Møte", "8.1 14:00-16:00")]
    [InlineData("Kjøp to billetter i morgen", "Kjøp to billetter", "6.1")]
    [InlineData("Møte i morgen halv tre i to timer", "Møte", "6.1 14:30-16:30")]
    [InlineData("Møte i morgen halv tre i en time", "Møte", "6.1 14:30-15:30")]
    [InlineData("Ring mamma i ettermiddag klokka fem", "Ring mamma", "5.1 17:00-18:00")]
    [InlineData("Middag onsdag kveld klokka åtte", "Middag", "6.1 20:00-21:00")]
    [InlineData("Møte 3. februar halv to", "Møte", "3.2 13:30-14:30")]
    [InlineData("Møte den femtende januar", "Møte", "15.1")]
    // Egne varianter
    [InlineData("møte i morgen klokka 2", "Møte", "6.1 14:00-15:00")]
    [InlineData("Møte i morgen kl. 14.30.", "Møte", "6.1 14:30-15:30")]
    [InlineData("Møte i morgen, klokka to.", "Møte", "6.1 14:00-15:00")]
    [InlineData("Møte i morgen kl. 2 til 4", "Møte", "6.1 14:00-16:00")]
    [InlineData("Møte i morgen 13-15", "Møte", "6.1 13:00-15:00")]
    [InlineData("Møte i morgen mellom to og fire", "Møte", "6.1 14:00-16:00")]
    [InlineData("Møte i morgen mellom 12 og 14", "Møte", "6.1 12:00-14:00")]
    [InlineData("Jobb i morgen fra åtte til seksten", "Jobb", "6.1 08:00-16:00")]
    [InlineData("Frokost i morgen tidlig klokka sju", "Frokost", "6.1 07:00-08:00")]
    [InlineData("Løpetur lørdag morgen klokka halv åtte", "Løpetur", "9.1 07:30-08:30")]
    [InlineData("Tannlege torsdag formiddag klokka ni", "Tannlege", "7.1 09:00-10:00")]
    [InlineData("Tannlege i morgen klokka ni om morgenen", "Tannlege", "6.1 09:00-10:00")]
    [InlineData("Konsert på lørdag klokka halv ni på kvelden", "Konsert", "9.1 20:30-21:30")]
    [InlineData("Konsert på lørdag klokka åtte til ett på kvelden", "Konsert", "9.1 20:00-01:00")]
    [InlineData("Fest fredag kveld klokka ni", "Fest", "8.1 21:00-22:00")]
    [InlineData("Kino fredag kveld", "Kino", "8.1 19:00-20:00")]
    [InlineData("Kino i kveld", "Kino", "5.1 19:00-20:00")]
    [InlineData("Lunsj i morgen klokka tolv", "Lunsj", "6.1 12:00-13:00")]
    [InlineData("Lunsj i morgen halv tolv", "Lunsj", "6.1 11:30-12:30")]
    [InlineData("Lunsj i morgen klokka elleve i en halvtime", "Lunsj", "6.1 11:00-11:30")]
    [InlineData("Lunsj i morgen klokka elleve i tre kvarter", "Lunsj", "6.1 11:00-11:45")]
    [InlineData("Trening i morgen klokka fem i halvannen time", "Trening", "6.1 17:00-18:30")]
    [InlineData("Trening i morgen klokka fem i en og en halv time", "Trening", "6.1 17:00-18:30")]
    [InlineData("Trening i morgen klokka fem i førtifem minutter", "Trening", "6.1 17:00-17:45")]
    [InlineData("Møte tjueandre februar klokka tretten", "Møte", "22.2 13:00-14:00")]
    [InlineData("Møte den tredje i andre klokka ti", "Møte", "3.2 10:00-11:00")]
    [InlineData("Møte 12. mars klokka tjue på tre", "Møte", "12.3 14:40-15:40")]
    [InlineData("Møte i overmorgen fjorten tretti", "Møte", "7.1 14:30-15:30")]
    [InlineData("Møte i morgen femten", "Møte", "6.1 15:00-16:00")]
    [InlineData("Ta ut kjøttet om to timer", "Ta ut kjøttet", "5.1 17:00-18:00")]
    [InlineData("Ta ut kaka om en halvtime", "Ta ut kaka", "5.1 15:30-16:30")]
    [InlineData("Klipp om tre uker klokka ti", "Klipp", "26.1 10:00-11:00")]
    [InlineData("Flytoget i natt klokka to", "Flytoget", "6.1 02:00-03:00")]
    [InlineData("Lunsj med Ola i dag klokka fire", "Lunsj med Ola", "5.1 16:00-17:00")]
    [InlineData("Bestill en time i morgen klokka elleve", "Bestill en time", "6.1 11:00-12:00")]
    public void Sikkert(string sagt, string tittel, string naar)
    {
        var r = T(sagt);
        Assert.Equal((tittel, naar, null), (r.Tittel, Tekst(r), r.Usikker));
        Assert.True(r.FantTid);
    }

    [Theory]
    [InlineData("Lunsj halv ett i dag", "5.1 12:30-13:30")]          // har vært
    [InlineData("Fest halv ett i kveld", "6.1 00:30-01:30")]
    [InlineData("Trening halv sju i morgen", "6.1 18:30-19:30")]
    [InlineData("Frokost halv åtte i morgen", "6.1 07:30-08:30")]
    [InlineData("Middag på lørdag klokka sju", "9.1 07:00-08:00")]
    [InlineData("Middag på lørdag klokka 7", "9.1 07:00-08:00")]
    [InlineData("Tur neste fredag", "8.1")]
    [InlineData("Møte klokka to", "6.1 14:00-15:00")]                  // har vært i dag
    [InlineData("Ring mamma i ettermiddag", "5.1")]
    [InlineData("Møte fredag 7. januar klokka to", "7.1 14:00-15:00")] // det er en torsdag
    [InlineData("Møte 4. januar klokka to", null)]
    [InlineData("Møte i morgen klokka to eller tre", null)]
    [InlineData("Møte fredag lørdag klokka to", null)]
    [InlineData("Møte neste uke", null)]
    [InlineData("Middag i morgen med Ola sju", null)]
    [InlineData("Bading i formiddag klokka to i morgen", null)]
    public void Usikkert(string sagt, string? naar)
    {
        var r = T(sagt);
        Assert.NotNull(r.Usikker);
        Assert.DoesNotContain("…", r.Usikker);
        if (naar != null) Assert.Equal(naar, Tekst(r));
    }

    /// <summary>Hurtigfeltet følger Mac for sifre uten tidsord, og aldri usikkert: Tor ser forhåndsvisningen.</summary>
    [Theory]
    [InlineData("Møte i morgen kl 2", "Møte", "6.1 02:00-03:00")]
    [InlineData("Møte i morgen 8-10", "Møte", "6.1 08:00-10:00")]
    [InlineData("Natt 22–06", "Natt", "5.1 22:00-06:00")]
    [InlineData("Kino kl 8 i kveld", "Kino", "5.1 20:00-21:00")]
    [InlineData("Kino fredag kveld 8-10", "Kino", "8.1 20:00-22:00")]
    [InlineData("Møte i morgen kl 3 om ettermiddagen", "Møte", "6.1 15:00-16:00")]
    [InlineData("Møte i morgen klokka to", "Møte", "6.1 14:00-15:00")]
    [InlineData("Styremøte fredag kl 18–20", "Styremøte", "8.1 18:00-20:00")]
    [InlineData("God morgen Norge", "God morgen Norge", "5.1")]
    public void Skrevet(string tekst, string tittel, string naar)
    {
        var r = T(tekst, tale: false);
        Assert.Equal((tittel, naar, null), (r.Tittel, Tekst(r), r.Usikker));
    }
}

public class FeltTests
{
    [Theory]
    [InlineData("930", 9, 30)] [InlineData("9.30", 9, 30)] [InlineData(" 09:30 ", 9, 30)] [InlineData("9", 9, 0)] [InlineData("23,59", 23, 59)] [InlineData("0000", 0, 0)]
    public void Klokka(string t, int h, int m) => Assert.Equal((h, m), Klokkefelt.Tolk(t));
    [Theory]
    [InlineData("25")] [InlineData("9:75")] [InlineData("ni")] [InlineData("")] [InlineData("12345")] [InlineData(null)]
    public void Ikke_klokke(string? t) => Assert.Null(Klokkefelt.Tolk(t));

    [Fact]
    public void Kalenderfil_med_mer_enn_en_hendelse_sier_fra()
    {
        const string En = "BEGIN:VEVENT\r\nSUMMARY:A\r\nDTSTART:20270105T100000Z\r\nEND:VEVENT\r\n", Serie = "BEGIN:VEVENT\r\nSUMMARY:A\r\nDTSTART:20270105T100000Z\r\nRRULE:FREQ=DAILY\r\nEND:VEVENT\r\n";
        Assert.Null(Kalenderfil.Merknad(En));
        Assert.StartsWith("Fila har 2 hendelser. Bare den første", Kalenderfil.Merknad(En + Serie));
        Assert.StartsWith("Hendelsen gjentas", Kalenderfil.Merknad(Serie));
        Assert.Contains("og den første gjentas", Kalenderfil.Merknad(Serie + En));
    }

    /// <summary>Er banneret lukket og feilen kommer igjen, skal skjermen få vite det.</summary>
    [Fact]
    public void Samme_feil_igjen_sier_fra()
    {
        var m = new Meldinger();
        int n = 0;
        m.Endret += () => n++;
        m.Feil = new("Google svarte ikke.", "Google Kalender", "HTTP 500");
        m.Feil = new("Google svarte ikke.", "Google Kalender", "HTTP 500");
        Assert.Equal(2, n);
    }
}
