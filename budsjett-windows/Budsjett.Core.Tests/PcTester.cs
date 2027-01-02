using System.Net;
using System.Net.Http;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text.Json.Nodes;
using Budsjett.Core.Pc;
using Felles.Core;

namespace Budsjett.Core.Tests;

/// <summary>Et oppdiktet PC-program: låst til det får riktig hemmelighet, som det ekte.</summary>
public sealed class FalskPc : HttpMessageHandler
{
    public const string Adresse = "https://maskin.nett-test.ts.net:9999";
    public byte[] Passkey { get; } = RandomNumberGenerator.GetBytes(32);
    public bool Klar { get; set; } = true;
    public bool Borte { get; set; }
    public List<string> Stier { get; } = new();
    public List<JsonObject> Budsjett { get; } = new();
    private string? _okt;

    public void LaasSelv() => _okt = null;

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage m, CancellationToken avbryt)
    {
        var sti = m.RequestUri!.AbsolutePath.TrimStart('/');
        Stier.Add(sti);
        if (Borte) throw new HttpRequestException(HttpRequestError.ConnectionError);
        var b = m.Content == null ? new JsonObject() : JsonNode.Parse(await m.Content.ReadAsStringAsync(avbryt))!.AsObject();
        static HttpResponseMessage Svar(int kode, string json) => new((HttpStatusCode)kode) { Content = new StringContent(json) };
        bool Er(byte[]? n) => n != null && (string?)b["hemmelighet"] == Convert.ToBase64String(n);
        HttpResponseMessage Opp()
        {
            _okt = Guid.NewGuid().ToString("N");
            return Svar(200, new JsonObject { ["okt"] = _okt, ["laas_etter_min"] = 60 }.ToJsonString());
        }
        if (sti == "status") return Svar(200, new JsonObject { ["finnes"] = true, ["klar"] = Klar, ["apen"] = _okt != null }.ToJsonString());
        if (sti == "laas-opp") return Er(Passkey) ? Opp() : Svar(401, "{}");
        if (sti == "laas-opp-kode") return (string?)b["kode"] == "TEST-KODE" ? Opp() : Svar(401, "{}");
        if (_okt == null || m.Headers.Authorization?.Parameter != _okt) return Svar(401, "{}");
        if (sti == "laas") { _okt = null; return Svar(200, "{}"); }
        if (sti != "budsjett") return Svar(200, new JsonObject { ["laas_etter_min"] = 60 }.ToJsonString());
        Budsjett.Add(b);
        return (string?)b["handling"] switch
        {
            "oversikt" => Svar(200, Data.Oversikt(Data.Kategori("a", fordelt: 100)).ToJsonString()),
            "kategorier" => Svar(200, Data.Kategorier().ToJsonString()),
            _ => Svar(200, """{"ok":true}"""),
        };
    }
}

public class PcTester
{
    private sealed class Passkey(byte[] h) : IPcNokkel
    {
        public int Avvist { get; private set; }
        public Task<byte[]> HentAsync(CancellationToken avbryt = default) => Task.FromResult(h.ToArray());
        void IPcNokkel.Avvist() => Avvist++;
    }

    private static PcKlient Klient(Rigg r, FalskPc pc, bool adresse = true)
    {
        var k = new PcKlient(new(Path.Combine(r.Mappe, "pc.json")), pc, r.Klokke);
        if (adresse) Assert.True(k.SettAdresse(FalskPc.Adresse));
        return k;
    }

    [Theory]
    [InlineData("http://maskin.nett.ts.net")]
    [InlineData("https://example.com")]
    [InlineData("https://maskin.nett.ts.net.example.com")]
    [InlineData("https://bruker@maskin.nett.ts.net")]
    [InlineData("https://maskin.nett.ts.net/sti")]
    [InlineData("127.0.0.1:9941")]
    public void BareAdresserIEgetNettGodtas(string adresse)
    {
        using var r = new Rigg();
        using var k = Klient(r, new(), adresse: false);
        Assert.False(k.SettAdresse(adresse));
        Assert.Equal("", k.Adresse);
    }

    [Fact]
    public async Task UtenAdresseGaarAltTilSkyenSomFor()
    {
        using var r = new Rigg();
        var pc = new FalskPc();
        using var k = Klient(r, pc, adresse: false);
        await new PcSupabase(r.Nett, k).SendAsync(HttpMethod.Post, "functions/v1/budsjett/kategorier", "{}");
        Assert.Single(r.Nett.Av("kategorier"));
        Assert.Empty(pc.Stier);
    }

