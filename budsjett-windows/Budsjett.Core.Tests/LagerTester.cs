using System.Text.Json.Nodes;
using Felles.Core;
using static Budsjett.Core.Tests.Data;

namespace Budsjett.Core.Tests;

public class LagerTester
{
    [Fact]
    public async Task UtenNettRegnesDetMedEnGangOgSendesSenere()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.UtenNett();
        Assert.True(await l.FordelAsync("a", 30000));
        Assert.Equal(80000, l.Oversikt!.KlarTilFordeling);
        Assert.Equal("fordel", Assert.Single(r.KoPaDisk).Handling);
        Assert.Equal("Uten nett – endringer venter", l.FrakobletTekst);

        // Etter omstart: køen ligger oppå de lagrede tallene
        var ny = r.Start();
        Assert.Equal(80000, ny.Oversikt!.KlarTilFordeling);
        r.MedNett();
        r.Nett.Logg.Clear();
        await ny.LastAsync();
        Assert.Empty(ny.Ko);
        Assert.Empty(r.KoPaDisk);
        var k = Assert.Single(r.Nett.Av("fordel"));
        Assert.Equal((300m, "2026-12-01"), ((decimal)k.Body["belop"]!, (string?)k.Body["maned"]));
        Assert.Equal("fordel", r.Nett.Logg[0].Handling);   // før tallene hentes
        Assert.Null(ny.FrakobletTekst);
    }

    [Fact]
    public async Task FlyttingSomKanHaGattGjennomSendesIkkeToGanger()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.Nett.Feil = (h, _) => h == "flytt" ? FalskSupabase.Tidsavbrudd() : null;
        Assert.False(await l.FlyttAsync("a", "b", 1000));
        Assert.Empty(l.Ko);
        Assert.Single(r.Nett.Av("flytt"));
        Assert.Contains("kanskje lagret", l.Feil);
        // Nådde den aldri serveren, er det trygt å vente
        r.UtenNett();
        Assert.True(await l.FlyttAsync("a", "b", 1000));
        Assert.Equal("flytt", Assert.Single(l.Ko).Handling);
        Assert.Equal(1000, l.Oversikt!.Kategori("b")!.Tilgjengelig);
    }

    [Fact]
    public async Task FordelingKanTryggtGjentas()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.Nett.Feil = (_, _) => FalskSupabase.Tidsavbrudd();
        await l.FordelAsync("a", 30000);
        Assert.Equal("fordel", Assert.Single(l.Ko).Handling);
        Assert.True(Lager.KanIkkeGjentas("flytt", new()));
        Assert.True(Lager.KanIkkeGjentas("transaksjon_lagre", new()));
        Assert.False(Lager.KanIkkeGjentas("transaksjon_lagre", new() { ["ny_id"] = "x" }));
        Assert.False(Lager.KanIkkeGjentas("transaksjon_lagre", new() { ["id"] = "x" }));
    }

    [Fact]
    public async Task ServerfeilBeholderOgAvvistTasUt()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.UtenNett();
        await l.FordelAsync("a", 30000);
        await l.FordelAsync("b", 5000);
        r.Nett.Feil = (_, _) => FalskSupabase.Status(503);
        await l.SendKoAsync();
        Assert.Equal((2, 1), (l.Ko.Count, l.Ko[0].Forsok));
        r.Nett.Feil = (_, _) => FalskSupabase.Status(400, "Ukjent kategori");
        await l.SendKoAsync();
        Assert.Empty(l.Ko);
        Assert.Contains("Ukjent kategori", l.Feil);
        Assert.Contains("400", l.FeilKode);
    }

    [Fact]
    public async Task EndringSomFeilerGangPaGangSlipperDeAndreForbi()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.Nett.Feil = (h, b) => h == "fordel" && (string?)b["kategori_id"] == "a" ? FalskSupabase.Status(500) : null;
        await l.FordelAsync("a", 30000);
        await l.FordelAsync("b", 5000);
        for (var i = 0; i < 8; i++) await l.SendKoAsync();
        Assert.Equal("a", (string?)Assert.Single(r.KoPaDisk).Body["kategori_id"]);
        Assert.Contains(r.Nett.Av("fordel"), k => (string?)k.Body["kategori_id"] == "b");
        Assert.StartsWith("Serveren hadde en feil, så en endring venter", l.Feil);
        r.MedNett();
        await l.LastAsync();
        Assert.Empty(l.Ko);
    }

    [Fact]
    public async Task UtgattInnloggingBeholderEndringen()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.Nett.Feil = (_, _) => FalskSupabase.Status(401);
        Assert.True(await l.FordelAsync("a", 30000));
        Assert.False(l.Innlogget);
        Assert.Single(r.KoPaDisk);
        Assert.Null(l.Feil);
        r.MedNett();
        Assert.True(await l.LoggInnAsync(" Test@Example.com ", "x"));
        Assert.Empty(l.Ko);
        Assert.Equal("test@example.com", r.Innstillinger().Verdi.Epost);
    }

    [Fact]
    public async Task EndringenLiggerTilKodenErGodtatt()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.Nett.Feil = (_, _) => FalskSupabase.Status(401);
        await l.FordelAsync("a", 30000);
        r.MedNett();
        r.Nett.ErInnlogget = false;
        r.Nett.KodeApp = true;
        r.Nett.Logg.Clear();
        Assert.False(await l.LoggInnAsync("test@example.com", "x"));
        Assert.Null(l.Feil);
        Assert.True(l.VenterPaaKode);
        await Assert.ThrowsAsync<SupabaseFeil>(() => l.BekreftKodeAsync("999999"));
        Assert.False(l.Innlogget);
        Assert.Single(r.KoPaDisk);
        Assert.Empty(r.Nett.Logg);
        await l.BekreftKodeAsync("123456");
        Assert.True(l.Innlogget);
        Assert.Empty(l.Ko);
        Assert.Single(r.Nett.Av("fordel"));
    }

    [Fact]
    public async Task FeilPassordOgUtenNettVedInnlogging()
    {
        using var r = new Rigg();
        r.Nett.ErInnlogget = false;
        var l = r.Start();
        r.Nett.Feil = (_, _) => FalskSupabase.Status(400);
        Assert.False(await l.LoggInnAsync("a@example.com", "x"));
        Assert.Equal("Feil e-post eller passord.", l.Feil);
        r.UtenNett();
        Assert.False(await l.LoggInnAsync("a@example.com", "x"));
        Assert.NotEqual("Feil e-post eller passord.", l.Feil);
        Assert.False(l.Innlogget);
    }

    [Fact]
    public async Task LoggUtVenterPaKoenOgTommerAlt()
    {
        using var r = new Rigg();
        r.Transaksjoner.Add(Trans("1", -10));
        var l = await r.StartOgLast();
        r.UtenNett();
        await l.FordelAsync("a", 30000);
        await l.LoggUtNarKoErSendtAsync();
        Assert.True(l.Innlogget);
        r.MedNett();
        await l.LastAsync();
        Assert.False(l.Innlogget);
        Assert.Null(l.Oversikt);
        Assert.Empty(Directory.EnumerateFiles(Path.Combine(r.Mappe, "mellomlager")));
        Assert.Empty(r.KoPaDisk);
    }

    // ---- Måneden ----

    [Fact]
    public void ApnerIDenNyeManedenEtterManedsskiftet()
    {
        using var r = new Rigg();
        var l = r.Start();
        Assert.Equal(D("2026-12-01"), l.Maned);
        _ = l.ByttManed(1);
        _ = l.ByttManed(-1);
        r.Klokke.Sett("2027-01-01 00:01");
        Assert.Equal(D("2027-01-01"), r.Start().Maned);
        _ = r.Start().ByttManed(-3);
        r.Klokke.Sett("2027-02-01 08:00");
        Assert.Equal(D("2026-10-01"), r.Start().Maned);   // en eldre måned han bladde til, huskes
    }

    [Fact]
    public async Task StarAppenApenOverManedsskiftetFolgerDenMed()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        await l.FramkomstAsync();
        Assert.Empty(r.Nett.Logg);   // nettopp hentet
        r.Klokke.Sett("2027-01-01 08:00");
        await l.FramkomstAsync();
        Assert.Equal(D("2027-01-01"), l.Oversikt!.Maned);
        Assert.Single(r.Nett.Av("planlagte_kjor"));
    }

    [Fact]
    public async Task SvarForForrigeManedForkastes()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var port = new TaskCompletionSource();
        r.Nett.Vent = h => h == "oversikt" && r.Nett.Av("oversikt").Count == 1 ? port.Task : null;
        var treg = l.LastAsync();
        var bytt = l.ByttManed(1);
        r.Klokke.Frem(TimeSpan.FromSeconds(1));
        await bytt;
        port.SetResult();
        await treg;
        Assert.Equal((D("2027-01-01"), D("2027-01-01")), (l.Maned, l.Oversikt!.Maned));
    }

    [Fact]
    public async Task FordelingMedTallFraFeilManedLagresIkke()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        _ = l.ByttManed(1);
        Assert.False(await l.FordelAsync("a", 1));
        Assert.Empty(r.Nett.Av("fordel"));
        Assert.True(await l.FordelAsync("a", 100, D("2026-12-01")));
        Assert.Equal("2026-12-01", (string?)Assert.Single(r.Nett.Av("fordel")).Body["maned"]);
    }

    // ---- Hele måneden ----

    [Fact]
    public async Task Snitt12OkerBare()
    {
        using var r = new Rigg();
        JsonObject K(string id, decimal fordelt, decimal snitt) { var k = Kategori(id, fordelt); k["snitt12"] = snitt; return k; }
        r.Maned = Oversikt(K("lavt", 100, 250.4m), K("hoyt", 500, 250), K("trukket", -100, 250), K("likt", 250, 250.3m), K("null", 0, 0));
        var l = await r.StartOgLast();
        await l.FordelSnitt12Async();
        Assert.Equal("""{"lavt":250.4}""", Assert.Single(r.Nett.Av("fordel_flere")).Body["belop"]!.ToJsonString());
    }

    [Fact]
    public async Task HurtigvalgeneSenderRiktigModus()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        foreach (var v in Enum.GetValues<Autofordeling>()) await l.AutoFordelAsync(v);
        Assert.Equal(new[] { "mal", "forrige", "brukt_forrige" }, r.Nett.Av("auto_fordel").Select(k => (string?)k.Body["modus"]));
    }

    [Fact]
    public async Task NullstillKanAngresOgSierIkkeNullstiltVedFeil()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.Nett.Feil = (h, _) => h == "auto_fordel" ? FalskSupabase.Status(400, "Nei") : null;
        await l.NullstillMedAngreAsync();
        Assert.Null(l.AngreTilbud);
        Assert.NotNull(l.Feil);
        r.MedNett();
        await l.NullstillMedAngreAsync();
        Assert.Equal("Fordelingen for desember 2026 er nullstilt", l.AngreTilbud!.Tekst);
        l.Angre();
        await Rigg.Ro(l);
        Assert.Equal("""{"a":100}""", Assert.Single(r.Nett.Av("fordel_flere")).Body["belop"]!.ToJsonString().Replace("100.00", "100"));
    }

    [Fact]
    public async Task FordelSmartLeggesAldriIKo()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.Nett.Feil = (h, _) => h == "fordel_smart" ? FalskSupabase.UtenNett() : null;
        await l.FordelSmartAsync();
        Assert.Empty(l.Ko);
        Assert.True(l.KanProveIgjen);
        r.MedNett();
        await l.ProvIgjenAsync();
        Assert.Equal("Desember 2026 er fordelt", l.AngreTilbud!.Tekst);
        Assert.Null(l.Feil);
    }

    // ---- Angre ----

    [Fact]
    public async Task AngretSlettingSendesAldri()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        l.SlettMedAngre(new[] { "1", "2" });
        Assert.Equal("2 transaksjoner er slettet", l.AngreTilbud!.Tekst);
        Assert.True(l.ErSlettet("1"));
        l.Angre();
        await r.AngretidenUt(l);
        Assert.False(l.ErSlettet("1"));
        Assert.Empty(r.Nett.Endringer);
    }

    [Fact]
    public async Task NyttTilbudFullforerDetForrigeOgTidenFullforerResten()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        l.SlettMedAngre(new[] { "1" });
        r.Klokke.Frem(TimeSpan.FromSeconds(5));
        l.SlettMedAngre(new[] { "2" });
        await Rigg.Ro(l);
        Assert.Equal("1", (string?)Assert.Single(r.Nett.Av("transaksjon_slett")).Body["id"]);
        r.Klokke.Frem(TimeSpan.FromSeconds(5));   // den første tiden er ute, den andre ikke
        await Rigg.Ro(l);
        Assert.NotNull(l.AngreTilbud);
        await r.AngretidenUt(l);
        Assert.Null(l.AngreTilbud);
        Assert.Equal(2, r.Nett.Av("transaksjon_slett").Count);
    }

    [Fact]
    public async Task AvvistSlettingVisesIgjen()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.Nett.Feil = (h, _) => h == "transaksjon_slett" ? FalskSupabase.Status(400, "Kan ikke slettes") : null;
        l.SlettMedAngre(new[] { "1" });
        await r.AngretidenUt(l);
        Assert.False(l.ErSlettet("1"));
        Assert.Equal("Kan ikke slettes", l.Feil);
    }

    [Fact]
    public async Task AvslutningLeggerDetSomVenterIKoen()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var mal = new LangtidsmalSkjema(l, new Langtidsmal { Id = "m1", Navn = "Hytte", Malbelop = 100050 }) { Notat = "nytt" };
        var felt = new BudsjettSide(l).Rader[0].Kategorier[0].Felt;
        felt.FaaFokus();
        felt.Tekst = "+50";
        l.SlettMedAngre(new[] { "9" });
        await Rigg.Ro(l);
        r.Nett.Logg.Clear();
        l.Avslutt();
        Assert.Empty(r.Nett.Logg);
        var ko = r.KoPaDisk;
        Assert.Equal(new[] { "langtidsmal_lagre", "fordel", "transaksjon_slett" }, ko.Select(k => k.Handling));
        Assert.Equal((1000.5m, 150m), ((decimal)ko[0].Body["malbelop"]!, (decimal)ko[1].Body["belop"]!));
        Assert.Equal("nytt", mal.Notat);
    }

    // ---- Feil og live ----

    [Fact]
    public async Task ProvIgjenGjorDetSomFeilet()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var meldt = new List<Feilmelding>();
        l.FeilOppstod += meldt.Add;
        r.Nett.Feil = (h, _) => h == "synk" ? FalskSupabase.Status(500, "Enable Banking 503: nede") : null;
        await l.SynkAsync();
        Assert.StartsWith("Banken svarte med en feil", l.Feil);
        Assert.Contains("503", Assert.Single(meldt).Kode);
        r.MedNett();
        await l.ProvIgjenAsync();
        Assert.Equal(2, r.Nett.Av("synk").Count);
        Assert.Null(l.Feil);
        Assert.False(l.KanProveIgjen);
    }

    [Fact]
    public async Task UtenNettVisesDetLagrede()
    {
        using var r = new Rigg();
        await r.StartOgLast();
        r.UtenNett();
        var l = r.Start();
        await l.LastAsync();
        Assert.Equal(100000, l.Oversikt!.KlarTilFordeling);
        Assert.StartsWith("Uten nett – tall fra ", l.FrakobletTekst);
        Assert.Null(l.Feil);
    }

    [Fact]
    public async Task ForhandshentingGjorAltLesbartUtenNett()
    {
        using var r = new Rigg();
        r.Transaksjoner.AddRange(new[] { Trans("1", -10, "a"), Trans("2", -20, null, "2026-03-05") });
        var l = r.Start(forhandshent: true);
        await l.LastAsync();
        for (var i = 0; i < 50 && r.Mellomlager.AlleTransaksjoner().Count == 0; i++) await Task.Delay(10);
        Assert.Equal(2, r.Mellomlager.AlleTransaksjoner().Count);
        Assert.Equal(12, r.Nett.Av("transaksjoner").Count);
        Assert.Equal(13, r.Nett.Av("oversikt").Select(k => (string?)k.Body["maned"]).Distinct().Count());
        r.UtenNett();
        var liste = await l.TransaksjonerAsync(new() { ["ukategorisert"] = true, ["limit"] = 500 });
        Assert.Equal("2", Assert.Single(liste!).Id);
        // Kategorien fra køen vises i lista som er lagret
        await l.SettKategoriAsync(new[] { "2" }, "b");
        Assert.Empty((await l.TransaksjonerAsync(new() { ["ukategorisert"] = true, ["limit"] = 500 }))!);
        Assert.Equal("Kategori b", Assert.Single((await l.TransaksjonerAsync(new() { ["maned"] = "2026-03-01" }))!).Kategori);
    }

    [Theory]
    [InlineData(true, false, 60, 999, false)]
    [InlineData(true, true, 2, 999, true)]
    [InlineData(true, false, 600, 999, true)]
    [InlineData(true, true, 60, 2, false)]
    [InlineData(false, true, 10, 999, false)]
    [InlineData(false, false, 30, 999, true)]
    public void SporrBareNarNoeErEndret(bool tilkoblet, bool endret, int spurt, int skrevet, bool ventet) =>
        Assert.Equal(ventet, Lager.SkalSporre(tilkoblet, endret, TimeSpan.FromSeconds(spurt), TimeSpan.FromSeconds(skrevet)));

    [Fact]
    public async Task EndringFraEtAnnetStedHentes()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var stempel = "1";
        var endret = 0;
        l.TransaksjonerEndret += (_, _) => endret++;
        r.Nett.Svar["stempel"] = _ => $$"""{"s":"{{stempel}}"}""";
        using var stopp = new CancellationTokenSource();
        var jobb = l.FolgMedAsync(() => true, null, stopp.Token);
        await Rigg.Til(() => r.Nett.Av("stempel").Count == 1);
        await Rigg.Ro(l);
        stempel = "2";
        r.Klokke.Frem(TimeSpan.FromSeconds(31));
        await Rigg.Til(() => endret > 0);
        await Rigg.Ro(l);
        Assert.Equal(1, endret);
        Assert.Single(r.Nett.Av("oversikt"));
        r.UtenNett();
        r.Klokke.Frem(TimeSpan.FromSeconds(31));
        await Rigg.Ro(l);
        Assert.Null(l.Feil);   // stille
        stopp.Cancel();
        await jobb;
    }

    // ---- Kontoer og kategorier ----

    [Fact]
    public async Task EndretKontoLeggesTilbakeVedFeil()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.Nett.Feil = (h, _) => h == "konto_lagre" ? FalskSupabase.Status(400, "Nei") : null;
        await l.EndreKontoAsync(l.Kontoer[0], navn: "Nytt navn");
        Assert.Equal("Brukskonto", l.Kontoer[0].Navn);
        await l.EndreKontoAsync(l.Kontoer[0], navn: "  ");
        Assert.Single(r.Nett.Av("konto_lagre"));
        r.MedNett();
        await l.SkjulKontoAsync(l.Kontoer[0]);
        Assert.Equal("Brukskonto skjult", l.AngreTilbud!.Tekst);
        Assert.True((bool)r.Nett.Av("konto_lagre")[1].Body["lukket"]!);
    }

    [Fact]
    public async Task NyKategoriHarSammeIdVedNyttForsok()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var side = new KategorierSide(l);
        r.Nett.Feil = (h, _) => h == "kategori_lagre" ? FalskSupabase.Tidsavbrudd() : null;
        Assert.False(await side.NyKategoriAsync("g", "Hage"));
        r.MedNett();
        Assert.True(await side.NyKategoriAsync("g", " Hage "));
        var k = r.Nett.Av("kategori_lagre");
        Assert.Equal((string?)k[0].Body["ny_id"], (string?)k[1].Body["ny_id"]);
        Assert.Equal(4, (int)k[1].Body["sortering"]!);
        Assert.False(await side.NyKategoriAsync("g", new string('x', 25)));
        Assert.False(await side.NyKategoriAsync("g", " "));
        Assert.True(KategorierSide.GyldigNavn(new string('å', 24)));
    }

    [Fact]
    public async Task SkjultKategoriSenderHeleRaden()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        await new KategorierSide(l).SettSkjultAsync(l.Kategorier.First(k => k.Id == "a"), true);
        var b = Assert.Single(r.Nett.Av("kategori_lagre")).Body;
        Assert.Equal((true, "husk", 3), ((bool)b["skjult"]!, (string?)b["notat"], (int)b["sortering"]!));
        Assert.Equal("Kategori a er skjult", l.AngreTilbud!.Tekst);
    }
}
