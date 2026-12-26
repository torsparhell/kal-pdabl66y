using Gjoreliste.Core;
using Gjoreliste.Core.Pausespill;
using Xunit;

namespace Gjoreliste.Core.Tests;

public class PausespillTests : Motortest
{
    private readonly Lokalt _lager;
    private readonly Random _r = new(7);

    public PausespillTests() => _lager = new Lokalt(Disk);

    private static Tallspill Brett(params int[] v) => new(v.Select((x, i) => new Tallbrikke(i, x, i / 4, i % 4)).Where(b => b.Verdi > 0).ToList(), 0, 0, 100, null, 0, false);
    private static int Paa(Tall2048 t, int rad, int kol) => t.Brikker.FirstOrDefault(b => b.Rad == rad && b.Kolonne == kol)?.Verdi ?? 0;

    [Fact]
    public void SlaarSammenEnGangPerTrekk()
    {
        var t = new Tall2048(Brett(2, 2, 2, 2, 4, 0, 4, 8), _r);
        Assert.True(t.Trekk(Retning.Venstre));
        Assert.Equal((4, 4), (Paa(t, 0, 0), Paa(t, 0, 1)));
        Assert.Equal((8, 8), (Paa(t, 1, 0), Paa(t, 1, 1)));
        Assert.Equal(16, t.Poeng);
        Assert.Equal(5, t.Brikker.Count); // fire og en ny
        t.AngreTrekk();
        Assert.Equal((0, 7), (t.Poeng, t.Brikker.Count));
        Assert.Equal(16, t.Beste);
    }

    [Fact]
    public void ToKantOgFerdig()
    {
        var t = new Tall2048(Brett(2, 4, 8, 16, 0, 0, 0, 0), _r);
        Assert.False(t.Trekk(Retning.Venstre));
        Assert.True(t.Trekk(Retning.Ned));
        Assert.Equal(2, Paa(t, 3, 0));
        Assert.True(new Tall2048(Brett(2, 4, 2, 4, 4, 2, 4, 2, 2, 4, 2, 4, 4, 2, 4, 2), _r).Ferdig);
        var mal = new Tall2048(Brett(1024, 1024), _r);
        mal.Trekk(Retning.Hoyre);
        Assert.True(mal.NaddMaal);
    }

    [Fact]
    public void SpillLagres()
    {
        var t = new Tall2048(_lager, _r);
        for (int i = 0; i < 6; i++) t.Trekk((Retning)(i % 4));
        Assert.Equal(t.Brikker, new Tall2048(new Lokalt(Disk)).Brikker);
        int n = t.Brikker.Count;
        t.Nytt();
        Assert.Equal(2, t.Brikker.Count);
        if (n > 2) t.AngreNytt();
        Assert.Equal(n, t.Brikker.Count);
        _lager.Sett("pausespill.2048", "tull");
        Assert.Equal(2, new Tall2048(_lager).Brikker.Count);
    }

    [Fact]
    public void ForsteTrykkErTrygt()
    {
        for (int i = 0; i < 200; i++)
        {
            var m = new Minesveiper(null, new Random(i));
            m.VeksleFlagg(80);
            m.Apne(80);
            Assert.False(m.Startet); // flagget starter ikke spillet
            m.Apne(i % 80);
            Assert.False(m.Tapt);
            Assert.Equal(0, m.Tall(i % 80));
        }
    }

    [Fact]
    public void VinneOgTape()
    {
        int[] miner = Enumerable.Range(0, 10).ToArray();
        var brett = new Minebrett(miner, Array.Empty<int>(), Array.Empty<int>(), false, true, 2);
        var m = new Minesveiper(brett);
        m.Apne(80);
        foreach (int i in Enumerable.Range(10, 71)) m.Apne(i);
        Assert.True(m.Vunnet);
        Assert.Equal(3, m.VunnetIRad);
        var tap = new Minesveiper(brett);
        Assert.False(tap.VisMine(0));
        tap.Apne(0);
        Assert.True(tap.Tapt && tap.VisMine(1));
        Assert.Equal(0, tap.VunnetIRad);
    }

    [Theory]
    [InlineData(0, 38)]
    [InlineData(1, 30)]
    public void SudokuHarEnLosning(int niva, int minst)
    {
        for (int i = 0; i < 5; i++)
        {
            Sudokubrett b = Sudoku.Lag(niva, new Random(i));
            Assert.InRange(b.Start.Count(v => v != 0), minst, minst + 8);
            Assert.Equal(1, Sudoku.AntallLosninger((int[])b.Start.Clone(), 2));
            for (int j = 0; j < 81; j++)
            {
                int[] k = (int[])b.Losning.Clone();
                k[j] = 0;
                Assert.True(Sudoku.Lovlig(k, j, b.Losning[j]));
            }
        }
    }

