using System.Collections.Concurrent;
using System.Text.Json.Nodes;
using static Budsjett.Core.Tests.Data;

namespace Budsjett.Core.Tests;

public class RapportOgTaleTester
{
    private static readonly HashSet<string> Ingen = new();
    private static readonly DateTimeOffset Naa = StyrtKlokke.Tid("2027-06-01 12:00");
    private static Historikk H(IEnumerable<(string Maned, string Navn, decimal Sum)> utgifter, IEnumerable<(string, decimal)>? netto = null, IEnumerable<(string, string, decimal)>? inntekt = null) => new(
        utgifter.Select(u => D(u.Maned)).Distinct().Order().ToList(), utgifter.Select(u => new Historikk.Rad(D(u.Maned), u.Navn, u.Sum)).ToList(),
        (inntekt ?? Array.Empty<(string, string, decimal)>()).Select(i => new Historikk.Rad(D(i.Item1), i.Item2, i.Item3)).ToList(),
        (netto ?? Array.Empty<(string, decimal)>()).Select(n => new Historikk.Rad(D(n.Item1), "", n.Item2)).ToList());

    [Fact]
    public void TrendErSnittAvHoystTolvManeder()
    {
        var m = Enumerable.Range(0, 14).Select(n => Dato.Iso(D("2026-01-01").AddMonths(n))).ToList();
        var h = H(m.Select((x, n) => (x, "Mat", (decimal)n)), new[] { ("2026-02-01", 5m), ("2026-01-01", 9m) });
        var o = new OverTid(h, Visning.Utgifter, Ingen, Ingen, false, Naa);
        Assert.Equal(Enumerable.Range(2, 12).Average(x => (decimal)x), o.Trend[^1].Sum);
        Assert.Equal((0m, 14), (o.Trend[0].Sum, o.Trend.Count));
        Assert.Equal(N("Nå: 5 kr"), new OverTid(h, Visning.Nettoformue, Ingen, Ingen, false, Naa).SnittTekst.Replace(": ", ":\u00a0"));
    }

    [Fact]
    public void UferdigManedErIkkeMedISnittOgTrend()
    {
        var h = H(new[] { ("2026-10-01", "Mat", 100m), ("2026-11-01", "Mat", 300m), ("2026-12-01", "Mat", 2m) });
        var o = new OverTid(h, Visning.Utgifter, Ingen, Ingen, false, StyrtKlokke.Tid("2026-12-03"));
        Assert.Equal((200m, 2, 3), (o.Snitt, o.Trend.Count, o.Punkter.Count));
        Assert.Equal(134, new OverTid(h, Visning.Utgifter, Ingen, Ingen, false, StyrtKlokke.Tid("2026-10-03")).Snitt);
    }

    [Fact]
    public void FemStorsteOgResten()
    {
        var h = H(new[] { "A", "B", "C", "D", "E", "F", "G" }.Select((n, i) => ("2026-10-01", n, i < 5 ? 50m : 15m)));
        var o = new OverTid(h, Visning.Utgifter, Ingen, Ingen, true, Naa);
        Assert.Equal(new[] { "A", "B", "C", "D", "E", OverTid.Resten }, o.Serier);
        Assert.Equal((30m, 280m), (o.Punkter.Single(p => p.Serie == OverTid.Resten).Sum, o.Snitt));
        Assert.Equal(50, new OverTid(h, Visning.Utgifter, Ingen, new HashSet<string> { "B" }, false, Naa).Snitt);
    }

    [Fact]
    public void InntektMotUtgiftHolderSisteManedUtenfor()
    {
        var h = H(new[] { ("2026-10-01", "Mat", 100m), ("2026-11-01", "Mat", 300m), ("2026-12-01", "Mat", 2m) },
            inntekt: new[] { ("2026-10-01", "Annet", 200m), ("2026-10-01", "Kari", 200m), ("2026-11-01", "Kari", 100m) });
        Assert.Equal(new[] { 300m, -200m, -2m }, InntektMotUtgift.Regn(h).Select(m => m.TilOvers));
        Assert.Equal(new[] { "Kari", "Annet" }, h.InntektHvem);
        Assert.Equal(new[] { "Annen inntekt" }, new OverTid(h, Visning.Inntekt, new HashSet<string> { "Kari" }, Ingen, false, Naa).Serier);
    }

