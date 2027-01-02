using System.Net;
using System.Net.Http;
using System.Security.Cryptography;
using System.Text.Json.Nodes;
using Budsjett.Core.Pc;
using Felles.Core;

namespace Budsjett.Core.Tests;

/// <summary>Et oppdiktet PC-program: låst til det får riktig hemmelighet, som det ekte.</summary>
public sealed class FalskPc : HttpMessageHandler
{
    public const string Adresse = "https://maskin.nett-test.ts.net:9999";
    /// <summary>Hva iPhone har gjort med forespørselen: null (ikke svart), «godkjent», «avvist» eller «utlopt».</summary>
    public string? IPhone { get; set; }
    public bool Gammel { get; set; }
    private string? _billett;
    public bool Klar { get; set; } = true;
    public bool Borte { get; set; }
    public List<string> Stier { get; } = new();
    public List<JsonObject> Budsjett { get; } = new();
    private string? _okt;

    public void LaasSelv() => _okt = null;
    public string Stempel { get; set; } = "1";

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage m, CancellationToken avbryt)
    {
        var sti = m.RequestUri!.AbsolutePath.TrimStart('/');
        Stier.Add(sti);
        if (Borte) throw new HttpRequestException(HttpRequestError.ConnectionError);
        var b = m.Content == null ? new JsonObject() : JsonNode.Parse(await m.Content.ReadAsStringAsync(avbryt))!.AsObject();
        static HttpResponseMessage Svar(int kode, string json) => new((HttpStatusCode)kode) { Content = new StringContent(json) };
        HttpResponseMessage Opp()
        {
            _okt = Guid.NewGuid().ToString("N");
            return Svar(200, new JsonObject { ["okt"] = _okt, ["laas_etter_min"] = 60 }.ToJsonString());
        }
        if (sti == "status") return Svar(200, new JsonObject { ["finnes"] = true, ["klar"] = Klar, ["apen"] = _okt != null }.ToJsonString());
        if (sti == "paring/start" && !Gammel)
        {
            (IPhone, _billett) = (null, Guid.NewGuid().ToString("N"));
            return Svar(200, new JsonObject { ["id"] = "p1", ["kode"] = "42", ["billett"] = _billett, ["utloper_sek"] = 120 }.ToJsonString());
        }
        if (sti == "paring/hent")
        {
            if (_billett == null || (string?)b["billett"] != _billett || IPhone == "utlopt") return Svar(410, "{}");
            if (IPhone == "avvist") return Svar(200, """{"avvist":true}""");
            if (IPhone != "godkjent") return Svar(200, """{"venter":true}""");
            _billett = null;
            return Opp();
        }
        if (sti == "laas-opp-kode") return (string?)b["kode"] == "TEST-KODE" ? Opp() : Svar(401, "{}");
        if (_okt == null || m.Headers.Authorization?.Parameter != _okt) return Svar(401, "{}");
        if (sti == "laas") { _okt = null; return Svar(200, "{}"); }
        if (sti == "stempel") return Svar(200, new JsonObject { ["s"] = Stempel }.ToJsonString());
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
    private sealed class Vern : IFilvern
    {
        public string Lukk(string tekst) => Convert.ToBase64String(Enumerable.Reverse(System.Text.Encoding.UTF8.GetBytes(tekst)).ToArray());
        public string Apne(string lukket) => System.Text.Encoding.UTF8.GetString(Enumerable.Reverse(Convert.FromBase64String(lukket)).ToArray());
    }

    private static string Oktfil(Rigg r) => Path.Combine(r.Mappe, "pc.okt");

    private static async Task SlippInn(PcKlient k, FalskPc pc)
    {
        var p = await k.StartParingAsync("Visning");
        pc.IPhone = "godkjent";
        Assert.Equal(Paringsvar.Godkjent, await k.HentParingAsync(p));
    }

    private static PcKlient Klient(Rigg r, FalskPc pc, bool adresse = true)
    {
        var k = new PcKlient(new(Path.Combine(r.Mappe, "pc.json")), pc, r.Klokke, new Vern(), Oktfil(r));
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
    public async Task InneNaarIPhoneGodkjenner()
    {
        using var r = new Rigg();
        var pc = new FalskPc();
        using var k = Klient(r, pc);
        var p = await k.StartParingAsync("Visning");
        Assert.Equal("42", p.Kode);
        Assert.Equal(Paringsvar.Venter, await k.HentParingAsync(p));
        Assert.False(k.Apen);
        pc.IPhone = "godkjent";
        Assert.Equal(Paringsvar.Godkjent, await k.HentParingAsync(p));
        Assert.True(k.Apen);
        await k.KallAsync("kategorier", "{}");
        Assert.Equal("kategorier", (string?)pc.Budsjett.Single()["handling"]);
        Assert.Equal(Paringsvar.Utlopt, await k.HentParingAsync(p));
    }

    [Theory]
    [InlineData("avvist", Paringsvar.Avvist)]
    [InlineData("utlopt", Paringsvar.Utlopt)]
    public async Task AvvistOgUtloptGirIngenOkt(string iphone, Paringsvar svar)
    {
        using var r = new Rigg();
        var pc = new FalskPc();
        using var k = Klient(r, pc);
        var p = await k.StartParingAsync("Visning");
        pc.IPhone = iphone;
        Assert.Equal(svar, await k.HentParingAsync(p));
        Assert.False(k.Apen);
        Assert.False(File.Exists(Oktfil(r)));
    }

    [Fact]
    public async Task EldrePcProgramSiesDetFraOm()
    {
        using var r = new Rigg();
        using var k = Klient(r, new() { Gammel = true });
        var f = await Assert.ThrowsAsync<PcFeil>(() => k.StartParingAsync("Visning"));
        Assert.Contains("må oppdateres", f.Message);
    }

    [Fact]
    public async Task ApneOgLukkeKreverIkkeNyGodkjenning()
    {
        using var r = new Rigg();
        var pc = new FalskPc();
        using (var forste = Klient(r, pc))
        {
            await forste.StatusAsync();
            await SlippInn(forste, pc);
        }
        // Kryptert: verken økta eller adressen står lesbart
        Assert.DoesNotContain("maskin", File.ReadAllText(Oktfil(r)));
        r.Klokke.Frem(TimeSpan.FromMinutes(30));
        using var igjen = Klient(r, pc);
        Assert.True(igjen.Apen);
        Assert.True(await igjen.SjekkAsync());
        await igjen.KallAsync("kategorier", "{}");
    }

    [Fact]
    public async Task EtterEnTimeUtenBrukMaaHanGodkjenneIgjen()
    {
        using var r = new Rigg();
        var pc = new FalskPc();
        using (var forste = Klient(r, pc))
        {
            await forste.StatusAsync();
            await SlippInn(forste, pc);
        }
        r.Klokke.Frem(TimeSpan.FromMinutes(61));
        using var igjen = Klient(r, pc);
        Assert.False(igjen.Apen);
        Assert.False(File.Exists(Oktfil(r)));
    }

    [Fact]
    public async Task NaarPcenHarLaastSlettesOkta()
    {
        using var r = new Rigg();
        var pc = new FalskPc();
        using (var forste = Klient(r, pc))
        {
            await forste.StatusAsync();
            await SlippInn(forste, pc);
        }
        pc.LaasSelv();
        using var igjen = Klient(r, pc);
        Assert.False(await igjen.SjekkAsync());
        Assert.False(File.Exists(Oktfil(r)));
    }

    [Fact]
    public async Task LaasNaaSletterOktaOgsaaUtenKontakt()
    {
        using var r = new Rigg();
        var pc = new FalskPc();
        using var k = Klient(r, pc);
        await SlippInn(k, pc);
        Assert.True(File.Exists(Oktfil(r)));
        pc.Borte = true;
        await Assert.ThrowsAsync<PcFeil>(() => k.LaasAsync());
        Assert.False(k.Apen);
        Assert.False(File.Exists(Oktfil(r)));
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
        await SlippInn(k, pc);
        var s = new PcSupabase(r.Nett, k);
        r.Klokke.Frem(TimeSpan.FromMinutes(59));
        Assert.False(k.LaasHvisUbrukt());
        var for_ = pc.Stier.Count;
        await s.SendAsync(HttpMethod.Post, "functions/v1/budsjett/stempel", "{}");
        Assert.Equal("stempel", pc.Stier[^1]);
        // Henting av seg selv er merket stille, og teller ikke som bruk
        PcKlient.Bakgrunn.Value = true;
        await k.KallAsync("oversikt", null);
        PcKlient.Bakgrunn.Value = false;
        Assert.True((bool)pc.Budsjett[^1]["stille"]!);
        for_ = pc.Stier.Count;
        r.Klokke.Frem(TimeSpan.FromMinutes(2));
        Assert.True(k.LaasHvisUbrukt());
        Assert.False(k.Apen);
        Assert.Equal(for_, pc.Stier.Count);
        Assert.Empty(r.Nett.Logg);
    }

    [Fact]
    public async Task StempelUtenSvarGirIngentingOgLaastPcViserLaasen()
    {
        using var r = new Rigg();
        var pc = new FalskPc();
        using var k = Klient(r, pc);
        await k.StatusAsync();
        await SlippInn(k, pc);
        pc.Stempel = "a";
        Assert.Contains("\"a\"", await k.StempelAsync());
        pc.Borte = true;
        Assert.Equal("{}", await k.StempelAsync());
        Assert.True(k.Apen);
        pc.Borte = false;
        pc.LaasSelv();
        Assert.Equal("{}", await k.StempelAsync());
        Assert.False(k.Apen);
    }

    private sealed class Skysignal : ILivesignal
    {
        public bool Tilkoblet => true;
        public bool Endret { get; set; }
        public void KobleTil() { }
        public void Steng() { }
    }

    [Fact]
    public async Task EndringerFraAndreHentesMensVinduetStaarAapentMenIkkeMensHanSkriver()
    {
        using var r = new Rigg();
        var pc = new FalskPc();
        using var k = Klient(r, pc);
        var l = new Lager(new PcSupabase(r.Nett, k), r.Mappe, r.Innstillinger(), null, r.Klokke);
        PcSupabase.Koble(l, k);
        await k.StatusAsync();
        await SlippInn(k, pc);
        await l.LastAsync();
        await Rigg.Ro(l);
        var skriver = false;
        var endret = 0;
        l.Opptatt = () => skriver;
        l.TransaksjonerEndret += (_, _) => endret++;
        int Spurt() => pc.Stier.Count(x => x == "stempel");
        var for_ = pc.Budsjett.Count;
        using var stopp = new CancellationTokenSource();
        var jobb = l.FolgMedAsync(() => true, new Skysignal(), stopp.Token);
        await Rigg.Til(() => Spurt() == 1);
        await Rigg.Ro(l);
        Assert.Equal(for_, pc.Budsjett.Count);

        pc.Stempel = "2";
        skriver = true;
        r.Klokke.Frem(TimeSpan.FromSeconds(31));
        await Rigg.Ro(l);
        Assert.Equal(0, endret);
        Assert.Equal(for_, pc.Budsjett.Count);

        skriver = false;
        r.Klokke.Frem(TimeSpan.FromSeconds(3));
        await Rigg.Til(() => endret > 0);
        await Rigg.Ro(l);
        Assert.True(pc.Budsjett.Count > for_);
        foreach (var b in pc.Budsjett.Skip(for_)) Assert.True((bool)b["stille"]!);
        Assert.DoesNotContain(pc.Budsjett.Skip(for_), b => (string?)b["handling"] == "synk");
        stopp.Cancel();
        await jobb;
        // Og det han gjør selv, er fortsatt bruk
        await l.LastAsync();
        Assert.Null(pc.Budsjett[^1]["stille"]);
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

        await SlippInn(k, pc);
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
        await SlippInn(k, pc);
        await l.LastAsync();
        await Rigg.Ro(l);
        pc.LaasSelv();
        Assert.True(await l.FordelAsync("a", 30000));
        Assert.True(l.Innlogget);
        Assert.False(k.Apen);
        Assert.Equal("fordel", Assert.Single(l.Ko).Handling);
        Assert.Empty(r.Nett.Av("fordel"));

        await SlippInn(k, pc);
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
