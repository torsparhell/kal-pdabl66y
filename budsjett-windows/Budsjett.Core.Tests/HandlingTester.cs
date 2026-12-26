using System.Text.Json.Nodes;
using static Budsjett.Core.Tests.Data;

namespace Budsjett.Core.Tests;

/// <summary>Handlingene som skriver, og angre for hver av dem.</summary>
public class HandlingTester
{
    [Fact]
    public async Task HeleTilbakebetalingenOgOppdatertSkyld()
    {
        using var r = new Rigg();
        r.Maned["skylder_buffer"] = new JsonObject { ["navn"] = "Felles skylder Buffer", ["kategori_id"] = "a", ["belop"] = 1000.5, ["fast"] = 0 };
        var l = await r.StartOgLast();
        await new KategoriSide(l, "a").Tilbakebetaling!.BetalHeleAsync();
        Assert.Equal(1100.5m, (decimal)Assert.Single(r.Nett.Av("fordel")).Body["belop"]!);
    }

    [Fact]
    public async Task KoblingFjernesForstNarAngretidenErUte()
    {
        using var r = new Rigg();
        r.Maned["koblinger"] = new JsonArray(new JsonObject { ["id"] = "b", ["aspsp"] = "Testbanken", ["status"] = "aktiv", ["gyldig_til"] = "2027-05-01T00:00:00Z", ["sist_synk"] = "2026-12-15T10:55:00Z" });
        var l = await r.StartOgLast();
        var s = new BankerSide(l);
        Assert.Equal("Sist hentet for 5 minutter siden", Assert.Single(s.Banker).SistHentet);
        s.Fjern(s.Banker[0].Kobling);
        Assert.Empty(s.Banker);
        l.Angre();
        Assert.Single(s.Banker);
        s.Fjern(s.Banker[0].Kobling);
        await r.AngretidenUt(l);
        Assert.Equal("b", (string?)Assert.Single(r.Nett.Av("kobling_slett")).Body["id"]);
    }

    [Fact]
    public async Task ReturFraBankenHenterTallene()
    {
        using var r = new Rigg();
        r.Nett.Svar["koble"] = _ => """{"url":"https://bank.example/start"}""";
        var l = await r.StartOgLast();
        var s = new KobleBank(l);
        await s.StartAsync("Testbanken");
        r.Maned["koblinger"] = new JsonArray(new JsonObject { ["id"] = "b", ["aspsp"] = "Testbanken", ["status"] = "aktiv" });
        await s.ReturAsync();
        Assert.Null(s.Kobler);
        Assert.Single(l.Oversikt!.Koblinger);
        await s.StartAsync("Testbanken");
        await s.AvbrytAsync();
        Assert.Null(s.Kobler);
    }

    [Fact]
    public async Task SkjulteKontoerKanVisesIgjen()
    {
        using var r = new Rigg();
        r.Nett.Svar["skjulte_kontoer"] = _ => """{"kontoer":[{"id":"9","navn":"Gammel"}]}""";
        var l = await r.StartOgLast();
        await l.HentSkjulteKontoerAsync();
        r.Nett.Svar["skjulte_kontoer"] = _ => """{"kontoer":[]}""";
        await l.VisKontoIgjenAsync(l.SkjulteKontoer[0]);
        var b = Assert.Single(r.Nett.Av("konto_lagre")).Body;
        Assert.Equal(("9", false), ((string?)b["id"], (bool)b["lukket"]!));
        Assert.Empty(l.SkjulteKontoer);
    }

