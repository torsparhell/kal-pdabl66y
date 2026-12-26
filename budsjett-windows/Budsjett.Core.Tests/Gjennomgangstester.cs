using System.Text.Json.Nodes;
using Felles.Core;
using static Budsjett.Core.Tests.Data;

namespace Budsjett.Core.Tests;

/// <summary>
/// Det en uavhengig gjennomgang fant 26.12.2026: endringer som ble borte, ble lagret to ganger eller havnet i feil måned.
/// </summary>
public class Gjennomgangstester
{
    static Rigg ToManeder()
    {
        var r = new Rigg();
        r.Nett.Svar["oversikt"] = b => { var o = Oversikt(Kategori("a", fordelt: (string?)b["maned"] == "2026-12-01" ? 100 : 4000), Kategori("b")); o["maned"] = (string?)b["maned"]; return o.ToJsonString(); };
        return r;
    }
    /// <summary>Det SupabaseKlient kaster når kallet ikke gikk ut, fordi innloggingen ikke kunne fornyes.</summary>
    static Exception Fornyelse(int s = 503) => new SupabaseFeil("Innloggingen kunne ikke fornyes akkurat nå (feil " + s + ").", s, true, "") { IkkeSendt = true };
    static string Vis(IEnumerable<Kall> k) => string.Join(" | ", k.Select(x => x.Handling + x.Body.ToJsonString()));

    [Fact]
    public async Task BelopRegnetFraForrigeManedLagresIkkeIDenNye()
    {
        using var r = ToManeder(); var l = await r.StartOgLast();
        var k = l.Oversikt!.Kategori("a")!;
        _ = l.ByttManed(1);
        await l.FordelMedAngreAsync(k, k.Fordelt + 50000);   // «+500» på 100 i desember
        await Rigg.Ro(l);
        Assert.True(r.Nett.Av("fordel").Count == 0, Vis(r.Nett.Av("fordel")));
    }

    [Fact]
    public async Task PlussIFeltetForDenNyeManedenErHentetRegnesIkkeFraDenGamle()
    {
        using var r = ToManeder(); var l = await r.StartOgLast();
        var felt = new BudsjettSide(l).Rader[0].Kategorier[0].Felt;
        _ = l.ByttManed(1); felt.FaaFokus(); felt.Tekst = "+500"; _ = felt.MistFokusAsync();
        await Rigg.Ro(l);
        Assert.True(r.Nett.Av("fordel").All(x => (decimal)x.Body["belop"]! == 4500), Vis(r.Nett.Av("fordel")));
    }

    [Fact]
    public async Task KoenBeholdesNarInnloggingenIkkeKanFornyes()
    {
        using var r = new Rigg(); var l = await r.StartOgLast();
        r.UtenNett(); await l.FordelAsync("a", 30000); await l.FlyttAsync("a", "b", 1000);
        Assert.Equal(2, r.KoPaDisk.Count);
        r.Nett.Feil = (_, _) => Fornyelse();
        for (var i = 0; i < 6; i++) await l.LastAsync();
        Assert.True(r.KoPaDisk.Count == 2, "igjen: " + r.KoPaDisk.Count + " – " + l.Feil);
    }

    [Fact]
    public async Task FlyttingIKoenBeholdesNarInnloggingenIkkeKanFornyes()
    {
        using var r = new Rigg(); var l = await r.StartOgLast();
        r.UtenNett(); await l.FlyttAsync("a", "b", 1000);
        r.Nett.Feil = (_, _) => Fornyelse(429); await l.LastAsync();
        Assert.True(r.KoPaDisk.Count == 1, l.Feil);
    }

    [Fact]
    public async Task KoenGirAldriOppEtterMidlertidigeServerfeil()
    {
        using var r = new Rigg(); var l = await r.StartOgLast();
        r.UtenNett(); await l.FordelAsync("a", 30000);
        r.Nett.Feil = (_, _) => FalskSupabase.Status(503);
        for (var i = 0; i < 6; i++) await l.LastAsync();
        Assert.True(r.KoPaDisk.Count == 1, l.Feil);
    }

