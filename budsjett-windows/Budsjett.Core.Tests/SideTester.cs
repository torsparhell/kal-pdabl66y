using System.Text.Json.Nodes;
using static Budsjett.Core.Tests.Data;

namespace Budsjett.Core.Tests;

public class SideTester
{
    // ---- Budsjett ----

    [Fact]
    public async Task KlarOgGruppene()
    {
        using var r = new Rigg();
        r.Maned = Oversikt(Kategori("a", 100, 30));
        r.Maned["grupper"]!.AsArray().Insert(0, new JsonObject { ["id"] = "kort", ["navn"] = "Kredittkortbetalinger", ["sortering"] = 0, ["kategorier"] = new JsonArray(Kategori("k")) });
        r.Maned["grupper"]!.AsArray().Add(new JsonObject { ["id"] = "tom", ["navn"] = "Tom", ["sortering"] = 2 });
        r.Maned["ukategorisert"] = 2;
        var l = await r.StartOgLast();
        var s = new BudsjettSide(l);
        Assert.Equal(("Klar til fordeling", N("1 000 kr"), Fargetone.Gronn, "2 uten kategori"), (s.KlarTittel, s.KlarBelop, s.KlarFarge, s.UtenKategoriTekst));
        Assert.Equal(new[] { ("Variable kostnader", true), ("Kredittkort", false) }, s.Rader.Select(g => (g.Navn, g.Utvidet)));
        Assert.Equal((N("100"), N("-30"), "70"), (s.Rader[0].Fordelt, s.Rader[0].Brukt, s.Rader[0].Tilgjengelig));

        // Raden er den samme etter ny henting, og foldingen huskes
        var rad = s.Rader[0].Kategorier[0];
        s.Veksle(s.Rader[0]);
        r.Maned["klar_til_fordeling"] = 0.4;
        r.Maned["grupper"]![1]!["kategorier"]![0]!["fordelt"] = 200;
        await l.LastAsync();
        Assert.Same(rad, s.Rader[0].Kategorier[0]);
        Assert.Equal(("200", "Alle kronene har en jobb"), (rad.Felt.Tekst, s.KlarTittel));
        Assert.Equal(new[] { false, false }, new BudsjettSide(l).Rader.Select(g => g.Utvidet));
        r.Maned["klar_til_fordeling"] = -10;
        await l.LastAsync();
        Assert.Equal(("Fordelt for mye", Fargetone.Oransje), (s.KlarTittel, s.KlarFarge));
    }

    [Fact]
    public async Task FordeltFeltet()
    {
        using var r = new Rigg();
        r.Maned = Oversikt(Kategori("a", 100.40m), Kategori("b"));
        var l = await r.StartOgLast();
        var felt = new BudsjettSide(l).Rader[0].Kategorier.Select(k => k.Felt).ToList();
        async Task Skriv(FordeltFelt f, string? t) { f.FaaFokus(); if (t != null) f.Tekst = t; await f.MistFokusAsync(); }
        await Skriv(felt[0], null);          // urørt: 40 øre går ikke tapt
        await Skriv(felt[0], "tull");
        await Skriv(felt[1], "");
        Assert.Empty(r.Nett.Av("fordel"));
        Assert.Equal(("100", "0"), (felt[0].Tekst, felt[1].Tekst));
        await Skriv(felt[0], "+500");
        Assert.Equal(600.4m, (decimal)r.Nett.Av("fordel")[0].Body["belop"]!);
        felt[1].FaaFokus();
        Assert.Equal("", felt[1].Tekst);
        felt[1].Tekst = "1 000,50";
        await felt[1].EnterAsync();
        await felt[1].MistFokusAsync();
        Assert.Equal(2, r.Nett.Av("fordel").Count);   // Enter og tap av fokus lagrer én gang
    }

