using System.Text.Json.Nodes;
using static Budsjett.Core.Tests.Data;

namespace Budsjett.Core.Tests;

/// <summary>Ingen endring skal bli borte, gå to ganger, havne på feil konto eller skrive over en nyere.</summary>
public class KoSikkerhetTester
{
    private static TaskCompletionSource Hold(Rigg r, string handling, int nr = 1)
    {
        var port = new TaskCompletionSource();
        var n = 0;
        r.Nett.Vent = h => h == handling && ++n == nr ? port.Task : null;
        return port;
    }

    private static IReadOnlyList<Endring> UsikrePaDisk(Rigg r) => new Ko(Path.Combine(r.Mappe, "budsjett-ko.json")).LesUsikre();
    private static decimal Belop(Kall k) => (decimal)k.Body["belop"]!;

    // ---- Avslutning ----

    [Fact]
    public async Task FlyttingUtenSvarVedAvslutningSendesAldriIgjenMenSiesFraOm()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        Hold(r, "flytt");
        _ = l.FlyttAsync("a", "b", 1000);
        Assert.True(l.Sender);
        l.Avslutt();
        Assert.Empty(r.KoPaDisk);
        Assert.Single(UsikrePaDisk(r));

        r.Nett.Vent = null;
        r.UtenNett();
        var ny = r.Start();
        await ny.LastAsync();
        Assert.Null(ny.Feil);   // først når tallene er hentet kan Tor sjekke dem
        r.MedNett();
        await ny.LastAsync();
        Assert.Contains("flyttingen av 10", ny.Feil);
        Assert.Contains("fra Kategori a til Kategori b", ny.Feil);
        Assert.Contains("kanskje lagret", ny.Feil);
        await ny.LastAsync();
        Assert.NotNull(ny.Feil);   // forsvinner ikke av seg selv
        Assert.Single(r.Nett.Av("flytt"));
        Assert.Empty(UsikrePaDisk(r));
    }

    [Fact]
    public async Task AvslutningMensKoenSendesMisterIngentingOgSenderIkkeFlyttingToGanger()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.UtenNett();
        await l.FlyttAsync("a", "b", 1000);
        await l.FordelAsync("b", 7000);
        r.MedNett();
        r.Nett.Logg.Clear();
        Hold(r, "flytt");
        _ = l.SendKoAsync();
        l.Avslutt();
        Assert.Equal("fordel", Assert.Single(r.KoPaDisk).Handling);
        Assert.Equal("flytt", Assert.Single(UsikrePaDisk(r)).Handling);

        r.Nett.Vent = null;
        var ny = r.Start();
        await ny.LastAsync();
        Assert.Single(r.Nett.Av("flytt"));
        Assert.Single(r.Nett.Av("fordel"));
        Assert.Contains("flyttingen", ny.Feil);
    }

    [Fact]
    public async Task EndringSomBekreftesUnderAvslutningenTasUtAvKoen()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var port = Hold(r, "fordel");
        var sending = l.FordelAsync("a", 70000);
        l.Avslutt();
        Assert.Single(r.KoPaDisk);
        port.SetResult();
        await sending;
        Assert.Empty(r.KoPaDisk);
        Assert.Single(r.Nett.Av("fordel"));
    }

    [Fact]
    public async Task AvslutningenVenterBareEnStundOgSenderDetSomGar()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.UtenNett();
        await l.FordelAsync("a", 30000);
        r.MedNett();
        l.Avslutt();
        await l.SendFerdigAsync(TimeSpan.FromSeconds(4));
        Assert.Empty(r.KoPaDisk);

        r.Nett.Vent = _ => new TaskCompletionSource().Task;
        _ = l.FordelAsync("a", 40000);
        l.Avslutt();
        var ferdig = l.SendFerdigAsync(TimeSpan.FromSeconds(4));
        Assert.False(ferdig.IsCompleted);
        r.Klokke.Frem(TimeSpan.FromSeconds(5));
        await ferdig.WaitAsync(TimeSpan.FromSeconds(5));
        Assert.Single(r.KoPaDisk);
    }

    [Fact]
    public async Task NeiUnderAvslutningenSiesFraOmVedNesteStart()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var port = Hold(r, "fordel");
        r.Nett.Feil = (h, _) => h == "fordel" ? FalskSupabase.Status(400, "Ukjent kategori") : null;
        var sending = l.FordelAsync("a", 70000);
        l.Avslutt();
        port.SetResult();
        await sending;
        await l.SendFerdigAsync(TimeSpan.FromSeconds(4));
        Assert.Single(r.KoPaDisk);
        var ny = r.Start();
        await ny.LastAsync();
        Assert.Contains("700", ny.Feil);
        Assert.Contains("Ukjent kategori", ny.Feil);
        Assert.Empty(r.KoPaDisk);
    }

    [Fact]
    public async Task AlleSlettingerLiggerIKoenOgsaNarAppenLukkesMidtI()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.Nett.Vent = _ => new TaskCompletionSource().Task;
        l.SlettMedAngre(new[] { "1", "2", "3" });
        r.Klokke.Frem(TimeSpan.FromSeconds(7));
        await Rigg.Til(() => r.Nett.Logg.Count > 0);   // den første er på vei, de andre venter på tur
        l.Avslutt();
        Assert.Equal(new[] { "1", "2", "3" }, r.KoPaDisk.Select(k => (string?)k.Body["id"]));
    }

    [Fact]
    public async Task HuskValgetBlirMedNarAppenLukkesForSvaret()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.Nett.Vent = _ => new TaskCompletionSource().Task;
        _ = new TransaksjonsSkjema(l, T(Trans("1", -99, "a"))) { Notat = "gave", Husk = true }.LukkAsync();
        l.Avslutt();
        Assert.Equal(new[] { "transaksjon_lagre", "sett_kategori" }, r.KoPaDisk.Select(k => k.Handling));
    }

    [Fact]
    public async Task SkjemaSomStarApentNarAvloggingenAvbrytesLagrerDetSomSkrivesEtterpa()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var s = new LangtidsmalSkjema(l, new Langtidsmal { Id = "m1", Navn = "Hytte", Malbelop = 100000 }) { BelopTekst = "2000" };
        l.Avslutt();
        await l.FramkomstAsync();
        s.BelopTekst = "3000";
        s.Lukk();
        await Rigg.Ro(l);
        await l.LastAsync();
        Assert.Equal(new[] { 2000m, 3000m }, r.Nett.Av("langtidsmal_lagre").Select(k => (decimal)k.Body["malbelop"]!));
    }

    // ---- To endringer av det samme ----

    [Theory]
    [InlineData(0)]     // svaret kom til slutt
    [InlineData(400)]
    [InlineData(503)]
    public async Task NyttBelopMensSvaretManglerSendesEtterDetForste(int kode)
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var port = Hold(r, "fordel");
        var forste = l.FordelAsync("a", 50000);
        Assert.True(await l.FordelAsync("a", 60000));
        Assert.Single(r.Nett.Av("fordel"));                       // aldri to om gangen
        Assert.Equal(60000, l.Oversikt!.Kategori("a")!.Fordelt);
        Assert.Equal(600m, (decimal)Assert.Single(r.KoPaDisk).Body["belop"]!);
        if (kode == 0) port.SetResult(); else port.SetException(FalskSupabase.Status(kode, "nei"));
        await forste;
        await Rigg.Ro(l);
        await l.LastAsync();
        Assert.Equal(600m, Belop(r.Nett.Av("fordel")[^1]));
        Assert.Empty(r.KoPaDisk);
    }

    [Fact]
    public async Task ToBelopISammeFeltVedAvslutningHavnerIRekkefolge()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        Hold(r, "fordel");
        _ = l.FordelAsync("a", 50000);
        _ = l.FordelAsync("a", 60000);
        l.Avslutt();
        Assert.Equal(new[] { 500m, 600m }, r.KoPaDisk.Select(k => (decimal)k.Body["belop"]!));
        Assert.Equal(60000, l.Oversikt!.Kategori("a")!.Fordelt);
        r.Nett.Vent = null;
        r.Nett.Logg.Clear();
        await r.Start().LastAsync();
        Assert.Equal(new[] { 500m, 600m }, r.Nett.Av("fordel").Select(Belop));
    }

    [Fact]
    public async Task ProvIgjenSkriverIkkeOverEtNyereBelop()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.Nett.Feil = (h, b) => h == "fordel" && (decimal)b["belop"]! == 500 ? FalskSupabase.Status(400, "nei") : null;
        Assert.False(await l.FordelAsync("a", 50000));
        await l.FordelAsync("a", 60000);
        r.MedNett();
        await l.ProvIgjenAsync();
        Assert.Equal(600m, Belop(r.Nett.Av("fordel")[^1]));
    }

    [Fact]
    public async Task TallHentetForLagringenVisesIkkeEtterDen()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var port = Hold(r, "oversikt");
        var gammel = r.Maned.ToJsonString();
        var nr = 0;
        r.Nett.Svar["oversikt"] = _ => ++nr == 1 ? gammel : Oversikt(Kategori("a", fordelt: 600)).ToJsonString();
        var treg = l.LastAsync();
        var lagre = l.FordelAsync("a", 60000);
        var sett = new List<long>();
        l.PropertyChanged += (_, e) => { if (e.PropertyName == "Oversikt") sett.Add(l.Oversikt!.Kategori("a")!.Fordelt); };
        port.SetResult();
        await Task.WhenAll(treg, lagre);
        await Rigg.Ro(l);
        Assert.DoesNotContain(10000, sett);
    }

    // ---- Flytt ----

    [Theory]
    [InlineData(500)]
    [InlineData(502)]
    [InlineData(503)]
    [InlineData(504)]
    public async Task ServerfeilPaFlyttSendesAldriIgjen(int kode)
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.Nett.Feil = (h, _) => h == "flytt" ? FalskSupabase.Status(kode) : null;
        Assert.False(await l.FlyttAsync("a", "b", 1000));
        Assert.Contains("kanskje lagret", l.Feil);
        Assert.False(l.KanProveIgjen);
        Assert.Single(r.Nett.Av("oversikt"));   // tallene er hentet, så Tor kan se

        // Det samme når den lå i køen
        r.UtenNett();
        await l.FlyttAsync("a", "b", 2000);
        r.Nett.Feil = (h, _) => h == "flytt" ? FalskSupabase.Status(kode) : null;
        await l.LastAsync();
        r.MedNett();
        await l.LastAsync();
        Assert.Equal(3, r.Nett.Av("flytt").Count);   // én som feilet, én som aldri kom ut, og den ene sendingen fra køen
        Assert.Empty(r.KoPaDisk);
        Assert.Contains("flyttingen av 20", l.Feil);
    }

    [Fact]
    public async Task FlyttSomBleStoppetAvSperraBlirIKoen()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.Nett.Feil = (h, _) => h == "flytt" ? FalskSupabase.Status(429) : null;
        Assert.True(await l.FlyttAsync("a", "b", 1000));
        await l.LastAsync();
        Assert.Single(r.KoPaDisk);
        r.MedNett();
        await l.LastAsync();
        Assert.Empty(r.KoPaDisk);
        Assert.Equal(3, r.Nett.Av("flytt").Count);
    }

    // ---- Avvist, og det som venter ----

    [Theory]
    [InlineData(400)]
    [InlineData(409)]
    [InlineData(422)]
    public async Task AvvistEndringSierHvaSomIkkeBleLagret(int kode)
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.UtenNett();
        await l.FordelAsync("a", 30000);
        await l.FordelAsync("b", 5000);
        r.Nett.Feil = (h, b) => h == "fordel" && (string?)b["kategori_id"] == "a" ? FalskSupabase.Status(kode, "Måneden er låst") : null;
        await l.LastAsync();
        Assert.Contains("ikke lagret: 300", l.Feil);
        Assert.Contains("fordelt til Kategori a i desember 2026", l.Feil);
        Assert.Contains("Måneden er låst", l.Feil);
        Assert.Empty(l.Ko);
        Assert.Equal("b", (string?)r.Nett.Av("fordel")[^1].Body["kategori_id"]);   // den bak kom fram
        r.UtenNett();
        await l.PlanUtenNettAsync();
        Assert.Contains("ikke lagret: 300", l.Feil);   // en mislykket henting tar den ikke bort
    }

    [Fact]
    public async Task AvvistVedUtloggingHolderTorInnlogget()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.UtenNett();
        await l.FordelAsync("a", 30000);
        await l.LoggUtNarKoErSendtAsync();
        r.Nett.Feil = (h, _) => h == "fordel" ? FalskSupabase.Status(422, "nei") : null;
        await l.LastAsync();
        Assert.True(l.Innlogget);
        Assert.False(l.LoggUtNarSendt);
        Assert.EndsWith("Du er ikke logget ut.", l.Feil);
    }

    [Fact]
    public async Task SlettingSomVenterPaAngreSendesForUtlogging()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        l.SlettMedAngre(new[] { "9" });
        await l.LoggUtNarKoErSendtAsync();
        Assert.Single(r.Nett.Av("transaksjon_slett"));
        Assert.False(l.Innlogget);
        Assert.Empty(r.KoPaDisk);
    }

    [Fact]
    public async Task KoenProvesIgjenAvSegSelv()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.Nett.Feil = (_, _) => FalskSupabase.Status(503);
        await l.FordelAsync("a", 30000);
        r.MedNett();
        using var stopp = new CancellationTokenSource();
        var jobb = l.FolgMedAsync(() => false, null, stopp.Token);
        for (var i = 0; i < 40 && l.Ko.Count > 0; i++)
        {
            r.Klokke.Frem(TimeSpan.FromSeconds(3));
            await Rigg.Ro(l);
        }
        Assert.Empty(l.Ko);
        stopp.Cancel();
        await jobb;
    }

    // ---- Kontoer ----

    [Fact]
    public async Task EndringSendesAldriPaEnAnnenKonto()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        r.Nett.Feil = (_, _) => FalskSupabase.Status(401);
        await l.FordelAsync("a", 30000);
        r.MedNett();
        r.Nett.Logg.Clear();
        r.Nett.Navn = "andre@example.com";
        Assert.True(await l.LoggInnAsync("andre@example.com", "x"));
        await l.LastAsync();
        Assert.Empty(l.Ko);
        Assert.Empty(r.Nett.Av("fordel"));
        Assert.Equal(10000, l.Oversikt!.Kategori("a")!.Fordelt);   // heller ikke på skjermen
        Assert.Single(r.KoPaDisk);
        await l.LoggUtAsync();
        Assert.Single(r.KoPaDisk);   // den andre kontoens logger ikke bort denne

        r.Nett.Navn = "test@example.com";
        var ny = r.Start();
        Assert.True(await ny.LoggInnAsync("test@example.com", "x"));
        Assert.Equal(300m, Belop(Assert.Single(r.Nett.Av("fordel"))));
        Assert.Empty(r.KoPaDisk);
    }

    // ---- Riktig måned ----

    [Fact]
    public async Task SammeBelopSomForrigeManedLagresNarDetErSkrevetForDenNye()
    {
        using var r = new Rigg();
        r.Nett.Svar["oversikt"] = b =>
        {
            var o = Oversikt(Kategori("a", fordelt: (string?)b["maned"] == "2026-12-01" ? 100 : 4000));
            o["maned"] = (string?)b["maned"];
            return o.ToJsonString();
        };
        var l = await r.StartOgLast();
        var side = new BudsjettSide(l);
        var felt = side.Rader[0].Kategorier[0].Felt;
        felt.FaaFokus();
        var bytt = l.ByttManed(1);
        Assert.True(felt.Laast && side.HenterManeden && !new KategoriSide(l, "a").Flytt.KanFlytte);
        r.Klokke.Frem(TimeSpan.FromSeconds(1));
        await bytt;
        Assert.False(felt.Laast || side.HenterManeden);
        Assert.Equal(N("4 000"), felt.Tekst);
        felt.Tekst = "100";
        await felt.MistFokusAsync();
        var k = Assert.Single(r.Nett.Av("fordel"));
        Assert.Equal((100m, "2027-01-01"), (Belop(k), (string?)k.Body["maned"]));
    }

    [Fact]
    public async Task IngentingFordelesForTalleneForManedenErHentet()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var k = l.Oversikt!.Kategori("a")!;
        var bytt = l.ByttManed(1);
        r.Nett.Feil = (h, _) => h == "oversikt" ? FalskSupabase.Status(500) : null;
        Assert.False(await l.AutoFordelAsync(Autofordeling.Mal));
        Assert.False(await l.FlyttAsync("a", "b", 100));
        await l.FordelSnitt12Async();
        await l.FordelSmartAsync();
        await l.NullstillMedAngreAsync();
        foreach (var t in new[] { "legg til 200 på kategori a", "fordel 200 til kategori a", "flytt 200 fra kategori a til kategori b", "fordel automatisk" })
            Assert.Contains("er ikke hentet ennå", Talekommando.Tolk(t, l).Svar);
        r.MedNett();
        r.Klokke.Frem(TimeSpan.FromSeconds(1));
        await bytt;
        await l.FordelMedAngreAsync(k, k.Fordelt + 5000);   // en meny som sto åpen fra forrige måned
        Assert.Empty(r.Nett.Endringer);
    }

    // ---- Ny transaksjon uten nett ----

    [Fact]
    public async Task NyTransaksjonUtenNettStarIListaTilDenErSendt()
    {
        using var r = new Rigg();
        r.Transaksjoner.Add(Trans("1", -10, "a"));
        var l = await r.StartOgLast();
        var alle = new TransaksjonsListe(l);
        var annen = new TransaksjonsListe(l, "k2");
        await alle.LastAsync();
        await annen.LastAsync();
        r.UtenNett();
        Assert.True(await new TransaksjonsSkjema(l, null) { BelopTekst = "49", Mottaker = "Kiosken", Valg = "a" }.LeggTilAsync());
        await Rigg.Ro(l);
        var ny = Assert.Single(alle.Rader, t => t.Tittel == "Kiosken");
        Assert.True(ny.IkkeSendt);
        Assert.Equal(("Ikke sendt ennå", "Kategori a", "Brukskonto", -4900L), (ny.StatusTekst, ny.KategoriTekst, ny.Konto, ny.Belop));
        Assert.Empty(annen.Rader);

        // Den kan endres og slettes før den er sendt
        await new TransaksjonsSkjema(l, ny) { BelopTekst = "59" }.LukkAsync();
        await Rigg.Ro(l);
        Assert.Equal((-5900L, true), alle.Rader.Where(t => t.Id == ny.Id).Select(t => (t.Belop, t.IkkeSendt)).Single());

        r.Nett.Feil = null;
        r.Nett.Svar["transaksjon_lagre"] = b =>
        {
            var id = (string?)b["id"] ?? (string?)b["ny_id"];
            r.Transaksjoner.RemoveAll(t => (string?)t["id"] == id);
            r.Transaksjoner.Add(Trans(id!, (decimal)b["belop"]!, "a", godkjent: true, kilde: "manuell", motpart: "Kiosken"));
            return "{}";
        };
        await l.LastAsync();
        await Rigg.Ro(l);
        Assert.Equal((-5900L, false), alle.Rader.Where(t => t.Tittel == "Kiosken").Select(t => (t.Belop, t.IkkeSendt)).Single());
    }

    [Fact]
    public async Task NyTransaksjonServerenAvviserForsvinnerMedBeskjed()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var alle = new TransaksjonsListe(l);
        await alle.LastAsync();
        r.UtenNett();
        await new TransaksjonsSkjema(l, null) { BelopTekst = "49", Mottaker = "Kiosken", Valg = "a" }.LeggTilAsync();
        await Rigg.Ro(l);
        Assert.Single(alle.Rader);
        r.Nett.Feil = (h, _) => h == "transaksjon_lagre" ? FalskSupabase.Status(400, "Ukjent konto") : null;
        await l.LastAsync();
        await Rigg.Ro(l);
        Assert.Empty(alle.Rader);
        Assert.Contains("transaksjonen «Kiosken» på 49", l.Feil);
    }

    // ---- Banken ----

    [Fact]
    public async Task AvbruttBankkoblingMeldesIkkeSomKoblet()
    {
        using var r = new Rigg();
        r.Nett.Svar["koble"] = _ => """{"url":"https://bank.example/start"}""";
        JsonObject Rad(string id, string status) => new() { ["id"] = id, ["aspsp"] = "Testbanken", ["status"] = status, ["gyldig_til"] = "2027-01-01T00:00:00Z" };
        r.Maned["koblinger"] = new JsonArray(Rad("gammel", "aktiv"));   // en fornyelse: den gamle er fortsatt aktiv
        var l = await r.StartOgLast();
        var s = new KobleBank(l);
        var (koblet, tekst) = (0, "");
        s.Koblet += (_, _) => koblet++;
        s.IkkeKoblet += t => tekst = t;
        await s.StartAsync("Testbanken");
        r.Maned["koblinger"] = new JsonArray(Rad("gammel", "aktiv"), Rad("ny", "feil"));
        await s.ReturAsync();
        Assert.Equal((0, "Testbanken ble ikke koblet til. Prøv igjen.", null), (koblet, tekst, s.Kobler));

        await s.StartAsync("Testbanken");
        r.UtenNett();
        await s.ReturAsync();
        Assert.StartsWith("Fikk ikke sjekket om Testbanken", tekst);
        r.MedNett();
        await s.StartAsync("Testbanken");
        r.Maned["koblinger"] = new JsonArray(Rad("ny", "aktiv"));
        await s.ReturAsync();
        Assert.Equal(1, koblet);
    }
}

internal static class Hjelpere
{
    /// <summary>En henting som feiler, og som viser det i banneret.</summary>
    public static async Task PlanUtenNettAsync(this Lager l) => await new PlanSide(l).LastAsync();
}