    [Fact]
    public async Task SudokuNotaterOgKollisjon()
    {
        var s = new Sudoku(_lager, _r);
        Assert.True(s.Tomt);
        await s.LagAsync(0);
        int a = Enumerable.Range(0, 81).First(i => !s.ErFast(i)), b = Enumerable.Range(0, 81).First(i => i != a && !s.ErFast(i) && Sudoku.Sammen(a, i));
        s.Notatmodus = true;
        s.Sett(b, 5);
        s.Sett(b, 3);
        Assert.Equal(new[] { 3, 5 }, s.Notater(b));
        s.Notatmodus = false;
        s.Sett(a, 5);
        Assert.Equal(new[] { 3 }, s.Notater(b)); // strøket av seg selv
        s.Sett(b, 5);
        Assert.True(s.Kolliderer(a) && s.Kolliderer(b));
        s.Sett(b, 0);
        Assert.Equal(0, s.Tall(b));
        s.LeggTilTid(75);
        Assert.Equal("1:15", new Sudoku(new Lokalt(Disk)).TidTekst);
        await s.LagAsync(1);
        Assert.True(s.KanAngreNytt);
        s.AngreNytt();
        Assert.Equal(5, s.Tall(a));
    }

    [Fact]
    public void BrikkerOrdOgPoeng()
    {
        Bokstavbrikke[] h = "huskxyz".Select((c, i) => new Bokstavbrikke(i, c.ToString())).ToArray();
        var b = new Bokstavbrikker(new Brikkespill(new[] { "a", "b", "c", "d" }, h, Array.Empty<Bokstavbrikke>(), 0, 1, 100, 0, Array.Empty<string>()));
        foreach (string s in new[] { "h", "u", "s" }) b.Skriv(s);
        Assert.True(b.Legg());
        Assert.Equal(3 + 4 + 1, b.Poeng);
        Assert.Equal("HUS ga 8 poeng", b.Beskjed);
        Assert.Equal((7, 2), (b.Hylle.Count, b.Runde));
        b.Skriv("k");
        b.Skriv("x");
        Assert.False(b.Legg());
        Assert.Contains("«KX»", b.Beskjed);
        b.ByttAlle();
        Assert.Equal(3, b.Runde);
        b.AngreNytt();
        Assert.Equal(2, b.Runde);
        Assert.Equal(51 + 6, Bokstavbrikker.PoengFor("nnnnnnn".Select((c, i) => new Bokstavbrikke(i, "n")).ToArray()));
    }

    [Theory]
    [InlineData("kaker", "kakao", "RRRII")]
    [InlineData("alala", "banal", "AAAII")]
    [InlineData("hallo", "hallo", "RRRRR")]
    public void OrdetsFarger(string gjett, string svar, string farger) =>
        Assert.Equal(farger, string.Concat(Ordet.Vurder(gjett, svar).Select(f => f switch { Bokstavfarge.Riktig => 'R', Bokstavfarge.AnnetSted => 'A', Bokstavfarge.Ikke => 'I', _ => '?' })));

    [Fact]
    public void DagensOrdErFastOgKommerIkkeToGanger()
    {
        var dag = new DateOnly(2026, 1, 1);
        string[] ord = Enumerable.Range(0, Ordlister.Svar.Count).Select(i => Ordet.DagensOrd(dag.AddDays(i))).ToArray();
        Assert.Equal(ord.Length, ord.Distinct().Count());
        Assert.Equal(ord[0], Ordet.DagensOrd(dag.AddDays(ord.Length)));
        // SplitMix64 med frø 0 + 0x9E37…: de offentlige kontrolltallene for algoritmen
        ulong s = 0;
        Assert.Equal(0xE220A8397B1DCDAFUL, Ordet.Neste(ref s));
        Assert.Equal(0x6E789E6AA1B965F4UL, Ordet.Neste(ref s));
    }

    [Fact]
    public void GjettOgNyDag()
    {
        var tid = new Tid(Klokke);
        var o = new Ordet(tid, _lager, _r);
        foreach (char c in "zzz") o.Skriv(c);
        Assert.False(o.Gjett());
        Assert.StartsWith("For kort", o.Beskjed);
        foreach (char c in "zz") o.Skriv(c);
        Assert.False(o.Gjett());
        for (int i = 0; i < 5; i++) o.TaBort();
        string svar = Ordet.DagensOrd(new DateOnly(2026, 12, 28));
        foreach (char c in svar.ToUpperInvariant()) o.Skriv(c);
        Assert.True(o.Gjett());
        Assert.True(o.Vunnet);
        Assert.Equal(svar, o.Svar);
        Klokke.Frem(86400);
        var ny = new Ordet(tid, new Lokalt(Disk), _r);
        Assert.True(ny.ErDagens);
        Assert.Empty(ny.Gjetninger);
        Assert.Equal(1, ny.VunnetPaaRad);
    }

    [Fact]
    public void Ordlistene()
    {
        Assert.InRange(Ordlister.Svar.Count, 800, 900);
        Assert.All(Ordlister.Svar, o => Assert.True(Ordlister.Gjett.Contains(o) && o.Length == 5));
        Assert.True(Ordlister.Ordbok.Count > 50_000);
        Assert.True(Ordlister.Ordbok.Contains("øl"));
    }
}