    [Fact]
    public void Nedbetalingsplanen()
    {
        var n = new Nedbetaling(new Gjeld("g", "Kort", "kredittkort", 12m, -1200000), StyrtKlokke.Tid("2026-12-15"));
        Assert.Equal((500m, 12000m), (n.Manedlig, n.Mest));
        n.Manedlig = 12000;   // første måned: 120 i rente, 120 igjen; så 1,20
        Assert.Equal((D("2027-02-01"), 121.2m, "februar 2027"), (n.Ferdig, n.Renter, n.GjeldfriTekst));
        Assert.Equal(new[] { 12000m, 120m, 0m }, n.Punkter.Select(p => p.Saldo));
        n.RenteTekst = "50";
        n.Manedlig = 500;    // akkurat rentene
        Assert.Null(n.Ferdig);
        Assert.NotNull(n.Advarsel);
        n.RenteTekst = "0";
        Assert.Equal((24, 0m), (n.Punkter.Count - 1, n.Renter));
        Assert.Equal(5000, new Nedbetaling(new Gjeld("g", "Lån", "lan", 5.125m, -10000), Naa).Mest);
        var stort = new Nedbetaling(new Gjeld("g", "Lån", "lan", 5.125m, -300000000), Naa);
        Assert.Equal((30000m, "5,125"), (stort.Manedlig, stort.RenteTekst));
    }

    // ---- Talte kommandoer ----

    private static async Task<(Rigg, Lager)> Tale()
    {
        var r = new Rigg { Maned = Oversikt(Kategori("mat", 100, navn: "Mat"), Kategori("klar", 300, navn: "Klær"), Kategori("bilf", navn: "Bil forsikring"), Kategori("bild", navn: "Bil drivstoff"), Kategori("gaver", navn: "Gaver til barn")) };
        return (r, await r.StartOgLast());
    }

    [Theory]
    [InlineData("Neste måned.", "VisManed 2027-01-01")]
    [InlineData("forrige måned", "VisManed 2026-11-01")]
    [InlineData("denne måneden", "VisManed 2026-12-01")]
    [InlineData("gå til mars", "VisManed 2027-03-01")]
    [InlineData("gå til august", "VisManed 2026-08-01")]
    [InlineData("vis januar 2025", "VisManed 2025-01-01")]
    [InlineData("Budsjett", "VisSide Budsjett")]
    [InlineData("til gjennomgang", "VisSide TilGjennomgang")]
    [InlineData("åpne transaksjoner", "VisSide Transaksjoner")]
    [InlineData("innstillinger", "VisSide Innstillinger")]
    [InlineData("vis mat", "VisKategori mat")]
    [InlineData("Vis klær!", "VisKategori klar")]
    [InlineData("søk etter kaffe og vaffel", "Sok kaffe og vaffel")]
    [InlineData("ny transaksjon", "NyTransaksjon")]
    [InlineData("hent fra banken", "HentFraBanken")]
    [InlineData("fordel automatisk", "FordelAutomatisk")]
    [InlineData("Fordel 1 500 kroner til mat.", "Fordel 150000 mat")]
    [InlineData("legg til 200 på mat", "LeggTil 20000 mat")]
    [InlineData("legg til 12,50 kr på gaver til barn", "LeggTil 1250 gaver")]
    [InlineData("flytt 300 fra klær til mat", "Flytt 30000 klar>mat")]
    [InlineData("flytt 300 fra gaver til barn til mat", "Flytt 30000 gaver>mat")]
    [InlineData("flytt 300 fra klar til fordeling til mat", "Flytt 30000 >mat")]
    [InlineData("flytt 300 fra mat til klar til fordeling", "Flytt 30000 mat>")]
    [InlineData("flytt 300 fra bil til mat", "FlereTreff")]
    [InlineData("vis bil", "FlereTreff")]
    [InlineData("flytt 300 fra mat til mat", "Ukjent")]
    [InlineData("vis noe rart", "Ukjent")]
    [InlineData("fordel litt til mat", "Ukjent")]
    [InlineData("slett alt", "Ukjent")]
    [InlineData("nullstill", "Ukjent")]
    [InlineData("logg ut", "Ukjent")]
    [InlineData("", "Ukjent")]
    [InlineData("godta alle", "GodtaAlle")]
    [InlineData("angre", "Angre")]
    [InlineData("glem det", "Avbryt")]
    public async Task TolkerTale(string tale, string ventet)
    {
        var (r, l) = await Tale();
        using var _ = r;
        var k = Talekommando.Tolk(tale, l);
        var fikk = k.Handling switch
        {
            Talehandling.VisManed => $"{k.Handling} {Dato.Iso(k.Maned!.Value)}", Talehandling.VisSide => $"{k.Handling} {k.Side}",
            Talehandling.VisKategori => $"{k.Handling} {k.Kategori!.Id}", Talehandling.Sok => $"{k.Handling} {k.Tekst}",
            Talehandling.Fordel or Talehandling.LeggTil => $"{k.Handling} {k.Belop} {k.Kategori!.Id}",
            Talehandling.Flytt => $"{k.Handling} {k.Belop} {k.Fra?.Id}>{k.Kategori?.Id}", _ => k.Handling.ToString(),
        };
        Assert.Equal(ventet, fikk);
        if (k.Handling is Talehandling.Ukjent or Talehandling.FlereTreff) Assert.NotNull(k.Svar);
    }