    [Fact]
    public async Task ByttetManedMensHanSkriverLagresIRiktigManed()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var felt = new BudsjettSide(l).Rader[0].Kategorier[0].Felt;
        felt.FaaFokus();
        felt.Tekst = "700";
        _ = l.ByttManed(1);
        await Rigg.Ro(l);
        await felt.MistFokusAsync();
        var k = Assert.Single(r.Nett.Av("fordel"));
        Assert.Equal((700m, "2026-12-01"), ((decimal)k.Body["belop"]!, (string?)k.Body["maned"]));
    }

    [Fact]
    public async Task SidemenyenGruppererKontoene()
    {
        using var r = new Rigg();
        r.Maned["kontoer"] = new JsonArray(Konto("1", "Bruk", 100), Konto("2", "Kort", -40, "kredittkort"), Konto("3", "Hus", -1000, "lan", false));
        r.Maned["pengealder"] = 12;
        r.Maned["koblinger"] = new JsonArray(new JsonObject { ["id"] = "b", ["aspsp"] = "Testbanken", ["status"] = "utlopt" });
        r.Nett.Svar["skjulte_kontoer"] = _ => """{"kontoer":[{"id":"9","navn":"Gammel"}]}""";
        var l = r.Start();
        var s = new Sidemeny(l);
        await s.LastAsync();
        Assert.Equal(new[] { ("I budsjettet", "100"), ("Kredittkort", N("-40")), ("Utenfor budsjettet", N("-1 000")) }, s.Seksjoner.Select(x => (x.Tittel, x.Sum)));
        Assert.Equal((N("-940 kr"), "Uten 1 skjult konto", "Pengealder 12 dager"), (s.Nettoformue, s.SkjulteTekst, s.Pengealder));
        Assert.Equal("Testbanken: tilgangen har gått ut", Assert.Single(s.Bankvarsler).Tekst);
    }

    // ---- Kategorien ----

    [Fact]
    public async Task FordelKnappen()
    {
        using var r = new Rigg();
        var k = Kategori("a", 100, 300);
        k["mal_behov"] = 150;
        r.Maned = Oversikt(k);
        var l = await r.StartOgLast();
        var s = new KategoriSide(l, "a");
        Assert.Equal((30000, "Fordel 300"), (s.FordelBelop, s.FordelTekst));   // dekker forbruket, som er større enn målet
        k = Kategori("a", 100, 0);
        k["mal_behov"] = 150;
        r.Maned = Oversikt(k);
        await l.LastAsync();
        Assert.Equal(25000, s.FordelBelop);
        _ = l.ByttManed(-1);
        r.Klokke.Frem(TimeSpan.FromSeconds(1));
        await Rigg.Ro(l);
        Assert.True(s.ErFordelt);   // en måned som er over, fylles ikke opp til målet
    }

    [Fact]
    public async Task FordelingKanAngres()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var s = new KategoriSide(l, "a");
        Assert.False(await s.SkrivBelopAsync("tull"));
        Assert.Contains("«tull»", l.Feil);
        await s.SettFordeltAsync(25000);
        Assert.Equal("Kategori a: fordelt 250", l.AngreTilbud!.Tekst);
        l.Angre();
        await Rigg.Ro(l);
        Assert.Equal(new[] { 250m, 100m }, r.Nett.Av("fordel").Select(x => (decimal)x.Body["belop"]!));
    }

    [Fact]
    public async Task TilbakebetalingLeggerTilDetFaste()
    {
        using var r = new Rigg();
        r.Maned["skylder_buffer"] = new JsonObject { ["navn"] = "Felles skylder Buffer", ["kategori_id"] = "a", ["belop"] = 1000, ["fast"] = 400 };
        var l = await r.StartOgLast();
        var t = new KategoriSide(l, "a").Tilbakebetaling!;
        Assert.Equal(N("Månedens faste 300 kr fordeles i tillegg"), t.FastTekst!.Replace("fordeles", "fordeles"), ignoreWhiteSpaceDifferences: true);
        Assert.False(await t.BetalDelAsync("-5"));
        Assert.True(await t.BetalDelAsync("5000"));   // høyst det som skyldes
        Assert.Equal(1400m, (decimal)Assert.Single(r.Nett.Av("fordel")).Body["belop"]!);
        Assert.Null(new KategoriSide(l, "b").Tilbakebetaling);
    }

    [Fact]
    public async Task KjopeneIKategorienKanFlyttes()
    {
        using var r = new Rigg();
        var delt = Trans("3", -90);
        delt["deler"] = new JsonArray(Del("a", -60), Del("b", -30));
        r.Transaksjoner.AddRange(new[] { Trans("1", -10, "a"), Trans("2", 20, "a"), delt, Trans("4", -5, "a", "2026-10-01"), Trans("5", -6, "a", "2026-11-09") });
        r.Nett.Svar["flytt_forslag"] = _ => """{"forslag":{"1":"b","2":7}}""";
        var l = await r.StartOgLast();
        var s = new KategoriSide(l, "a");
        await s.LastAsync();
        Assert.Equal(new[] { ("1", "10", null), ("2", "+20", null), ("3", "60", "av 90") }, s.Kjop.Select(k => (k.Transaksjon.Id, k.BelopTekst, k.AvTekst)));
        Assert.Equal("Kategori b", s.Kjop[0].Forslag!.Navn);
        Assert.Equal(new[] { "November 2026", "Oktober 2026" }, s.Eldre.Select(m => m.Navn));
        Assert.False(s.FinnesEldre);

        r.Nett.Feil = (h, _) => h == "sett_kategori" ? FalskSupabase.Status(400, "Nei") : null;
        await s.FlyttAsync(new[] { "1", "3" }, "b");
        Assert.Equal(3, s.Kjop.Count);   // serveren sa nei: tilbake i lista
        Assert.Equal("""["1"]""", r.Nett.Av("sett_kategori")[0].Body["ids"]!.ToJsonString());   // det delte sendes ikke
        r.MedNett();
        await s.FlyttAsync(new[] { "1" }, "b");
        Assert.Equal(2, s.Kjop.Count);
        Assert.Equal("Flyttet til Kategori b", l.AngreTilbud!.Tekst);
    }

    [Fact]
    public async Task MaletBeholderOreOgKanIkkeSlettesVedEnFeil()
    {
        using var r = new Rigg();
        var a = r.Kategorier["kategorier"]![1]!.AsObject();
        a["mal_type"] = "manedlig";
        a["mal_belop"] = 499.50;
        var l = await r.StartOgLast();
        var s = new KategoriSide(l, "a");
        Assert.Equal(("manedlig", "500"), (s.Mal.Type, s.Mal.BelopTekst));
        s.Mal.Type = "saldo";
        Assert.True(await s.Mal.LagreAsync());
        Assert.Equal(("saldo", 499.5m), ((string?)r.Nett.Av("kategori_lagre")[0].Body["mal_type"], (decimal)r.Nett.Av("kategori_lagre")[0].Body["mal_belop"]!));
        s.Mal.BelopTekst = "tull";
        Assert.False(await s.Mal.LagreAsync());
        s.Dispose();
        await Rigg.Ro(l);
        Assert.Single(r.Nett.Av("kategori_lagre"));

        s = new KategoriSide(l, "a");
        s.Mal.Type = "ingen";
        s.Dispose();   // lagres når siden lukkes
        await Rigg.Ro(l);
        Assert.Null(r.Nett.Av("kategori_lagre")[1].Body["mal_type"]);
    }

    [Fact]
    public async Task FlyttSkjemaetFlytterEnGang()
    {
        using var r = new Rigg();
        r.Maned = Oversikt(Kategori("a", 0, 30.5m), Kategori("b", 100));
        var l = await r.StartOgLast();
        var f = new KategoriSide(l, "a").Flytt;
        f.BrukOverforbruk();
        Assert.Equal("30,50", f.BelopTekst);
        f.Annen = "b";
        await Task.WhenAll(f.FlyttAsync(), f.FlyttAsync());
        var b = Assert.Single(r.Nett.Av("flytt")).Body;
        Assert.Equal((30.5m, "b", "a"), ((decimal)b["belop"]!, (string?)b["fra_kategori_id"], (string?)b["til_kategori_id"]));
        f.HentHit = false;
        f.Annen = FlyttSkjema.Klar;
        f.BelopTekst = "10";
        await f.FlyttAsync();
        b = r.Nett.Av("flytt")[1].Body;
        Assert.True(b.ContainsKey("til_kategori_id"));
        Assert.Null(b["til_kategori_id"]);
    }

    // ---- Transaksjoner ----

    [Fact]
    public async Task ListaHenterAlleSiderOgSorterer()
    {
        using var r = new Rigg();
        for (var i = 0; i < 1001; i++) r.Transaksjoner.Add(Trans("t" + i, -i, "a", kilde: i == 5 ? "manuell" : "bank"));
        var l = await r.StartOgLast();
        var s = new TransaksjonsListe(l, "k1");
        await s.LastAsync();
        Assert.Equal(1001, s.Rader.Count);
        Assert.Equal(new[] { 0, 1000 }, r.Nett.Av("transaksjoner").Select(k => (int)k.Body["offset"]!));
        s.Sorter(Sorteringsfelt.Belop);
        Assert.Equal("t0", s.Rader[0].Id);
        s.Sorter(Sorteringsfelt.Belop);
        Assert.Equal("t1000", s.Rader[0].Id);
        Assert.False(s.Slett(new[] { "t1" }));   // fra banken
        Assert.True(s.Slett(new[] { "t1", "t5" }));
        Assert.DoesNotContain(s.Rader, t => t.Id == "t5");
        Assert.Contains(s.Rader, t => t.Id == "t1");
        l.Angre();
        await Rigg.Ro(l);
        Assert.Contains(s.Rader, t => t.Id == "t5");
        // Feilet hentingen, beholdes lista
        r.Nett.Feil = (h, _) => h == "transaksjoner" ? FalskSupabase.Status(500) : null;
        await s.LastAsync();
        Assert.Equal(1001, s.Rader.Count);
    }

    [Fact]
    public async Task SokVenterTilHanErFerdigMedASkrive()
    {
        using var r = new Rigg();
        r.Transaksjoner.AddRange(new[] { Trans("1", -1, motpart: "Kaffebaren"), Trans("2", -1) });
        var l = await r.StartOgLast();
        var s = new TransaksjonsListe(l);
        s.Sok = "ka";
        s.Sok = "kaffe";
        r.Klokke.Frem(TimeSpan.FromMilliseconds(400));
        await Rigg.Ro(l);
        Assert.Equal("kaffe", (string?)Assert.Single(r.Nett.Av("transaksjoner")).Body["sok"]);
        Assert.Equal("1", Assert.Single(s.Rader).Id);
    }

    [Fact]
    public async Task AvstemmingOgKategoriIRaden()
    {
        using var r = new Rigg();
        r.Maned["kontoer"]![0]!["saldo_bank"] = 4999.25;
        r.Transaksjoner.Add(Trans("1", -10));
        var l = await r.StartOgLast();
        var s = new TransaksjonsListe(l, "k1");
        await s.LastAsync();
        Assert.Equal(("4999,25", Fargetone.Oransje), (s.AvstemForslag, s.IBankenFarge));
        Assert.False(await s.AvstemAsync("x"));
        Assert.True(await s.AvstemAsync("4 999,25"));
        Assert.Equal(4999.25m, (decimal)Assert.Single(r.Nett.Av("avstem")).Body["saldo"]!);
        r.UtenNett();
        await s.SettKategoriAsync(new[] { "1" }, "b");
        Assert.Equal(("Kategori b", true), (s.Rader[0].Kategori, s.Rader[0].Godkjent));
    }

    // ---- Til gjennomgang ----

    private static Rigg Innboks()
    {
        var r = new Rigg();
        JsonObject Med(JsonObject o, string felt, JsonNode v) { o[felt] = v; return o; }
        r.Transaksjoner.AddRange(new[]
        {
            Trans("1", -10, "a"), Trans("2", -20, "a", "2026-12-06"), Med(Trans("3", -30, "b"), "detalj", "Kiosk"),
            Trans("4", -40), Med(Trans("5", -50), "overforing_konto_id", "k2"), Med(Trans("6", -60), "deler", new JsonArray(Del("a", -20), Del("b", -40))),
            Med(Med(Trans("7", -300, "a", godkjent: true), "venter_faktura", true), "deler", new JsonArray(Del("a", -100), Del("b", -200))),
        });
        return r;
    }

    [Fact]
    public async Task GjennomgangenGruppererOgHopperIkke()
    {
        using var r = Innboks();
        var l = await r.StartOgLast();
        var s = new Gjennomgang(l);
        await s.LastAsync();
        Assert.Equal("Trenger kategori", s.Grupper[0].Tittel);
        Assert.Equal("Kategori a", s.Grupper[1].Tittel);
        Assert.Equal(new[] { "2", "1" }, s.Grupper[1].Transaksjoner.Select(t => t.Id));
        Assert.Equal(new[] { "Kategori b · Kiosk", "Overføringer · Mellom egne kontoer", "Splittet" }, s.Grupper.Skip(2).Select(g => g.Tittel).Order());
        Assert.False(s.Grupper[0].KanGodtas);
        Assert.Equal("6 transaksjoner", s.Undertittel);
        var f = Assert.Single(s.VenterPaFaktura);
        Assert.Equal(new[] { ("Kategori b", "67 %"), ("Kategori a", "33 %") }, f.Deler.Select(d => (d.Kategori, d.Prosent)));

        var for_ = s.Grupper.Select(g => g.Id).ToList();
        r.Transaksjoner.AddRange(new[] { Trans("8", -1, "b"), Trans("9", -1, "b"), Trans("10", -1, "b") });
        await s.LastAsync();
        Assert.Equal(for_, s.Grupper.Select(g => g.Id).Take(5));   // den nye, største gruppen kommer sist
    }

    [Fact]
    public async Task GodtaMedAngre()
    {
        using var r = Innboks();
        var l = await r.StartOgLast();
        var s = new Gjennomgang(l);
        await s.LastAsync();
        s.Valgte.UnionWith(new[] { "1", "4", "5" });
        s.GodtaValgte();
        Assert.Equal("2 forslag godtatt", l.AngreTilbud!.Tekst);
        Assert.Equal(4, s.Grupper.Sum(g => g.Transaksjoner.Count));
        l.Angre();
        await Rigg.Ro(l);
        Assert.Equal(6, s.Grupper.Sum(g => g.Transaksjoner.Count));
        s.GodtaAlle();
        await r.AngretidenUt(l);
        Assert.Equal(5, Assert.Single(r.Nett.Av("godkjenn")).Body["ids"]!.AsArray().Count);
        s.Valgte.Clear();
        s.Valgte.Add("4");
        await s.LastAsync();
        Assert.Contains("4", s.Valgte);   // en merket rad uten kategori forblir merket
    }

    [Fact]
    public async Task KategoriOverforingOgNyKategoriFraGjennomgangen()
    {
        using var r = Innboks();
        r.Transaksjoner[3]["flagg"] = "viktig";
        var l = await r.StartOgLast();
        var s = new Gjennomgang(l) { Husk = true };
        await s.LastAsync();
        await s.SettKategoriAsync(new[] { "1" }, "b");
        var b = Assert.Single(r.Nett.Av("sett_kategori")).Body;
        Assert.Equal((true, "Butikken"), ((bool)b["husk"]!, (string?)b["motpart"]));
        await s.SettKategoriAsync(new[] { "2", "3" }, "b");
        Assert.False(r.Nett.Av("sett_kategori")[1].Body.ContainsKey("husk"));
        var fire = s.Grupper[0].Transaksjoner[0];
        await s.SettOverforingAsync(fire, "k2");
        b = Assert.Single(r.Nett.Av("transaksjon_lagre")).Body;
        Assert.Equal(("k2", "viktig", "KJØP 4"), ((string?)b["overforing_konto_id"], (string?)b["flagg"], (string?)b["tekst"]));
        var g = Assert.Single(s.NyKategoriGrupper);
        Assert.False(await s.NyKategoriAsync(fire, new string('x', 25), g));
        Assert.True(await s.NyKategoriAsync(fire, "Hage", g));
        Assert.Equal((string?)r.Nett.Av("kategori_lagre")[0].Body["ny_id"], (string?)r.Nett.Av("sett_kategori")[^1].Body["kategori_id"]);
    }

    // ---- Framover, inntekter og bank ----

    /// <summary>Tor 26.12.2026: forklaring på beløpet, og spørsmål når kategorien har egne beløp måned for måned.</summary>
    [Fact]
    public async Task EgneBelopPerManedSporrOgKanAngres()
    {
        using var r = new Rigg();
        r.Nett.Svar["prognose"] = _ => """
            {"maneder":[{"maned":"2027-07-01","inn":1000,"inn_grunn":"Lønn","ut":-250,"til_overs":0,"samlet":0,"poster":[
              {"id":"s","navn":"Strøm","gruppe":"G","belop":2250,"kilde":"beregnet","grunn":"Regnet av regningene."},
              {"id":"t","navn":"Trening","gruppe":"G","belop":0,"kilde":"inn","fast_inn":1500,"spart":14828},
              {"id":"g","navn":"Tilbake","gruppe":"G","belop":-2500,"kilde":"videre","som_inntekt":true,"gjeld_rest":10892}]}],
             "egne":{"s":[{"maned":"2027-06-01","belop":2650},{"maned":"2027-07-01","belop":2250},{"maned":"2028-01-01","belop":1}]}}
            """;
        r.Nett.Svar["prognose_historikk"] = _ => """{"rader":[]}""";
        r.Nett.Svar["prognose_sett"] = _ => """{"ok":true,"forrige":[{"maned":"2027-07-01","belop":2250,"grunn":"g"}]}""";
        r.Nett.Svar["prognose_tilbake"] = _ => """{"ok":true}""";
        var l = await r.StartOgLast();
        var s = new PrognoseSide(l, D("2027-07-01"));
        await s.LastAsync();
        static string M(string? t) => t!.Replace('\u00a0', ' ');
        Assert.Equal(("eget beløp i juli", "Regnet av regningene."), (s.Grupper[0].Rader[0].Undertekst, s.Grupper[0].Rader[0].Grunn));
        Assert.Equal("1 500 inn i måneden · 14 828 spart", M(s.Grupper[0].Rader[1].Undertekst));
        Assert.Equal(("2 500", "10 892 igjen av gjelden etterpå"), (M(s.AndreInn.Single().BelopTekst), M(s.AndreInn.Single().Undertekst)));
        Assert.Equal((2, "2 250"), (s.Grupper[0].Rader.Count, M(s.Utgifter)));

        async Task Skriv(string belop)
        {
            await s.RedigerAsync(s.Grupper[0].Rader[0]);
            s.Tekst = belop;
            await s.LagreAsync();
        }
        await Skriv("2600");
        Assert.Empty(r.Nett.Av("prognose_sett"));
        Assert.Equal(("Endre bare juli til 2 600", "Behold 2 250"), (M(s.Venter!.BareTekst), M(s.Venter.BeholdTekst)));
        Assert.Equal(new[] { ("jun", "2 650", false), ("jul", "2 600", true) }, s.Venter.Maneder.Select(m => (m.Maned, M(m.Belop), m.Denne)));
        await s.VelgAsync(null);
        Assert.Empty(r.Nett.Av("prognose_sett"));
        await Skriv("2600");
        await s.VelgAsync("framover");
        Assert.Equal("framover", (string?)r.Nett.Av("prognose_sett").Single().Body["gjelder"]);
        await l.AngreAsync();
        var t = Assert.Single(r.Nett.Av("prognose_tilbake")).Body;
        Assert.Equal(("s", 1), ((string?)t["kategori_id"], t["rader"]!.AsArray().Count));

        await s.RedigerAsync(s.Grupper[0].Rader[0]);
        s.Tekst = "2700";
        s.Dispose();   // siden lukkes mens han skriver: gjelder bare måneden
        await Rigg.Ro(l);
        Assert.Equal("bare", (string?)r.Nett.Av("prognose_sett")[^1].Body["gjelder"]);
    }

    [Fact]
    public async Task PrognosenEndresOgSettesTilbake()
    {
        using var r = new Rigg();
        r.Nett.Svar["prognose"] = _ => """
            {"maneder":[{"maned":"2027-01-01"},{"maned":"2027-02-01","inn":1000,"ut":1200,"til_overs":-200,"samlet":50,"poster":[
              {"id":"a","navn":"Mat","gruppe":"G2","belop":500,"kilde":"snitt"},{"id":"b","navn":"Ferie","gruppe":"G1","belop":700,"kilde":"endret","mal_belop":5000,"spart":1200},
              {"id":"c","navn":"Hus","gruppe":"G2","belop":1,"kilde":"fordelt"}]}]}
            """;
        r.Nett.Svar["prognose_historikk"] = _ => """{"turer":true,"rader":[]}""";
        var l = await r.StartOgLast();
        var s = new PrognoseSide(l, D("2027-02-01"));
        await s.LastAsync();
        Assert.Equal((N("-200 kr"), Fargetone.Oransje), (s.TilOvers, s.TilOversFarge));
        Assert.Equal(new[] { "G2", "G1" }, s.Grupper.Select(g => g.Navn));
        Assert.Equal(new[] { "snitt 12 md", "fordelt" }, s.Grupper[0].Rader.Select(x => x.Undertekst));
        Assert.Equal(N("spart 1 200 av 5 000").Replace('\u00a0', ' '), s.Grupper[1].Rader[0].Undertekst!.Replace('\u00a0', ' '));
        Assert.False(s.Grupper[0].Rader[1].KanEndres);

        await s.RedigerAsync(s.Grupper[0].Rader[0]);
        Assert.Equal("Ingen turer ført ennå", s.TomTekst);
        await s.LagreAsync();   // urørt
        await s.RedigerAsync(s.Grupper[0].Rader[0]);
        s.Tekst = "-5";
        await s.LagreAsync();
        Assert.Empty(r.Nett.Av("prognose_sett"));
        await s.RedigerAsync(s.Inntekt!);
        s.Tekst = "2 000";
        await s.LagreAsync();
        await s.TilbakeTilForslagAsync(s.Grupper[1].Rader[0]);
        var k = r.Nett.Av("prognose_sett");
        Assert.Equal("""{"maned":"2027-02-01","belop":2000}""", k[0].Body.ToJsonString().Replace("2000.00", "2000"));
        Assert.Equal("""{"maned":"2027-02-01","belop":null,"kategori_id":"b"}""", k[1].Body.ToJsonString());
        var f = new FramoverSide(l);
        await f.LastAsync();
        Assert.Equal("2027-12-01", (string?)r.Nett.Av("prognose")[^1].Body["til"]);
        Assert.Equal(2, f.Maneder.Count);
    }

    [Fact]
    public async Task InntektKanTasMed()
    {
        using var r = new Rigg();
        r.Nett.Svar["inntekter"] = _ => """{"mottatt":[{"id":"1","navn":"Lønn","dato":"2026-12-12","belop":100.6,"fast":true}],"ikke_med":[{"id":"2","navn":"Refusjon","dato":"2026-12-01","belop":5}]}""";
        var l = await r.StartOgLast();
        var s = new InntekterSide(l);
        await s.LastAsync();
        Assert.Equal((N("101 kr"), "Inntekter desember 2026", "12. des. · tatt med", 2), (s.Sum, s.Tittel, s.Undertekst(s.Faste[0]), s.IBanken.Count));
        await s.TaMedAsync(s.Data!.IkkeMed[0]);
        Assert.Equal("inn", (string?)r.Nett.Av("sett_kategori")[0].Body["kategori_id"]);
        l.Angre();
        await Rigg.Ro(l);
        Assert.Null(r.Nett.Av("sett_kategori")[1].Body["kategori_id"]);
        Assert.Empty(s.ForrigeManed().IBanken);
    }

    [Fact]
    public async Task BankkoblingApnerBareHttps()
    {
        using var r = new Rigg();
        r.Nett.Svar["banker"] = _ => """{"banker":[{"navn":"Aaa Bank"},{"navn":"Nordea","maks_dager":180},{"navn":"DNB","beta":true}]}""";
        r.Nett.Svar["koble"] = _ => """{"url":"https://bank.example/start"}""";
        var l = await r.StartOgLast();
        var s = new KobleBank(l);
        await s.LastAsync();
        Assert.Equal(new[] { "Nordea", "DNB", "Aaa Bank" }, s.Banker.Select(b => b.Navn));
        var koblet = 0;
        s.Koblet += (_, _) => koblet++;
        Assert.Equal("https://bank.example/start", (await s.StartAsync("Nordea"))!.ToString());
        Assert.Equal(180, (int)r.Nett.Av("koble")[0].Body["maks_dager"]!);
        await s.VinduFikkFokusAsync();
        Assert.Equal((0, "Nordea"), (koblet, s.Kobler));   // ikke fullført ennå
        r.Maned["koblinger"] = new JsonArray(new JsonObject { ["id"] = "b", ["aspsp"] = "Nordea", ["status"] = "aktiv", ["gyldig_til"] = "2027-06-01T00:00:00Z" });
        await s.VinduFikkFokusAsync();
        Assert.Equal((1, null), (koblet, s.Kobler));
        r.Nett.Svar["koble"] = _ => """{"url":"file:///c:/windows/system32/calc.exe"}""";
        Assert.Null(await s.StartAsync("DNB"));
        Assert.NotNull(l.Feil);
        Assert.Null(s.Kobler);
    }

    [Theory]
    [InlineData("budsjett://koblet", true)]
    [InlineData("budsjett://koblet/", true)]
    [InlineData("budsjett://koblet?x=1", true)]
    [InlineData("budsjett://slett", false)]
    [InlineData("https://koblet", false)]
    [InlineData("budsjett:koblet", false)]
    [InlineData("", false)]
    [InlineData(null, false)]
    public void Returadressen(string? adresse, bool ok) => Assert.Equal(ok, KobleBank.ErRetur(adresse));

    [Fact]
    public async Task ReglerOgUndergrupper()
    {
        using var r = new Rigg();
        r.Nett.Svar["regler"] = _ => """{"regler":[{"id":"1","monster":"kiosk"},{"id":"2","monster":"tog","kategori":"Reise"}]}""";
        r.Nett.Svar["undergrupper"] = _ => """{"undergrupper":[{"detalj":"Blomster","antall":3,"sum":900,"snitt_mnd":300}]}""";
        var l = await r.StartOgLast();
        var s = new ReglerSide(l);
        await s.LastAsync();
        s.Slett(new[] { "1" });
        Assert.Equal("2", Assert.Single(s.Regler).Id);
        l.Angre();
        await Rigg.Ro(l);
        Assert.Equal(2, s.Regler.Count);
        var u = new UndergrupperSide(l);
        await u.LastAsync();
        Assert.Equal(N("3 stk · ca. 300 kr i måneden").Replace('\u00a0', ' '), u.Grupper[0].Tekst.Replace('\u00a0', ' '));
        r.UtenNett();
        Assert.False(await u.SkillUtAsync(u.Grupper[0], ""));
        Assert.Single(u.Grupper);
        Assert.Empty(l.Ko);   // aldri i kø
    }
}
