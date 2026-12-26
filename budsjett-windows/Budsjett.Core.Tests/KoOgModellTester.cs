using System.Text.Json.Nodes;
using static Budsjett.Core.Tests.Data;

namespace Budsjett.Core.Tests;

public class KoOgModellTester
{
    private static readonly Transaksjon[] Ingen = Array.Empty<Transaksjon>();
    private static Endring Ko_(string handling, string body, string? maned = null) =>
        new() { Handling = handling, Body = JsonNode.Parse(body)!.AsObject(), Maned = maned };
    private static BudsjettKategori K(Oversikt o, string id) => o.Kategori(id)!;
    private static long Sum(Oversikt o) => o.KlarTilFordeling + o.Kategorier.Sum(k => k.Tilgjengelig);

    [Fact]
    public void Fordel()
    {
        var o = O(Oversikt(Kategori("a", 100, 30)));
        o = Ko.Anvend(Ko_("fordel", """{"kategori_id":"a","maned":"2026-12-01","belop":250}"""), o, Ingen);
        Assert.Equal(new long[] { 25000, 22000, 85000 }, new[] { K(o, "a").Fordelt, K(o, "a").Tilgjengelig, o.KlarTilFordeling });
        o = Ko.Anvend(Ko_("fordel", """{"kategori_id":"finnes ikke","maned":"2026-12-01","belop":250}"""), o, Ingen);
        Assert.Equal(85000, o.KlarTilFordeling);
    }

    [Fact]
    public void FlyttOgFordelFlereBevarerSummen()
    {
        var o = O(Oversikt(Kategori("a", 100), Kategori("b", 50)));
        var for_ = Sum(o);
        o = Ko.Anvend(Ko_("flytt", """{"maned":"2026-12-01","belop":40,"fra_kategori_id":"a","til_kategori_id":"b"}"""), o, Ingen);
        Assert.Equal(new long[] { 6000, 9000, 100000 }, new[] { K(o, "a").Tilgjengelig, K(o, "b").Tilgjengelig, o.KlarTilFordeling });
        o = Ko.Anvend(Ko_("flytt", """{"maned":"2026-12-01","belop":10.55,"fra_kategori_id":null,"til_kategori_id":"b"}"""), o, Ingen);
        o = Ko.Anvend(Ko_("fordel_flere", """{"maned":"2026-12-01","belop":{"a":0,"b":500}}"""), o, Ingen);
        Assert.Equal(new long[] { 0, 50000 }, new[] { K(o, "a").Fordelt, K(o, "b").Fordelt });
        Assert.Equal(for_, Sum(o));
    }

    [Theory]
    [InlineData("fordel", """{"kategori_id":"a","maned":"2027-01-01","belop":900}""")]
    [InlineData("fordel_flere", """{"maned":"2027-01-01","belop":{"a":900}}""")]
    [InlineData("flytt", """{"maned":"2027-01-01","belop":10,"fra_kategori_id":"a","til_kategori_id":null}""")]
    public void AnnenManedRoresIkke(string handling, string body)
    {
        var o = O(Oversikt(Kategori("a", 100)));
        Assert.Same(o, Ko.Anvend(Ko_(handling, body), o, Ingen));
    }

    [Fact]
    public void NyKategoriFlytterForbruketBareIRiktigManed()
    {
        var m = Oversikt(Kategori("a", 300, 100), Kategori("b"));
        m["ukategorisert"] = 1;
        var o = O(m);
        var alle = new[] { T(Trans("1", -100, "a")), T(Trans("2", -10)), T(Trans("3", -50, "a", "2026-11-05")) };
        var e = Ko_("sett_kategori", """{"ids":["1","2","3"],"kategori_id":"b"}""");
        o = Ko.Anvend(e, o, alle);
        Assert.Equal(new long[] { 30000, -11000 }, new[] { K(o, "a").Tilgjengelig, K(o, "b").Tilgjengelig });
        Assert.Equal(0, o.Ukategorisert);
        Assert.Equal(new[] { "b", "b", "b" }, Ko.AnvendPaRader(new[] { e }, alle).Select(t => t.KategoriId));
    }

