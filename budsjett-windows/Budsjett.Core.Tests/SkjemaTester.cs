using System.Text.Json.Nodes;
using static Budsjett.Core.Tests.Data;

namespace Budsjett.Core.Tests;

public class SkjemaTester
{
    [Fact]
    public async Task NyTransaksjonHarSammeIdVedNyttForsok()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var s = new TransaksjonsSkjema(l, null) { BelopTekst = "1 200,50", Mottaker = "Kiosken", Valg = "a" };
        Assert.Equal(("k1", -120050L), (s.Konto, s.Belop));
        r.Nett.Feil = (h, _) => h == "transaksjon_lagre" ? FalskSupabase.Status(400, "Nei") : null;
        Assert.False(await s.LeggTilAsync());
        r.Nett.Feil = (h, _) => h == "transaksjon_lagre" ? FalskSupabase.Tidsavbrudd() : null;
        Assert.True(await s.LeggTilAsync());   // i kø
        Assert.False(await s.LeggTilAsync());
        r.MedNett();
        await l.LastAsync();
        var ider = r.Nett.Av("transaksjon_lagre").Select(k => (string?)k.Body["ny_id"]).ToList();
        Assert.True(ider.Count >= 3);
        Assert.NotNull(Assert.Single(ider.Distinct()));
        Assert.Empty(l.Ko);
    }

    [Fact]
    public async Task EndretTransaksjonLagresVedLukkingOgBeholderFlagg()
    {
        using var r = new Rigg();
        var t = Trans("1", -99.90m, "a");
        t["flagg"] = "rodt";
        var l = await r.StartOgLast();
        var s = new TransaksjonsSkjema(l, T(t));
        Assert.True(await s.LukkAsync());
        Assert.Empty(r.Nett.Endringer);   // urørt
        s = new TransaksjonsSkjema(l, T(t)) { Notat = " gave ", BelopTekst = "5", Husk = true };
        Assert.Equal(("99,90", "Bruk alltid for «Butikken»", "KJØP 1"), (s.BelopTekst, s.HuskTekst, s.Banktekst));   // bankens beløp er låst
        Assert.True(await s.LukkAsync());
        await Rigg.Ro(l);
        var b = Assert.Single(r.Nett.Av("transaksjon_lagre")).Body;
        Assert.Equal(("rodt", "gave", "KJØP 1", -99.9m, "a"), ((string?)b["flagg"], (string?)b["notat"], (string?)b["tekst"], (decimal)b["belop"]!, (string?)b["kategori_id"]));
        Assert.True((bool)Assert.Single(r.Nett.Av("sett_kategori")).Body["husk"]!);
        Assert.Single(r.Nett.Av("godkjenn"));
    }

    [Fact]
    public async Task DeleneMaGaOppOgHaKategori()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var s = new TransaksjonsSkjema(l, null) { BelopTekst = "100", Valg = "a", Delt = true };
        Assert.Equal(new[] { ("a", "100"), ("", "") }, s.Deler.Select(d => (d.Kategori, d.BelopTekst)));
        Assert.True(s.Gyldig);
        s.Deler[0].BelopTekst = "33,33";
        Assert.Equal((false, N("Igjen: -66,67 kr")), (s.Gyldig, s.IgjenTekst.Replace(": ", ":\u00a0")));
        s.FjernDel(s.Deler[1]);
        s.LeggTilDel();
        Assert.Equal("66,67", s.Deler[1].BelopTekst);
        Assert.StartsWith("Velg kategori", s.Mangel);
        s.Deler[1].Kategori = "b";
        s.Utgift = false;
        Assert.True(s.Gyldig);   // delene bytter fortegn med summen
        s.Deler[1].BelopTekst = "66,6x";
        Assert.False(s.Gyldig);
        s.Deler[1].BelopTekst = "66,67";
        Assert.True(await s.LeggTilAsync());
        var b = r.Nett.Av("transaksjon_lagre")[0].Body;
        Assert.Equal(new[] { 33.33m, 66.67m }, b["deler"]!.AsArray().Select(d => (decimal)d!["belop"]!));
        Assert.Null(b["kategori_id"]);
    }

    [Fact]
    public async Task UgyldigEndringHolderSkjemaetApent()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var s = new TransaksjonsSkjema(l, T(Trans("1", -10, "a", kilde: "manuell"))) { BelopTekst = "" };
        Assert.False(await s.LukkAsync());
        Assert.StartsWith("Skriv et beløp", s.Mangel);
        s.Forkast();
        Assert.True(await s.LukkAsync());
        Assert.Empty(r.Nett.Endringer);
    }

    [Fact]
    public async Task OverforingSendesMedKontoen()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var s = new TransaksjonsSkjema(l, null) { BelopTekst = "10" };
        var v = s.Valgliste.Single(x => x.Navn == "Overføring til Sparekonto");
        s.Valg = v.Nokkel;
        Assert.Null(s.HuskTekst);
        await s.LeggTilAsync();
        var b = r.Nett.Av("transaksjon_lagre")[0].Body;
        Assert.Equal(("k2", null), ((string?)b["overforing_konto_id"], (string?)b["kategori_id"]));
    }

    [Fact]
    public async Task PlanlagtSomErFortMensSkjemaetStoApentForesIkkeIgjen()
    {
        using var r = new Rigg();
        string neste = "2026-12-22";
        r.Nett.Svar["planlagte"] = _ => $$"""{"planlagte":[{"id":"p","konto_id":"k1","belop":-500.5,"motpart":"Utleier","neste":"{{neste}}","gjentakelse":"hver_tredje_uke"}]}""";
        var l = await r.StartOgLast();
        await l.Planlagte.HentAsync();
        var s = l.Planlagte.Rediger(l.Planlagte.Rader[0]);
        neste = "2027-01-22";
        await l.Planlagte.HentAsync();   // betalingen ble ført imens
        s.Notat = "nytt";
        s.Lukk();
        await Rigg.Ro(l);
        var b = Assert.Single(r.Nett.Av("planlagt_lagre")).Body;
        Assert.Equal(("2026-12-22", "2026-12-22", "hver_tredje_uke", -500.5m), ((string?)b["neste"], (string?)b["neste_sett"], (string?)b["gjentakelse"], (decimal)b["belop"]!));
        Assert.Equal(("2027-01-22", "nytt"), (l.Planlagte.Rader[0].Neste, l.Planlagte.Rader[0].Notat));
        s = l.Planlagte.Rediger(l.Planlagte.Rader[0]);
        s.Neste = D("2027-02-01");
        s.Lukk();
        await Rigg.Ro(l);
        Assert.Equal("2027-02-01", l.Planlagte.Rader[0].Neste);   // en dato han har valgt selv, gjelder
        l.Planlagte.Slett(l.Planlagte.Rader);
        Assert.Equal("Utleier slettet", l.AngreTilbud!.Tekst);
        Assert.Empty(l.Planlagte.Rader);
        l.Angre();
        Assert.Single(l.Planlagte.Rader);
    }

    [Fact]
    public async Task NyPlanlagtOgForfalteSomFores()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var s = l.Planlagte.Ny();
        Assert.False(s.LeggTil());
        s.BelopTekst = "750";
        r.UtenNett();
        Assert.True(s.LeggTil());
        await Rigg.Ro(l);
        Assert.Equal((-75000L, "2026-12-15", "k1"), (l.Planlagte.Rader[0].Belop, l.Planlagte.Rader[0].Neste, l.Planlagte.Rader[0].KontoId));
        await l.Planlagte.KjorForfalteAsync();
        Assert.Null(l.Feil);   // stille uten nett
        r.MedNett();
        r.Nett.Svar["planlagte_kjor"] = _ => """{"fort":1}""";
        await l.LastAsync();
        r.Nett.Logg.Clear();
        await l.Planlagte.KjorForfalteAsync();
        Assert.Single(r.Nett.Av("oversikt"));
    }

    [Fact]
    public async Task LangtidsmaletBeholderTypeOgBelop()
    {
        using var r = new Rigg();
        r.Nett.Svar["plan"] = _ => """
            {"snitt":[{"id":"i","navn":"Inntekt","spesial":"inntekt","snitt_mnd":-3000},{"id":"a","navn":"Mat","snitt_mnd":1000},{"id":"x","navn":"Småtteri","snitt_mnd":0.5}],
             "gjeld":[{"id":"g","navn":"Kort","type":"kredittkort","rente":22.5,"saldo":-12000}],
             "mal":[{"id":"m","navn":"Hytte","type":"buffer","malbelop":10000.75,"dato":"2027-07-10","konto_id":"k1","ny":1},{"id":"n","navn":"Fast","manedlig":250,"malbelop":100,"kategori_id":"a"}]}
            """;
        r.Nett.Svar["historikk"] = _ => """{"maneder":[]}""";
        var l = await r.StartOgLast();
        var s = new PlanSide(l);
        await s.LastAsync();
        Assert.Equal((N("3 000 kr"), N("1 000 kr"), N("2 000 kr")), (s.SnittInntekt, s.SnittUtgifter, s.SnittTilOvers));
        Assert.Equal("22,5 % rente", s.Gjeld[0].RenteTekst);
        Assert.Equal((10000.75m - 5000) / 7, s.Mal[0].Behov);
        Assert.Equal("Innen 10. juli 2027", s.Mal[0].InnenTekst);
        Assert.Equal(250m, s.Mal[1].Behov);
        Assert.Equal(1.0, s.Mal[1].Fremdrift);
        var m = s.Rediger(s.Mal[0]);
        m.Notat = "x";
        m.Lukk();
        await Rigg.Ro(l);
        var b = Assert.Single(r.Nett.Av("langtidsmal_lagre")).Body;
        Assert.Equal(("buffer", 10000.75m, 1, "k1", "m"), ((string?)b["type"], (decimal)b["malbelop"]!, (int)b["ny"]!, (string?)b["konto_id"], (string?)b["id"]));
        m = s.Rediger(s.Mal[0]);
        m.BelopTekst = "tull";
        m.Lukk();
        await Rigg.Ro(l);
        Assert.Equal(10000.75m, (decimal)r.Nett.Av("langtidsmal_lagre")[1].Body["malbelop"]!);
        m = s.NyttMal();
        Assert.False(m.LeggTil());
        m.Navn = "Bil";
        Assert.True(m.LeggTil());
        await Rigg.Ro(l);
        Assert.NotNull((string?)r.Nett.Av("langtidsmal_lagre")[2].Body["ny_id"]);
    }

    [Fact]
    public async Task NyKonto()
    {
        using var r = new Rigg();
        var l = await r.StartOgLast();
        var s = new NyKontoSkjema(l) { Navn = "Billån", Type = "lan", SaldoTekst = "x" };
        Assert.False(s.PaBudsjett);
        Assert.False(s.LeggTil());
        s.SaldoTekst = "-30.000";
        s.RenteTekst = "101";
        Assert.False(s.LeggTil());
        s.RenteTekst = "5.125";
        Assert.True(s.LeggTil());
        Assert.False(s.LeggTil());
        await Rigg.Ro(l);
        var b = Assert.Single(r.Nett.Av("konto_lagre")).Body;
        Assert.Equal((-30000m, 5.125m, false), ((decimal)b["startsaldo"]!, (decimal)b["rente"]!, (bool)b["pa_budsjett"]!));
        Assert.NotNull(b["ny_id"]);
    }
}