    [Fact]
    public async Task GruppeOgNavn()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var s = new KategorierSide(l);
        Assert.True(await s.NyGruppeAsync(" Ferie "));
        Assert.False(await s.NyGruppeAsync(" "));
        var b = Assert.Single(r.Nett.Av("gruppe_lagre")).Body;
        Assert.Equal("Ferie", (string?)b["navn"]);
        Assert.NotNull(b["ny_id"]);
        var a = l.Kategorier.First(k => k.Id == "a");
        Assert.False(await s.EndreNavnAsync(a, new string('x', 25)));
        Assert.True(await s.EndreNavnAsync(a, "Dagligvarer"));
        b = Assert.Single(r.Nett.Av("kategori_lagre")).Body;
        Assert.Equal(("Dagligvarer", "husk"), ((string?)b["navn"], (string?)b["notat"]));
    }

    [Fact]
    public async Task GodkjenningKanAngres()
    {
        using var r = new Rigg();
        r.Transaksjoner.AddRange(new[] { Trans("1", -10, "a"), Trans("2", -10, "a", godkjent: true) });
        var l = await r.StartOgLast();
        var s = new TransaksjonsListe(l);
        await s.LastAsync();
        s.Godkjenn(new[] { "1", "2" });
        l.Angre();
        await r.AngretidenUt(l);
        Assert.Empty(r.Nett.Av("godkjenn"));
        s.Godkjenn(new[] { "1", "2" });
        await r.AngretidenUt(l);
        Assert.Contains("\"1\"", Assert.Single(r.Nett.Av("godkjenn")).Body["ids"]!.ToJsonString());
    }

    [Fact]
    public async Task LangtidsmalSlettesMedAngre()
    {
        using var r = new Rigg();
        r.Nett.Svar["plan"] = _ => """{"mal":[{"id":"m","navn":"Hytte","malbelop":100}]}""";
        var l = await r.StartOgLast();
        var s = new PlanSide(l);
        await s.LastAsync();
        s.Rediger(s.Mal[0]).Slett();
        Assert.Empty(s.Mal);
        l.Angre();
        Assert.Single(s.Mal);
        s.Rediger(s.Mal[0]).Slett();
        await r.AngretidenUt(l);
        Assert.Equal("m", (string?)Assert.Single(r.Nett.Av("langtidsmal_slett")).Body["id"]);
        Assert.Empty(r.Nett.Av("langtidsmal_lagre"));
    }

    [Fact]
    public async Task SlettFraSkjemaetLagrerIkkeEndringene()
    {
        using var r = new Rigg();
        r.Transaksjoner.Add(Trans("1", -10, "a", kilde: "manuell"));
        var l = await r.StartOgLast();
        var s = new TransaksjonsSkjema(l, T(r.Transaksjoner[0])) { Notat = "endret" };
        s.Slett();
        Assert.True(await s.LukkAsync());
        await r.AngretidenUt(l);
        Assert.Equal("transaksjon_slett", Assert.Single(r.Nett.Endringer).Handling);
    }

    [Fact]
    public async Task KoenSendesNarNettetErTilbake()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        await l.NettetErTilbakeAsync();
        Assert.Empty(r.Nett.Logg);
        r.UtenNett();
        await l.FordelAsync("a", 1);
        r.MedNett();
        await l.NettetErTilbakeAsync();
        Assert.Empty(l.Ko);
    }

    /// <summary>Som på Mac: en ny kategori lages bare med nett, og kjøpet blir stående der det er til den finnes.</summary>
    [Fact]
    public async Task NyKategoriKreverNett()
    {
        using var r = new Rigg();
        r.Transaksjoner.Add(Trans("1", -10));
        var l = await r.StartOgLast();
        var s = new Gjennomgang(l);
        await s.LastAsync();
        var t = s.Grupper[0].Transaksjoner[0];
        r.UtenNett();
        Assert.False(await s.NyKategoriAsync(t, "Hage", s.NyKategoriGrupper[0]));
        Assert.NotNull(l.Feil);
        Assert.Empty(l.Ko);
        Assert.Empty(r.Nett.Av("sett_kategori"));
        r.MedNett();
        r.Nett.Logg.Clear();
        Assert.True(await s.NyKategoriAsync(t, "Hage", s.NyKategoriGrupper[0]));
        Assert.Equal(new[] { "kategori_lagre", "sett_kategori" }, r.Nett.Endringer.Select(k => k.Handling));
    }

    [Fact]
    public async Task PengealderOgHistorikkUtenPunkter()
    {
        using var r = new Rigg();
        r.Maned["pengealder"] = 31;
        r.Nett.Svar["pengealder_historikk"] = _ => """{"alder":[{"maned":"2026-10-01","dager":12},{"maned":"tull","dager":1},{"maned":"2026-11-01"}]}""";
        var l = await r.StartOgLast();
        var s = new PengealderSide(l);
        await s.LastAsync();
        Assert.Equal((31, 12), (s.Naa, Assert.Single(s.Punkter!).Dager));
        r.UtenNett();
        var uten = new PengealderSide(l);
        await uten.LastAsync();
        Assert.Single(uten.Punkter!);
    }

    [Fact]
    public async Task EgenKategoriFraForslaget()
    {
        using var r = new Rigg();
        var t = Trans("1", -10, "a");
        t["detalj"] = "Blomster";
        t["forslag"] = new JsonObject { ["ny_kategori"] = "Blomster" };
        r.Transaksjoner.Add(t);
        var l = await r.StartOgLast();
        var s = new Gjennomgang(l);
        await s.LastAsync();
        var rad = s.Grupper[0].Transaksjoner[0];
        Assert.Equal("Gjør «Blomster» til egen kategori", Gjennomgang.SkillUtTekst(rad));
        Assert.True(await s.SkillUtAsync(rad));
        Assert.Equal("Blomster", (string?)Assert.Single(r.Nett.Av("skill_ut")).Body["navn"]);
    }

    /// <summary>Svarer serveren med noe helt annet, skal ingen skjerm velte.</summary>
    [Theory]
    [InlineData("{}")]
    [InlineData("[]")]
    [InlineData("null")]
    [InlineData("<html>nede</html>")]
    [InlineData("")]
    [InlineData("""{"maneder":7,"poster":"x","grupper":{},"transaksjoner":[1,null,{}],"mal":{},"regler":"x","banker":[{}],"alder":5,"planlagte":[{"id":1}],"mottatt":7,"undergrupper":[null]}""")]
    public async Task RareSvarVelterIngenting(string svar)
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        foreach (var h in Mellomlager.Lese.Concat(new[] { "banker", "flytt_forslag", "stempel" })) r.Nett.Svar[h] = _ => svar;
        foreach (var s in new Side[]
        {
            new BudsjettSide(l), new Sidemeny(l), new KategoriSide(l, "a"), new UndergrupperSide(l), new KategorierSide(l), new InntekterSide(l), new FramoverSide(l),
            new PrognoseSide(l, D("2027-02-01")), new TransaksjonsListe(l), new Gjennomgang(l), new PlanSide(l), new PengealderSide(l), new BankerSide(l), new KobleBank(l), new ReglerSide(l),
        })
        {
            await s.LastAsync();
            s.Dispose();
        }
        await l.Planlagte.HentAsync();
        await l.LastAsync();
        await Rigg.Ro(l);
        Assert.Equal(100000, l.Oversikt!.KlarTilFordeling);   // de siste gode tallene står
    }
}