    [Fact]
    public async Task LaastEllerBorteGaarAldriTilSkyen()
    {
        using var r = new Rigg();
        var pc = new FalskPc();
        using var k = Klient(r, pc);
        var s = new PcSupabase(r.Nett, k);
        await Assert.ThrowsAsync<PcFeil>(() => s.SendAsync(HttpMethod.Post, "functions/v1/budsjett/oversikt", "{}"));
        pc.Borte = true;
        await Assert.ThrowsAsync<PcFeil>(() => s.SendAsync(HttpMethod.Post, "functions/v1/budsjett/oversikt", "{}"));
        Assert.Empty(r.Nett.Logg);
        Assert.Empty(pc.Budsjett);
    }

    [Fact]
    public async Task UtenKontaktForsteGangGaarHellerIkkeTilSkyen()
    {
        using var r = new Rigg();
        var pc = new FalskPc { Borte = true };
        using var k = Klient(r, pc);
        await Assert.ThrowsAsync<PcFeil>(() => new PcSupabase(r.Nett, k).SendAsync(HttpMethod.Post, "functions/v1/budsjett/oversikt", "{}"));
        Assert.Empty(r.Nett.Logg);
    }

    [Fact]
    public async Task PcenSomIkkeHarTalleneEnnaLarSkyenSvare()
    {
        using var r = new Rigg();
        var pc = new FalskPc { Klar = false };
        using var k = Klient(r, pc);
        await new PcSupabase(r.Nett, k).SendAsync(HttpMethod.Post, "functions/v1/budsjett/kategorier", "{}");
        Assert.Single(r.Nett.Av("kategorier"));
        Assert.False(k.IBruk);
    }

    [Fact]
    public async Task PasskeyenBrukerSammeDorSomIPhone()
    {
        using var r = new Rigg();
        var pc = new FalskPc();
        using var k = Klient(r, pc);
        await k.LaasOppAsync(new Passkey(pc.Passkey));
        Assert.True(k.Apen);
        await k.KallAsync("kategorier", "{}");
        Assert.Equal("kategorier", (string?)pc.Budsjett.Single()["handling"]);
        Assert.Contains("laas-opp", pc.Stier);
    }

    [Fact]
    public async Task FeilPasskeyMeldesOgGlemmes()
    {
        using var r = new Rigg();
        using var k = Klient(r, new());
        var feil = new Passkey(new byte[32]);
        await Assert.ThrowsAsync<PcFeil>(() => k.LaasOppAsync(feil));
        Assert.Equal(1, feil.Avvist);
        Assert.False(k.Apen);
    }

    [Fact]
    public async Task ReservekodenVirkerAlltid()
    {
        using var r = new Rigg();
        var pc = new FalskPc();
        using var k = Klient(r, pc);
        await Assert.ThrowsAsync<PcFeil>(() => k.LaasOppMedKodeAsync("FEIL"));
        await k.LaasOppMedKodeAsync("TEST-KODE");
        Assert.True(k.Apen);
        Assert.Equal(new[] { "laas-opp-kode", "laas-opp-kode" }, pc.Stier.ToArray());
    }

    [Fact]
    public async Task LaaserSegNaarDenIkkeErBruktOgSporIkkePcen()
    {
        using var r = new Rigg();
        var pc = new FalskPc();
        using var k = Klient(r, pc);
        await k.StatusAsync();
        await k.LaasOppAsync(new Passkey(pc.Passkey));
        var s = new PcSupabase(r.Nett, k);
        r.Klokke.Frem(TimeSpan.FromMinutes(59));
        Assert.False(k.LaasHvisUbrukt());
        var for_ = pc.Stier.Count;
        await s.SendAsync(HttpMethod.Post, "functions/v1/budsjett/stempel", "{}");
        Assert.Equal(for_, pc.Stier.Count);
        r.Klokke.Frem(TimeSpan.FromMinutes(2));
        Assert.True(k.LaasHvisUbrukt());
        Assert.False(k.Apen);
        Assert.Equal(for_, pc.Stier.Count);
        Assert.Empty(r.Nett.Logg);
    }

