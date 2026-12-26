using static Budsjett.Core.Tests.Data;

namespace Budsjett.Core.Tests;

public class TallOgDatoTester
{
    [Theory]
    [InlineData("1 200,50", 120050)]
    [InlineData("1.500", 150000)]
    [InlineData("-30.000", -3000000)]
    [InlineData("1.234,56", 123456)]
    [InlineData("1,234.56", 123456)]
    [InlineData("12.5", 1250)]
    [InlineData("1 200 kr", 120000)]
    [InlineData("\u22125", -500)]
    [InlineData("1.500.000", 150000000)]
    [InlineData("1,500,000", 150000000)]
    [InlineData("0,1", 10)]
    [InlineData("1\u00a0200", 120000)]
    [InlineData("1\u202f200", 120000)]
    [InlineData("+500", 50000)]
    [InlineData("0,005", 1)]
    [InlineData("0,004", 0)]
    [InlineData("", null)]
    [InlineData("   ", null)]
    [InlineData("abc", null)]
    [InlineData("12-3", null)]
    [InlineData("1e5", null)]
    [InlineData("99999999999999999999999999999999", null)]
    public void TolkerBelop(string tekst, int? ore) => Assert.Equal(ore, Tolk.Belop(tekst));

    [Fact]
    public void PlussLeggerTilDetSomStar()
    {
        Assert.Equal(150000, Tolk.Belop("+500", 100000));
        Assert.Equal(50000, Tolk.Belop("500", 100000));
        Assert.Equal(-20000, Tolk.Belop("-200", 100000));
        Assert.Null(Tolk.Belop("+", 100000));
    }

    [Fact]
    public void TolkerRente() =>
        Assert.Equal(new decimal?[] { 5.125m, 5.125m, 0, null, null, null }, new[] { "5.125", "5,125 %", "0", "101", "-1", "x" }.Select(Tolk.Rente));

    [Theory]
    [InlineData(123450, "1 235 kr", "1 234,50 kr")]
    [InlineData(-123450, "-1 235 kr", "-1 234,50 kr")]
    [InlineData(123449, "1 234 kr", "1 234,49 kr")]
    [InlineData(0, "0 kr", "0,00 kr")]
    [InlineData(-30, "0 kr", "-0,30 kr")]
    [InlineData(-50, "-1 kr", "-0,50 kr")]
    [InlineData(100000000, "1 000 000 kr", "1 000 000,00 kr")]
    public void ViserBelopPaNorsk(long ore, string hel, string presis)
    {
        Assert.Equal(N(hel), Fmt.Belop(ore));
        Assert.Equal(N(presis), Fmt.Belop(ore, true));
        Assert.Equal(N(hel[..^3]), Fmt.Kolonne(ore));
    }

    [Fact]
    public void FeltetKanLesesTilbakeUtenAMisteOre()
    {
        foreach (var ore in new long[] { 0, 1, 99, 100, 123456, 100000050 })
        {
            Assert.Equal(ore, Tolk.Belop(Fmt.Felt(ore)));
            Assert.Equal(ore, Tolk.Belop(Fmt.Belop(ore, true)));
        }
        Assert.Equal("", Fmt.DelFelt(0));
        Assert.Equal("12", Fmt.DelFelt(-1200));
        Assert.Equal("12,50", Fmt.DelFelt(1250));
        Assert.Equal("5,125", Fmt.Rente(5.125m));
        Assert.Equal("22", Fmt.Rente(22.000m));
    }

    [Fact]
    public void ManedenFolgerNorskTid()
    {
        DateOnly M(string utc) => Dato.Maned(DateTimeOffset.Parse(utc, System.Globalization.CultureInfo.InvariantCulture));
        Assert.Equal(D("2026-12-01"), M("2026-12-31T22:59:00Z"));
        Assert.Equal(D("2027-01-01"), M("2026-12-31T23:00:00Z"));
        Assert.Equal(D("2026-07-01"), M("2026-06-30T22:00:00Z"));   // sommertid
        Assert.Equal(D("2026-12-01"), M("2027-01-01T10:00:00+13:00"));   // nyttårsmorgen i Auckland er kvelden før i Norge
    }

    [Fact]
    public void ManederTil()
    {
        Assert.Equal(7, Dato.ManederTil(D("2026-12-22"), D("2027-07-10")));
        Assert.Equal(5, Dato.ManederTil(D("2027-07-10"), D("2027-12-01")));
        Assert.Equal(1, Dato.ManederTil(D("2026-12-31"), D("2027-01-01")));
    }

    [Fact]
    public void Datotekster()
    {
        var naa = StyrtKlokke.Tid("2027-06-01 12:00");
        Assert.Equal("29. jan.", Fmt.KortDato("2027-01-29", naa));
        Assert.Equal("29. jan. 2028", Fmt.KortDato("2028-01-29", naa));
        Assert.Equal("31. des. 2026", Fmt.KortDato("2026-12-31", naa));
        Assert.Equal("tull", Fmt.KortDato("tull", naa));
        Assert.Equal("Januar 2027", Fmt.Maned(D("2027-01-01")));
        Assert.Equal("05:50", Fmt.Klokkeslett("2027-06-01T03:50:00.123Z", naa));
        Assert.Equal("for 5 minutter siden", Fmt.Siden("2027-06-01T09:55:00+00:00", naa));
        Assert.Equal("i går", Fmt.Siden("2027-05-31T08:00:00Z", naa));
        Assert.Null(Fmt.Siden(null, naa));
    }
}