    [Fact]
    public async Task TaltFlyttingKanAngres()
    {
        var (r, l) = await Tale();
        using var _ = r;
        Assert.True(await Talekommando.Tolk("flytt 300 fra klær til mat", l).UtforAsync(l));
        Assert.Equal("Flyttet 300 kr fra Klær til Mat", l.AngreTilbud!.Tekst.Replace('\u00a0', ' '));
        Assert.True(await Talekommando.Tolk("angre", l).UtforAsync(l));
        await Rigg.Ro(l);
        Assert.Equal("mat", (string?)r.Nett.Av("flytt")[1].Body["fra_kategori_id"]);
        Assert.True(await Talekommando.Tolk("legg til 50 på mat", l).UtforAsync(l));
        Assert.Equal(150m, (decimal)Assert.Single(r.Nett.Av("fordel")).Body["belop"]!);
        Assert.False(await Talekommando.Tolk("vis mat", l).UtforAsync(l));
    }

    // ---- Live ----

    [Theory]
    [InlineData("""{"topic":"realtime:budsjett","event":"phx_reply","ref":"1","payload":{"status":"ok"}}""", "Koblet")]
    [InlineData("""{"topic":"realtime:budsjett","event":"phx_reply","ref":"1","payload":{"status":"error"}}""", "Brudd")]
    [InlineData("""{"topic":"realtime:budsjett","event":"phx_reply","ref":"t2","payload":{"status":"ok"}}""", "Annet")]
    [InlineData("""{"topic":"realtime:budsjett","event":"broadcast","payload":{"event":"endret"}}""", "Endret")]
    [InlineData("""{"topic":"realtime:budsjett","event":"system","payload":{"status":"error"}}""", "Brudd")]
    [InlineData("""{"topic":"realtime:budsjett","event":"phx_close"}""", "Brudd")]
    [InlineData("""{"topic":"realtime:budsjett","event":"helt_ny","payload":5}""", "Annet")]
    [InlineData("""{"topic":"phoenix","event":"phx_reply","payload":{"status":"ok"}}""", "Annet")]
    [InlineData("tull", "Annet")]
    public void LiveMeldinger(string tekst, string ventet) => Assert.Equal(ventet, BudsjettLive.Forsta(tekst).ToString());

    private sealed class FalskKanal : ILivekanal
    {
        public ConcurrentQueue<string> Sendt { get; } = new();
        private readonly System.Threading.Channels.Channel<string?> _inn = System.Threading.Channels.Channel.CreateUnbounded<string?>();
        public void Gi(string? m) => _inn.Writer.TryWrite(m);
        public Task SendAsync(string tekst, CancellationToken avbryt) { Sendt.Enqueue(tekst); return Task.CompletedTask; }
        public async Task<string?> MottaAsync(CancellationToken avbryt) => await _inn.Reader.ReadAsync(avbryt);
        public void Dispose() { }
    }

    private static async Task Til(Func<bool> f)
    {
        for (var i = 0; i < 400 && !f(); i++) await Task.Delay(5);
        Assert.True(f());
    }

    [Fact]
    public async Task LiveKoblerTilFornyerNokkelenOgProverIgjenEtterBrudd()
    {
        var klokke = new StyrtKlokke("2026-12-15 12:00");
        var kanaler = new List<FalskKanal>();
        var nokkel = "n1";
        using var live = new BudsjettLive(_ => Task.FromResult<string?>(nokkel), _ => { var k = new FalskKanal(); kanaler.Add(k); return Task.FromResult<ILivekanal>(k); }, klokke);
        live.KobleTil();
        await Til(() => kanaler.Count == 1 && kanaler[0].Sendt.Count == 1);
        var inn = JsonNode.Parse(kanaler[0].Sendt.First())!;
        Assert.Equal(("phx_join", "n1", true), ((string?)inn["event"], (string?)inn["payload"]!["access_token"], (bool)inn["payload"]!["config"]!["private"]!));
        kanaler[0].Gi("""{"topic":"realtime:budsjett","event":"phx_reply","ref":"1","payload":{"status":"ok"}}""");
        await Til(() => live.Tilkoblet && live.Endret);
        live.Endret = false;
        kanaler[0].Gi("""{"topic":"realtime:budsjett","event":"broadcast","payload":{}}""");
        await Til(() => live.Endret);
        nokkel = "n2";
        klokke.Frem(TimeSpan.FromSeconds(25));
        await Til(() => kanaler[0].Sendt.Count == 3);
        Assert.Contains("n2", kanaler[0].Sendt.Last());
        kanaler[0].Gi(null);
        await Til(() => !live.Tilkoblet);
        await live.Jobb;
        live.KobleTil();                       // for tidlig
        Assert.Single(kanaler);
        klokke.Frem(TimeSpan.FromSeconds(3));
        live.KobleTil();
        await Til(() => kanaler.Count == 2);
    }
}