    [Fact]
    public void KlientdataHarSammeStedSomPasskeyen()
    {
        var d = JsonNode.Parse(PasskeyNokkel.Klientdata(new byte[] { 251, 255, 190 }))!;
        Assert.Equal("webauthn.get", (string?)d["type"]);
        Assert.Equal("https://torsparhell.github.io", (string?)d["origin"]);
        Assert.Equal("-_--", (string?)d["challenge"]);
    }

    /// <summary>Tallene er regnet ut av webauthn.h for 64 biter. Flyttes et felt, leser Windows feil minne.</summary>
    [Fact]
    public void StrukturenePasserTilWindows()
    {
        static int F<T>(string felt) => (int)Marshal.OffsetOf<T>(felt);
        Assert.Equal(32, Marshal.SizeOf<PasskeyNokkel.Saltpar>());
        Assert.Equal(72, F<PasskeyNokkel.Hentevalg>("AvbrytId"));
        Assert.Equal(80, F<PasskeyNokkel.Hentevalg>("Tillatt"));
        Assert.Equal(104, F<PasskeyNokkel.Hentevalg>("Salt"));
        Assert.Equal(152, F<PasskeyNokkel.Hentevalg>("Hint"));
        Assert.Equal(32, F<PasskeyNokkel.Svaret>("Brukt"));
        Assert.Equal(112, F<PasskeyNokkel.Svaret>("Hemmelighet"));
    }

    [Fact]
    public async Task IngentingFraPcenLiggerPaaDisken()
    {
        using var r = new Rigg();
        // Det som ligger igjen fra tiden med skyen
        var forrige = await r.StartOgLast();
        var mappe = Path.Combine(r.Mappe, "mellomlager");
        Assert.NotEqual(0, Directory.GetFiles(mappe).Length);

        var pc = new FalskPc();
        using var k = Klient(r, pc);
        var i = r.Innstillinger();
        var l = new Lager(new PcSupabase(r.Nett, k), r.Mappe, i, null, r.Klokke);
        PcSupabase.Koble(l, k);
        await k.StatusAsync();
        Assert.Equal(0, Directory.GetFiles(mappe).Length);

        await k.LaasOppAsync(new Passkey(pc.Passkey));
        await l.LastAsync();
        await Rigg.Ro(l);
        Assert.NotNull(l.Oversikt);
        Assert.Null(l.Feil);
        Assert.Equal(0, Directory.GetFiles(mappe).Length);
        foreach (var fil in Directory.GetFiles(r.Mappe, "*", SearchOption.AllDirectories))
            Assert.DoesNotContain("TEST-KODE", File.ReadAllText(fil));
    }

    [Fact]
    public async Task LaasAvSegSelvLeggerEndringenIKoUtenAaLoggeUt()
    {
        using var r = new Rigg();
        var pc = new FalskPc();
        using var k = Klient(r, pc);
        var l = new Lager(new PcSupabase(r.Nett, k), r.Mappe, r.Innstillinger(), null, r.Klokke);
        PcSupabase.Koble(l, k);
        await k.LaasOppAsync(new Passkey(pc.Passkey));
        await l.LastAsync();
        await Rigg.Ro(l);
        pc.LaasSelv();
        Assert.True(await l.FordelAsync("a", 30000));
        Assert.True(l.Innlogget);
        Assert.False(k.Apen);
        Assert.Equal("fordel", Assert.Single(l.Ko).Handling);
        Assert.Empty(r.Nett.Av("fordel"));

        await k.LaasOppAsync(new Passkey(pc.Passkey));
        await l.LastAsync();
        await Rigg.Ro(l);
        Assert.Empty(l.Ko);
        Assert.Contains(pc.Budsjett, b => (string?)b["handling"] == "fordel");
        Assert.Empty(r.Nett.Av("fordel"));
    }
}

public class PcTekstTester
{
    [Fact]
    public void GamleTallSiesDetFraOm()
    {
        var naa = StyrtKlokke.Tid("2026-12-15 20:00");
        Assert.False(PcTekst.Hentet(StyrtKlokke.Tid("2026-12-15 14:10"), naa).Gammel);
        var gammel = PcTekst.Hentet(StyrtKlokke.Tid("2026-12-15 13:59"), naa);
        Assert.True(gammel.Gammel);
        Assert.Contains("over 6 timer", gammel.Tekst);
        Assert.Equal("Ikke hentet ennå", PcTekst.Hentet(null, naa).Tekst);
    }
}