    [Fact]
    public void Transaksjonsstatus()
    {
        var t = T(Trans("1", -5));
        Assert.True(t.TrengerKategori);
        Assert.False((t with { Deler = new[] { new Del { KategoriId = "a", Belop = -500 } } }).TrengerKategori);
        Assert.True((t with { Deler = new[] { new Del { Belop = -500 } } }).TrengerKategori);
        Assert.False((t with { OverforingKontoId = "x" }).TrengerKategori);
        Assert.False((t with { Kilde = "startsaldo" }).TrengerKategori);
        var o = O(Oversikt(Kategori("a", 0, 1), Kategori("b", 1), Kategori("c")));
        Assert.Equal(new[] { Kategoristatus.Negativ, Kategoristatus.Ok, Kategoristatus.Null }, o.Kategorier.Select(k => k.Status));
    }

    [Fact]
    public void OppdeltKjopTellerDelene()
    {
        var o = Trans("1", -2345);
        o["deler"] = new JsonArray(Del("a", -1000), Del("a", -345), Del("b", -1000));
        var t = T(o);
        Assert.Equal(new long[] { -134500, -100000 }, new[] { t.BelopI("a"), t.BelopI("b") });
        Assert.Equal("Splittet (3)", t.KategoriTekst);
        Assert.Equal(-5000, T(Trans("2", -50, "a")).BelopI("a"));
    }

    [Fact]
    public void TilGjennomgangTellerEnGang()
    {
        var m = Oversikt(Kategori("a"));
        m["ukategorisert"] = 2;
        m["ikke_godkjent"] = 1;
        Assert.Equal(3, O(m).TilGjennomgang);   // eldre svar uten tallet
        m["til_gjennomgang"] = 2;
        var o = O(m);
        var alle = new[] { T(Trans("1", -10)), T(Trans("2", -10, "a", godkjent: true)) };
        var sett = Ko_("sett_kategori", """{"ids":["1","2"],"kategori_id":"a"}""");
        o = Ko.Anvend(sett, o, alle);
        Assert.Equal(1, o.TilGjennomgang);
        // «Godkjenn» for de samme radene etterpå trekker ikke fra igjen
        o = Ko.Anvend(Ko_("godkjenn", """{"ids":["1","2"]}"""), o, Ko.AnvendPaRader(new[] { sett }, alle));
        Assert.Equal(1, o.TilGjennomgang);
    }

    [Fact]
    public void KoenTalerUkjentOgOdelagtInnhold()
    {
        using var r = new Rigg();
        var fil = Path.Combine(r.Mappe, "budsjett-ko.json");
        File.WriteAllText(fil, """{"ny":1,"ko":[{"handling":"fordel","body":{"belop":1},"nytt_felt":[1]},{"handling":"uten body"},7]}""");
        Assert.Equal("fordel", Assert.Single(r.KoPaDisk).Handling);
        File.WriteAllText(fil, "{ødelagt");
        Assert.Empty(r.KoPaDisk);
        Assert.True(File.Exists(fil + ".uleselig"), "det uleselige settes til side, ikke slettes");
    }

    // ---- Serveren utvikler seg mens appen er fryst ----

    [Fact]
    public void ManglendeUkjenteOgOdelagteFelt()
    {
        var o = Core.Oversikt.Les(E("""
            {"maned":"2026-12-01","ny_ting":{"x":1},"klar_til_fordeling":"1200.50","ukategorisert":null,
             "grupper":[{"id":"g","kategorier":[{"id":"a","fordelt":null,"tilgjengelig":-1,"mal_type":"helt_ny","mal_belop":10},{"navn":"uten id"},null,5]},"tull"],
             "kontoer":[{"id":"k","type":"krypto","saldo":12.5,"pa_budsjett":1}],"koblinger":[{"id":"b","status":"helt_ny"}],"til_gode":{"navn":"Uten id"}}
            """))!;
        Assert.Equal(120050, o.KlarTilFordeling);
        var a = Assert.Single(o.Kategorier);
        Assert.Equal((0, -100, "Uten navn"), (a.Fordelt, a.Tilgjengelig, a.Navn));
        Assert.Equal("Annet", Assert.Single(o.Kontoer).TypeNavn);
        Assert.True(o.Kontoer[0].PaBudsjett);
        Assert.Equal("helt_ny", Assert.Single(o.Koblinger).StatusTekst);
        Assert.Null(o.TilGode);
        Assert.Null(Core.Oversikt.Les(E("{}")));
        Assert.Null(Core.Oversikt.Les(E("[]")));
        Assert.Null(Transaksjon.Les(E("""{"id":"1"}""")));
        Assert.Equal("Annet", Planlagt.Les(E("""{"id":"1","neste":"2027-01-01","gjentakelse":"hver_tredje_uke"}"""))!.GjentasTekst);
        Assert.Empty(Historikk.Les(E("""{"maneder":5,"utgifter":{}}""")).Utgifter);
    }

