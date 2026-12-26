namespace Almanakk.Core.Tests;

public class TidTests
{
    private static DateTimeOffset P(int m, int d, int t = 0, int min = 0, int aar = 2027) => Tid.Paa(aar, m, d, t, min);

    [Fact]
    public void Sommertid_dager_og_klokkeslett_folger_veggklokka()
    {
        // 28. mars 2027 har 23 timer, 31. oktober har 25
        Assert.Equal(23, (P(3, 29) - P(3, 28)).TotalHours);
        Assert.Equal(25, (P(11, 1) - P(10, 31)).TotalHours);
        Assert.Equal(P(3, 28, 9), Tid.LeggTilDager(P(3, 27, 9), 1));
        Assert.Equal(P(11, 1, 9), Tid.LeggTilDager(P(10, 31, 9), 1));
        Assert.Equal(1, Tid.DagerMellom(P(3, 28), P(3, 29)));
        Assert.Equal(12, Tid.Klokketimer(P(3, 28, 12), P(3, 28)));
        Assert.Equal(P(3, 28, 12, 30), Tid.Klokkeslett(12 * 60 + 30, P(3, 28)));
    }

    [Fact]
    public void Klokkeslett_som_ikke_finnes_flyttes_fram() => Assert.Equal(P(3, 28, 3, 30), P(3, 28, 2, 30));

    [Fact]
    public void Uker_og_maaneder()
    {
        Assert.Equal(P(1, 4), Tid.Mandag(P(1, 10, 23)));
        Assert.Equal(53, Tid.Ukenummer(P(1, 1)));
        Assert.Equal(1, Tid.Ukenummer(P(1, 4)));
        Assert.Equal(P(2, 28), Tid.LeggTilMaaneder(P(1, 31), 1));
    }

    [Fact]
    public void Norske_datoer()
    {
        Assert.Equal("fredag 8. januar kl. 09:05", Norsk.Dato(P(1, 8, 9, 5), "EEEE d. MMMM 'kl.' HH:mm"));
        Assert.Equal("fre. 8. jan.", Norsk.Dato(P(1, 8), "EEE d. MMM"));
        Assert.Equal("1 dag", Norsk.Antall(1, "dag", "dager"));
        Assert.Equal("øl og ape", Norsk.Foldet("Øl og Àpe"));
    }

    [Fact]
    public void Serie_flyttes_i_dager_og_klokkeslett_over_sommertid()
    {
        // Serien startet i januar (vintertid). En forekomst i april flyttes fra kl. 9 til kl. 10: serien skal også til kl. 10
        Assert.Equal(P(1, 5, 10), Kalenderlager.FlyttSerie(P(1, 5, 9), P(4, 6, 9), P(4, 6, 10)));
        Assert.Equal(P(1, 6, 9), Kalenderlager.FlyttSerie(P(1, 5, 9), P(3, 27, 9), P(3, 28, 9)));
    }
}