    [Fact]
    public async Task EndretPlanlagtSomLukkesRettForAvslutningLiggerIKoen()
    {
        using var r = new Rigg();
        r.Nett.Svar["planlagte"] = _ => """{"planlagte":[{"id":"p","konto_id":"k1","belop":-500,"motpart":"Utleier","neste":"2026-12-22","gjentakelse":"maned"}]}""";
        var l = await r.StartOgLast(); await l.Planlagte.HentAsync();
        var s = l.Planlagte.Rediger(l.Planlagte.Rader[0]); s.BelopTekst = "700";
        r.Nett.Vent = _ => new TaskCompletionSource().Task;
        s.Lukk(); l.Avslutt();   // rekkefølgen i Vert.ForAvslutningAsync
        Assert.True(r.KoPaDisk.Count == 1, "Køen på disk er tom");
    }

    [Fact]
    public async Task EndretMalSomLukkesRettForAvslutningLiggerIKoen()
    {
        using var r = new Rigg(); var l = await r.StartOgLast();
        var s = new LangtidsmalSkjema(l, new Langtidsmal { Id = "m1", Navn = "Hytte", Malbelop = 100000 }) { BelopTekst = "2000" };
        r.Nett.Vent = _ => new TaskCompletionSource().Task;
        s.Lukk(); l.Avslutt();
        Assert.True(r.KoPaDisk.Count == 1, "Køen på disk er tom");
    }

    [Fact]
    public async Task BelopSomErPaVeiVedAvslutningLiggerIKoen()
    {
        using var r = new Rigg(); var l = await r.StartOgLast();
        var felt = new BudsjettSide(l).Rader[0].Kategorier[0].Felt;
        r.Nett.Vent = _ => new TaskCompletionSource().Task;
        felt.FaaFokus(); felt.Tekst = "700"; _ = felt.MistFokusAsync(); l.Avslutt();
        Assert.True(r.KoPaDisk.Count == 1, "Køen på disk er tom");
    }

    [Fact]
    public async Task SisteBelopVinnerNarDetForsteFikkTidsavbrudd()
    {
        using var r = new Rigg(); var l = await r.StartOgLast();
        var forste = new TaskCompletionSource(); var n = 0; var lagret = 0m;
        r.Nett.Svar["fordel"] = b => { lagret = (decimal)b["belop"]!; return "{}"; };
        r.Nett.Vent = h => h == "fordel" && ++n == 1 ? forste.Task : null;
        var a = l.FordelAsync("a", 50000);
        await l.FordelAsync("a", 60000);
        forste.SetException(FalskSupabase.Tidsavbrudd()); await a; await Rigg.Ro(l); await l.LastAsync(); await Rigg.Ro(l);
        Assert.Equal(600m, lagret);
    }

    [Fact]
    public async Task AvslutningMedUtloptInnloggingBeholderEndringen()
    {
        using var r = new Rigg(); var l = await r.StartOgLast();
        r.Nett.Feil = (_, _) => FalskSupabase.Status(401); await l.LastAsync();
        l.SlettMedAngre(new[] { "9" }); l.Avslutt();
        Assert.True(r.KoPaDisk.Count == 1, "Innlogget=" + l.Innlogget + ", køen er tom");
    }

    [Fact]
    public async Task AvvistEndringVisesNarTorVilLoggeUt()
    {
        using var r = new Rigg(); var l = await r.StartOgLast();
        r.UtenNett(); await l.FordelAsync("a", 30000); await l.LoggUtNarKoErSendtAsync();
        r.Nett.Feil = (h, _) => h == "fordel" ? FalskSupabase.Status(400, "nei") : null; await l.LastAsync();
        Assert.True(l.Feil != null, "Logget ut=" + !l.Innlogget + ", ingen feil vist");
    }
}