    [Fact]
    public void UkjenteFeltFolgerMedNarRadenSendesTilbake()
    {
        var k = Info("a", "Mat");
        k["farge_ny"] = "grønn";
        var ut = (KategoriInfo.Les(E(k))! with { Navn = "Dagligvarer" }).Json();
        Assert.Equal(("grønn", "Dagligvarer", "husk"), ((string?)ut["farge_ny"], (string?)ut["navn"], (string?)ut["notat"]));
        Assert.Equal("7", Planlagt.Les(E("""{"id":"1","neste":"2027-01-01","ny":7}"""))!.Json()["ny"]!.ToJsonString());
    }

    [Fact]
    public void BanktilgangSomGarUt()
    {
        var naa = StyrtKlokke.Tid("2026-12-15 23:30");
        Kobling K(string? til, string status = "aktiv") => new() { Id = "1", Bank = "Testbanken", Status = status, GyldigTil = til };
        Assert.False(K("2026-12-30T10:00:00Z").MaFornyes(naa));
        Assert.True(K("2026-12-20T10:00:00.5+00:00").MaFornyes(naa));
        Assert.Equal("Testbanken: tilgangen går ut om 1 dag", K("2026-12-16T10:00:00Z").FornyTekst(naa));
        Assert.Equal("Testbanken: tilgangen går ut i dag", K("2026-12-15T22:45:00Z").FornyTekst(naa));
        Assert.Equal("Testbanken: tilgangen har gått ut", K("2026-12-01").FornyTekst(naa));
        Assert.True(K(null, "utlopt").MaFornyes(naa));
        Assert.DoesNotContain("401", (K(null) with { Feil = "Enable Banking 401: x" }).FeilTekst);
    }

    [Fact]
    public void VarslerForBanksamtykke()
    {
        var naa = StyrtKlokke.Tid("2026-12-15 12:00");
        var v = Samtykkevarsler.Lag(new[]
        {
            new Kobling { Id = "1", Bank = "Testbanken", Status = "aktiv", GyldigTil = "2026-12-20T20:00:00Z" },
            new Kobling { Id = "2", Bank = "Annen", Status = "utlopt", GyldigTil = "2027-12-20T20:00:00Z" },
        }, naa);
        Assert.Equal(new[] { "samtykke-1-3", "samtykke-1-0" }, v.Select(x => x.Id));
        Assert.Equal(StyrtKlokke.Tid("2026-12-17 10:00"), v[0].Tid);
        Assert.Equal("Banktilgangen går ut i dag", v[1].Tittel);
    }

    [Fact]
    public void Hurtigvalgene()
    {
        var k = new BudsjettKategori { Id = "a", Navn = "Mat", Fordelt = 10000, Aktivitet = -15000, Tilgjengelig = -5000, MalBehov = 20000, Snitt12 = 12000 };
        Assert.Equal(new[] { ("Fyll målet (300)", 30000L), ("Snitt siste 12 mnd (120)", 12000), ("Dekk overforbruket (150)", 15000), ("Brukt denne måneden (150)", 15000), ("Nullstill", 0) },
            Hurtigvalg.Liste(k).Select(h => (h.Tittel, h.Belop)));
        Assert.Empty(Hurtigvalg.Liste(new BudsjettKategori { Id = "a", Navn = "Mat", MalBehov = 50, Snitt12 = 50 }));
    }

    [Fact]
    public void SammendragOgStatuslinje()
    {
        var o = O(Oversikt(Kategori("a", 0, 5, "Litt"), Kategori("b", 0, 50, "Mest"), Kategori("c", 0, 0.5m, "Nesten")));
        Assert.Equal(new[] { "Mest", "Litt" }, Sammendrag.Lag(o).Overforbruk);
        var naa = StyrtKlokke.Tid("2026-12-15 12:00");
        string S(string json) => Inntekter.Les(E(json)).Status(naa).Tekst;
        Assert.Equal("Venter på Lønn, ca. 20.", S("""{"ventes":[{"navn":"Lønn","dag":20,"belop":1}],"mottatt":[{"id":"1","dato":"2026-12-01","fast":true}]}"""));
        Assert.Equal("Lønn kommet 12. des.", S("""{"mottatt":[{"id":"1","dato":"2026-12-12","fast":true},{"id":"2","dato":"2026-12-14"}]}"""));
        Assert.Equal("Sist inntekt 14. des.", S("""{"mottatt":[{"id":"2","dato":"2026-12-14"}]}"""));
        Assert.Equal("Ingen inntekt ennå", S("{}"));
    }
}
