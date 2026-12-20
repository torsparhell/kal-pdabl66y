using Xunit;

namespace Brev.Core.Tests;

public class ForhandsvisningTests
{
    [Theory]
    // Markdown fra Hypersys (Tor 13.12.2026): bildet bort, lenketeksten beholdes
    [InlineData("![logo](https://sv.hypersys.no/files/logo.png) --- | | | # --- Hei, alle", "Hei, alle")]
    [InlineData("Les [saken her](https://eksempel.no/a/b?c=d) i dag", "Les saken her i dag")]
    [InlineData("![logo]( RGB_Logo farge.png) Velkommen", "Velkommen")]
    // Kuttet av før lenka slutter
    [InlineData("Hei! ![bilde](https://eksempel.no/veldig/lang/sti", "Hei!")]
    // Nakne lenker og lenker i vinkler
    [InlineData("<https://www.fiken.no/> Ny faktura fra Fiken", "Ny faktura fra Fiken")]
    [InlineData("Se https://eksempel.no/x?y=1&z=2 for mer", "Se for mer")]
    [InlineData("Besøk www.eksempel.no i dag", "Besøk i dag")]
    [InlineData("[image: Logo] Hei", "Hei")]
    // href-rester fra Make (15.12.2026)
    [InlineData("Make ( href=\"https://www.make.com/x\" ) Webversjon ( href=\" )", "Make Webversjon")]
    // HTML-tegn og usynlige fylltegn (Booking.com)
    [InlineData("&zwnj; &zwnj; &nbsp; Bestillingen din", "Bestillingen din")]
    [InlineData("Bl&aring;b&aelig;r &amp; s&oslash;tt", "Blåbær & søtt")]
    [InlineData("&amp;zwnj;Hei", "Hei")]
    [InlineData("&#8203;&#x200B;Hei", "Hei")]
    [InlineData("​‌­Hei der", "Hei der")]
    // Mellomrom og linjeskift samles
    [InlineData("Hei\r\n\r\n   der\t!", "Hei der !")]
    // Nyhetsbrev-støy først
    [InlineData("Har du problemer med å se denne e-posten? Vis i nettleseren. Ukas nyheter", "Ukas nyheter")]
    [InlineData("View this email in your browser Weekly digest", "Weekly digest")]
    // Sitat først på linja bort, men vanlige tegn i teksten blir stående
    [InlineData("> Hei\n> > der", "Hei der")]
    [InlineData("Pris < 100 og > 50", "Pris < 100 og > 50")]
    [InlineData("", "")]
    public void Rens_gir_ren_tekst(string inn, string ventet)
    {
        Assert.Equal(ventet, Forhandsvisning.Rens(inn));
    }

    [Fact]
    public void Rens_takler_null()
    {
        Assert.Equal("", Forhandsvisning.Rens(null));
        Assert.Equal("", Forhandsvisning.Lag(null, null));
    }

    [Fact]
    public void Html_uten_style_script_og_head()
    {
        const string html = "<html><head><title>Tittel</title><style>body{color:red}</style></head>"
            + "<body><script>var x = 1;</script><p>Hei&nbsp;Tor,</p><p>Møtet er <b>flyttet</b>.</p></body></html>";
        Assert.Equal("Hei Tor, Møtet er flyttet .", Forhandsvisning.Lag(null, html));
    }

    [Fact]
    public void Tekstdelen_brukes_foran_html()
    {
        Assert.Equal("Fra teksten", Forhandsvisning.Lag("Fra teksten", "<p>Fra HTML</p>"));
        Assert.Equal("Fra HTML", Forhandsvisning.Lag("   ", "<p>Fra HTML</p>"));
    }

    [Fact]
    public void Kuttet_stilark_blir_borte()
    {
        Assert.Equal("Hei", Forhandsvisning.Rens("<style>.a{color:red} p{margin:0}"+ " </style> Hei"));
        Assert.Equal("Hei", Forhandsvisning.Rens(".knapp { color: #fff; } td { padding: 0 } Hei"));
    }

    [Fact]
    public void Lang_tekst_kuttes_ved_ordskille_uten_ellipse()
    {
        var lang = string.Join(' ', Enumerable.Repeat("ordet", 100));
        var ut = Forhandsvisning.Rens(lang);
        Assert.True(ut.Length <= Forhandsvisning.MaksLengde);
        Assert.EndsWith("ordet", ut);
        Assert.DoesNotContain("…", ut);
    }

    [Fact]
    public void Vanlig_tekst_er_uendret()
    {
        Assert.Equal("Hei Tor, kan vi ta møtet torsdag kl. 10? Hilsen Eirik",
            Forhandsvisning.Rens("Hei Tor, kan vi ta møtet torsdag kl. 10? Hilsen Eirik"));
    }
}
