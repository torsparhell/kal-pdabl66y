using System.Net;
using System.Text.Json.Nodes;
using Felles.Core;

namespace Almanakk.Core.Tests;

/// <summary>Feilene fra gjennomgangen 26.12.2026. Numrene er fra lista i gjennomgangen.</summary>
public class GjennomgangTests
{
    private static DateTimeOffset P(int m, int d, int t = 0, int min = 0) => Tid.Paa(2027, m, d, t, min);
    private static void Kjor(Func<Rigg, Task> t) => Enkelttraad.Kjor(() => t(new Rigg()));
    private static IEnumerable<string?> Titler(Rigg r) => r.Google.Alt.Values.Select(o => o.Str("summary")).Order();
    private static JsonObject Hos(Rigg r, string tittel) => r.Google.Alt.Values.Single(o => o.Str("summary") == tittel);
    private static async Task SendAsync(Rigg r) { r.Google.Feil = null; await r.Lager.NettTilbakeAsync(); await r.Lager.BakgrunnFerdigAsync(); }

    // ---- 4: valget om å ikke sende ----

    [Fact]
    public void N4_uten_aa_sende_blir_aldri_overstyrt_av_en_endring_som_venter() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Møte", P(1, 6, 8), P(1, 6, 9), mer: u => u.Deltakere = [Rigg.Ola]);
        await r.HentAsync();
        r.Google.Feil = _ => (FalskGoogle.UtenNett, false);
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Finn("Møte")) with { Start = P(1, 6, 9), Slutt = P(1, 6, 10) }, r.Privat, Omfang.Alle, true);
        await r.Lager.BakgrunnFerdigAsync();
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Finn("Møte")) with { Notat = "PRIVAT NOTAT" }, r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        await SendAsync(r);
        Assert.Equal([(true, "end,start"), (false, "description")], r.Google.Kall.Select(k => (k.Send, string.Join(",", k.Felt!.Select(p => p.Key).Order()))));
        Assert.Equal(("PRIVAT NOTAT", P(1, 6, 9)), (r.Finn("Møte").Notat, r.Finn("Møte").Start));
    });

    [Fact]
    public void N4_ny_gjest_uten_aa_sende_faar_ikke_e_post() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Møte", P(1, 6, 8), P(1, 6, 9), mer: u => u.Deltakere = [Rigg.Ola]);
        await r.HentAsync();
        r.Google.Feil = _ => (FalskGoogle.UtenNett, false);
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Finn("Møte")) with { Start = P(1, 6, 9), Slutt = P(1, 6, 10) }, r.Privat, Omfang.Alle, true);
        await r.Lager.BakgrunnFerdigAsync();
        var u2 = Utkast.Rediger(r.Finn("Møte"));
        r.Lager.LagreIBakgrunnen(u2 with { Deltakere = [.. u2.Deltakere, new("eva@example.com", "Eva")] }, r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        await SendAsync(r);
        Assert.False(r.Google.Kall.Single(k => k.Felt!.ToJsonString().Contains("eva@")).Send);
        Assert.True(r.Google.Kall.Single(k => k.Felt!.ContainsKey("start")).Send);
    });

    [Fact]
    public void N4_ny_hendelse_med_invitasjon_og_saa_en_stille_endring() => Kjor(async r =>
    {
        await r.HentAsync();
        r.Google.Feil = _ => (FalskGoogle.UtenNett, false);
        string id = r.Lager.LagreIBakgrunnen(Rigg.Ny("Møte") with { Deltakere = [Rigg.Ola] }, r.Privat, Omfang.Alle, true);
        await r.Lager.BakgrunnFerdigAsync();
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Lager.Hendelse(id)!) with { Notat = "Bare for meg" }, r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        await SendAsync(r);
        Assert.Equal([("opprett", true), ("endre", false)], r.Google.Kall.Select(k => (k.Hva, k.Send)));
        Assert.DoesNotContain("Bare for meg", r.Google.Kall[0].Felt!.ToJsonString());
        Assert.Equal("Bare for meg", Assert.Single(r.Google.Alt).Value.Str("description"));
        Assert.Equal("Bare for meg", Assert.Single(r.Paa(1, 6)).Notat);
    });

    [Fact]
    public void N4_serie_med_ulikt_sendevalg() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "s1", "Yoga", P(1, 4, 9), P(1, 4, 10), "RRULE:FREQ=DAILY;COUNT=10", u => u.Deltakere = [Rigg.Ola]);
        await r.HentAsync();
        r.Google.Feil = _ => (FalskGoogle.UtenNett, false);
        string id = r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Paa(1, 9).Single()) with { Start = P(1, 9, 11), Slutt = P(1, 9, 12) }, r.Privat, Omfang.DenneOgSenere, true);
        await r.Lager.BakgrunnFerdigAsync();
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Lager.Hendelse(id)!) with { Tittel = "Pilates" }, r.Privat, Omfang.DenneOgSenere, false);
        await r.Lager.BakgrunnFerdigAsync();
        await SendAsync(r);
        Assert.Null(r.Lager.Meldinger.Feil);
        Assert.Equal(2, r.Google.Alt.Count);
        Assert.Equal((5, 5), (r.Lager.AlleHendelser.Count(x => x.Tittel == "Yoga"), r.Lager.AlleHendelser.Count(x => x.Tittel == "Pilates")));
        Assert.Equal(P(1, 9, 11), r.Paa(1, 9).Single().Start);
        Assert.All(r.Google.Kall.Where(k => k.Felt!.ToJsonString().Contains("Pilates")), k => Assert.False(k.Send));
    });

    // ---- 5: gjest på møtet ----

    private static async Task<Hendelse> Gjesteserie(Rigg r)
    {
        r.Google.Legg(r.Privat, "s1", "Yoga", P(1, 4, 9), P(1, 4, 10), "RRULE:FREQ=DAILY;COUNT=10");
        r.Google.Alt[(r.Privat.Id, "s1")]["attendees"] = JsonNode.Parse("""[{"email":"ola@example.com","organizer":true},{"email":"kari@example.com","self":true}]""");
        await r.HentAsync();
        return r.Paa(1, 9).Single();
    }

    [Fact]
    public void N5_denne_og_senere_tilbys_ikke_og_stoppes_for_en_gjest() => Kjor(async r =>
    {
        var h = await Gjesteserie(r);
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(h) with { Notat = "mitt notat" }, r.Privat, Omfang.DenneOgSenere, true);
        await r.Lager.BakgrunnFerdigAsync();
        r.Lager.SlettIBakgrunnen(h, Omfang.DenneOgSenere, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Empty(r.Google.Kall);
        Assert.Equal(0, r.Lager.VenterPaaSending);
        Assert.NotNull(r.Lager.Meldinger.Feil);
        Assert.Equal("Yoga", Assert.Single(r.Paa(1, 9)).Tittel);
        Assert.DoesNotContain(SlettValg.Valg(h), v => v.Verdi is Slettehandling.Slett { Omfang: Omfang.DenneOgSenere });
        var s = new Skjema(r.Lager, new(r.Mappe, () => r.Naa), Utkast.Rediger(h), null, () => r.Naa, r.Vent.Vent);
        await s.StartAsync();
        s.SettNotat("mitt notat");
        Assert.DoesNotContain(Assert.IsType<Lagresteg.VelgOmfang>(s.Lagre()).Valg, v => v.Verdi == Omfang.DenneOgSenere);
        Assert.IsType<Lagresteg.Stoppet>(s.Lagre(Omfang.DenneOgSenere, false));
    });

    // ---- 6: skjemaet var åpent da svaret kom ----

    private static async Task<(Hendelse Gammel, string Id)> NyMensUtenNett(Rigg r, Func<Utkast, Utkast>? mer = null)
    {
        await r.HentAsync();
        r.Google.Feil = _ => (FalskGoogle.UtenNett, false);
        string id = r.Lager.LagreIBakgrunnen((mer ?? (x => x))(Rigg.Ny("Ny")), r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        var h = r.Lager.Hendelse(id)!;
        await SendAsync(r);
        return (h, id);
    }

    [Fact]
    public void N6_endring_med_den_midlertidige_id_en_kommer_fram() => Kjor(async r =>
    {
        var (h, _) = await NyMensUtenNett(r);
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(h) with { Tittel = "Endret", Notat = "viktig" }, r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Null(r.Lager.Meldinger.Feil);
        Assert.Equal(("Endret", "viktig"), (Assert.Single(r.Google.Alt).Value.Str("summary"), r.Google.Alt.Values.Single().Str("description")));
        Assert.Equal("Endret", Assert.Single(r.Paa(1, 6)).Tittel);
    });

    [Fact]
    public void N6_sletting_flytting_og_vedlegg_med_den_midlertidige_id_en() => Kjor(async r =>
    {
        var (h, _) = await NyMensUtenNett(r);
        r.Lager.Flytt(h, P(1, 8, 12));
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal(P(1, 8, 12), Assert.Single(r.Google.Alt).Value.Felt("start").Tid("dateTime"));
        r.Lager.SettVedlegg(h, [new("Sak", "https://example.com/sak")]);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Single(r.Google.Alt.Values.Single().Rader("attachments"));
        Assert.Equal(P(1, 8, 12), Assert.Single(r.Google.Alt).Value.Felt("start").Tid("dateTime"));   // flyttingen står
        r.Lager.SlettIBakgrunnen(h, Omfang.DenneBare, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Empty(r.Google.Alt);
        Assert.DoesNotContain(r.Lager.AlleHendelser, x => x.Tittel == "Ny");
    });

    [Fact]
    public void N6_ny_serie_endret_med_den_midlertidige_id_en() => Kjor(async r =>
    {
        var (h, _) = await NyMensUtenNett(r, u => u with { Gjentakelse = new() { Hyppighet = Hyppighet.Ukentlig, Til = P(1, 27) } });
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(h) with { Tittel = "Kor" }, r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Null(r.Lager.Meldinger.Feil);
        Assert.Equal([6, 13, 20, 27], r.Lager.AlleHendelser.Where(x => x.Tittel == "Kor").Select(x => Tid.Dagtall(x.Start)).Order());
    });

    // ---- 7: en konto uten innlogging ----

    [Fact]
    public void N7_en_konto_uten_innlogging_holder_ikke_igjen_de_andre() => Kjor(async r =>
    {
        r.Google.Legg(r.Annen, "b1", "Styremøte", P(1, 6, 8), P(1, 6, 9));
        r.Google.Legg(r.Privat, "a1", "Frokost", P(1, 6, 8), P(1, 6, 9));
        await r.HentAsync();
        bool forst = true;
        r.Google.Feil = h => h == "endre" && forst ? (new GoogleFeil(GoogleFeiltype.MaaLoggeInn, "x", 401), false) : null;
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Finn("Styremøte")) with { Tittel = "S2" }, r.Annen, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        r.Google.Feil = h => null;
        r.Google.FeilKonto = Rigg.B;
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Finn("Frokost")) with { Tittel = "F2" }, r.Privat, Omfang.Alle, false);
        r.Lager.LagreIBakgrunnen(Rigg.Ny("Privat ny"), r.Privat, Omfang.Alle, false);
        r.Lager.LagreIBakgrunnen(Rigg.Ny("Styre ny"), r.Annen, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal(2, r.Lager.VenterPaaSending);
        Assert.Contains("F2", Titler(r));
        Assert.Contains("Privat ny", Titler(r));
        r.Google.FeilKonto = null;
        await SendAsync(r);
        Assert.Equal(["F2", "Privat ny", "S2", "Styre ny"], Titler(r));
    });

    // ---- 8: svaret på den forrige ble borte ----

    [Fact]
    public void N8_delt_serie_uten_svar_og_saa_endret() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "s1", "Yoga", P(1, 4, 9), P(1, 4, 10), "RRULE:FREQ=DAILY;COUNT=10");
        await r.HentAsync();
        int n = 0;
        r.Google.Feil = x => x == "opprett" && ++n == 1 ? (FalskGoogle.Tidsavbrudd, true) : null;
        string id = r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Paa(1, 9).Single()) with { Tittel = "Pilates" }, r.Privat, Omfang.DenneOgSenere, false);
        await r.Lager.BakgrunnFerdigAsync();
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Lager.Hendelse(id)!) with { Tittel = "Pilates 2", Start = P(1, 9, 18), Slutt = P(1, 9, 19) }, r.Privat, Omfang.DenneOgSenere, false);
        await r.Lager.BakgrunnFerdigAsync();
        await SendAsync(r);
        Assert.Null(r.Lager.Meldinger.Feil);
        Assert.Equal(["Pilates 2", "Yoga"], Titler(r));
        Assert.Equal(P(1, 9, 18), Hos(r, "Pilates 2").Felt("start").Tid("dateTime"));
        Assert.Equal((5, 5), (r.Lager.AlleHendelser.Count(x => x.Tittel == "Yoga"), r.Lager.AlleHendelser.Count(x => x.Tittel == "Pilates 2")));
    });

    [Fact]
    public void N8_flyttet_til_annen_konto_uten_svar_og_saa_endret() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Frokost", P(1, 6, 8), P(1, 6, 9));
        await r.HentAsync();
        int n = 0;
        r.Google.Feil = x => x == "opprett" && ++n == 1 ? (FalskGoogle.Tidsavbrudd, true) : null;
        string id = r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Finn("Frokost")), r.Annen, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Lager.Hendelse(id)!) with { Tittel = "Brunsj", Start = P(1, 6, 11), Slutt = P(1, 6, 12) }, r.Annen, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        await SendAsync(r);
        Assert.Null(r.Lager.Meldinger.Feil);
        Assert.Equal(["Brunsj"], Titler(r));
        Assert.Equal(P(1, 6, 11), Hos(r, "Brunsj").Felt("start").Tid("dateTime"));
        Assert.Equal("Brunsj", Assert.Single(r.Paa(1, 6)).Tittel);
    });

    [Fact]
    public void N8_ny_hendelse_uten_svar_og_saa_endret() => Kjor(async r =>
    {
        await r.HentAsync();
        int n = 0;
        r.Google.Feil = x => x == "opprett" && ++n == 1 ? (FalskGoogle.Tidsavbrudd, true) : null;
        string id = r.Lager.LagreIBakgrunnen(Rigg.Ny("Middag"), r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Lager.Hendelse(id)!) with { Varsel = 30, Sted = "Kafé" }, r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        await SendAsync(r);
        var o = Assert.Single(r.Google.Alt).Value;
        Assert.Equal(("Kafé", 30), (o.Str("location"), Assert.Single(r.Paa(1, 6)).Varsel));
    });

    // ---- 10: alle avviste endringer ----

    [Fact]
    public void N10_alle_avviste_kan_proves_igjen() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "En", P(1, 6, 8), P(1, 6, 9));
        r.Google.Legg(r.Privat, "a2", "To", P(1, 6, 8), P(1, 6, 9));
        await r.HentAsync();
        r.Google.Feil = _ => (FalskGoogle.UtenNett, false);
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Finn("En")) with { Tittel = "En2" }, r.Privat, Omfang.Alle, false);
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Finn("To")) with { Tittel = "To2" }, r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        r.Google.Feil = h => h == "endre" ? (new GoogleFeil(GoogleFeiltype.Server, "nei", 403), false) : null;
        await r.Lager.NettTilbakeAsync();
        await r.Lager.BakgrunnFerdigAsync();
        r.Google.Feil = null;
        await r.Lager.ProvIgjenAsync();
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal(["En2", "To2"], Titler(r));
    });

    // ---- 13: svar på invitasjon ----

    [Fact]
    public void N13_svaret_roerer_bare_min_egen_linje() => Kjor(async r =>
    {
        const string Liste = """[{"email":"ola@example.com","organizer":true},{"email":"kari@example.com","self":true},{"email":"eva@example.com","optional":true,"comment":"Kommer sent","additionalGuests":2}]""";
        r.Google.Legg(r.Privat, "a1", "Styremøte", P(1, 6, 8), P(1, 6, 9));
        r.Google.Alt[(r.Privat.Id, "a1")]["attendees"] = JsonNode.Parse(Liste);
        await r.HentAsync();
        await r.Lager.SvarAsync(r.Finn("Styremøte"), Motesvar.Ja);
        var fasit = JsonNode.Parse(Liste)!;
        fasit[1]!["responseStatus"] = "accepted";
        Assert.True(JsonNode.DeepEquals(fasit, r.Google.Kall[^1].Felt!["attendees"]), r.Google.Kall[^1].Felt!.ToJsonString());
        Assert.Equal(["attendees"], r.Google.Kall[^1].Felt!.Select(p => p.Key));
    });

    [Fact]
    public void N10_avviste_overlever_omstart_og_kan_forkastes_med_angre() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "En", P(1, 6, 8), P(1, 6, 9));
        await r.HentAsync();
        r.Google.Feil = h => h is "endre" or "opprett" ? (new GoogleFeil(GoogleFeiltype.Server, "nei", 400), false) : null;
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Finn("En")) with { Tittel = "En2" }, r.Privat, Omfang.Alle, false);
        r.Lager.LagreIBakgrunnen(Rigg.Ny("Ny"), r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal(["Endret: «En2»", "Ny: «Ny»"], r.Lager.IkkeSendt);
        Assert.Equal("En", Assert.Single(r.Paa(1, 6)).Tittel);   // skjermen viser det som faktisk ligger hos Google
        r.Lager.LagreNaa();
        r.Google.Feil = null;
        var nytt = r.NyttLager();
        Assert.Equal(2, nytt.Avviste.Count);
        r.Vent.HoldFra = 5;
        nytt.ForkastAvviste();
        Assert.Empty(nytt.Avviste);
        nytt.Meldinger.Boble!.Angre();
        r.Vent.Slipp();
        await nytt.ProvIgjenAsync();
        await nytt.BakgrunnFerdigAsync();
        Assert.Equal(["En2", "Ny"], Titler(r));
        Assert.Empty(nytt.IkkeSendt);
    });

    // ---- 9: angre på en ny hendelse ----

    [Fact]
    public void N9_angre_tar_den_som_ble_laget_selv_om_tittelen_er_endret_og_det_finnes_en_lik() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Møte på Teams", P(1, 6, 12), P(1, 6, 13));
        await r.HentAsync();
        string id = r.Lager.LagreIBakgrunnen(Rigg.Ny("Møte på Teams") with { Sted = "Teams" }, r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        await r.HentAsync();
        Assert.Equal(2, r.Google.Alt.Count);
        r.Lager.AngreNy(id);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal((r.Privat.Id, "a1"), Assert.Single(r.Google.Alt).Key);
        Assert.Equal("a1", Assert.Single(r.Paa(1, 6)).HendelseId);
        Assert.All(r.Google.Kall, k => Assert.False(k.Send));
    });

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void N9_angre_foer_svaret_er_her(bool komFram) => Kjor(async r =>
    {
        await r.HentAsync();
        r.Google.Feil = h => h == "opprett" ? (FalskGoogle.Tidsavbrudd, komFram) : null;
        string id = r.Lager.LagreIBakgrunnen(Rigg.Ny("Feil"), r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        r.Google.Feil = null;
        r.Lager.AngreNy(id);
        await r.Lager.BakgrunnFerdigAsync();
        await r.HentAsync();
        Assert.Empty(r.Google.Alt);
        Assert.Empty(r.Paa(1, 6));
        Assert.Equal(0, r.Lager.VenterPaaSending);
    });

    [Fact]
    public void N9_angre_paa_en_ny_serie_tar_hele() => Kjor(async r =>
    {
        await r.HentAsync();
        string id = r.Lager.LagreIBakgrunnen(Rigg.Ny("Kor") with { Gjentakelse = new() { Hyppighet = Hyppighet.Ukentlig, Til = P(1, 27) } }, r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        r.Lager.AngreNy(id);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Empty(r.Google.Alt);
        Assert.DoesNotContain(r.Lager.AlleHendelser, h => h.Tittel == "Kor");
    });

    // ---- 14: vedlegg som kommer fram sent ----

    [Fact]
    public void N14_vedlegget_legges_paa_hendelsen_slik_den_er_naa() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Møte", P(1, 6, 8), P(1, 6, 9), mer: u => u.Vedlegg = [new("Sak 1", "https://example.com/1")]);
        await r.HentAsync();
        var h = r.Finn("Møte");   // skjermen da opplastingen begynte
        r.Lager.EndreVedlegg(h, v => [.. v, new("Sak 2", "https://example.com/2")]);
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(h) with { Tittel = "Nytt navn" }, r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        ((JsonArray)r.Google.Alt[(r.Privat.Id, "a1")]["attachments"]!).Add(new JsonObject { ["fileUrl"] = "https://example.com/andre", ["title"] = "Fra en annen" });
        r.Lager.EndreVedlegg(h, v => [.. v, new("Sak 3", "https://example.com/3")]);
        await r.Lager.BakgrunnFerdigAsync();
        var o = Assert.Single(r.Google.Alt).Value;
        Assert.Equal("Nytt navn", o.Str("summary"));
        Assert.Equal(["Fra en annen", "Sak 1", "Sak 2", "Sak 3"], o.Rader("attachments").Select(v => v.Str("title")).Order());
    });

    // ---- 15: uventet feil ----

    [Fact]
    public void N15_en_uventet_feil_sperrer_ikke_koen() => Kjor(async r =>
    {
        await r.HentAsync();
        int n = 0;
        r.Google.Feil = h => h == "opprett" && ++n == 1 ? throw new InvalidOperationException("oppdiktet") : null;
        r.Lager.LagreIBakgrunnen(Rigg.Ny("En"), r.Privat, Omfang.Alle, false);
        r.Lager.LagreIBakgrunnen(Rigg.Ny("To"), r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal(["To"], Titler(r));
        Assert.Equal("Ny: «En»", Assert.Single(r.Lager.IkkeSendt));
        Assert.NotNull(r.Lager.Meldinger.Feil);
        await r.Lager.ProvIgjenAsync();
        Assert.Equal(["En", "To"], Titler(r));
    });

    [Fact]
    public void N15_google_nede_for_en_endring_stopper_ikke_de_andre() => Kjor(async r =>
    {
        await r.HentAsync();
        int n = 0;
        r.Google.Feil = h => h == "opprett" && ++n == 1 ? (new GoogleFeil(GoogleFeiltype.Server, "nede", 500), false) : null;
        r.Lager.LagreIBakgrunnen(Rigg.Ny("En"), r.Privat, Omfang.Alle, false);
        r.Lager.LagreIBakgrunnen(Rigg.Ny("To"), r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        await r.Lager.NettTilbakeAsync();
        Assert.Equal(["En", "To"], Titler(r));
        Assert.Null(r.Lager.Meldinger.Feil);
    });

    // ---- 18: det som skal følge med ----

    private static void Pynt(Rigg r, string id)
    {
        var o = r.Google.Alt[(r.Privat.Id, id)];
        (o["colorId"], o["visibility"], o["transparency"]) = ("11", "private", "transparent");
        o["conferenceData"] = JsonNode.Parse("""{"conferenceId":"abc","entryPoints":[{"entryPointType":"video","uri":"https://meet.google.com/abc-defg-hij"}]}""");
    }
    private static void HarPynt(JsonObject o) => Assert.Equal(("11", "private", "transparent", "abc"), (o.Str("colorId"), o.Str("visibility"), o.Str("transparency"), o.Felt("conferenceData").Str("conferenceId")));

    [Fact]
    public void N18_videomote_farge_og_synlighet_folger_med_til_annen_konto_og_ved_kopi_og_deling() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Møte", P(1, 6, 8), P(1, 6, 9));
        r.Google.Legg(r.Privat, "s1", "Yoga", P(1, 4, 9), P(1, 4, 10), "RRULE:FREQ=DAILY;COUNT=10");
        Pynt(r, "a1"); Pynt(r, "s1");
        await r.HentAsync();
        var d = new Dupliser(r.Lager, r.Lager.AlleHendelser.Single(h => h.HendelseId == "a1"));
        d.Veksle(P(1, 20));
        d.Lagre();
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Paa(1, 9).Single()) with { Tittel = "Pilates" }, r.Privat, Omfang.DenneOgSenere, false);
        await r.Lager.BakgrunnFerdigAsync();
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Lager.AlleHendelser.Single(h => h.HendelseId == "a1")), r.Annen, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Null(r.Lager.Meldinger.Feil);
        Assert.Equal(4, r.Google.Alt.Count);
        Assert.All(r.Google.Alt.Values, HarPynt);
        Assert.DoesNotContain(r.Google.Alt.Keys, k => k.Id == "a1");
    });

    [Fact]
    public void N18_sier_fra_foer_et_mote_med_gjester_flyttes_til_en_annen_konto() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Møte", P(1, 6, 8), P(1, 6, 9), mer: u => u.Deltakere = [Rigg.Ola]);
        await r.HentAsync();
        var s = new Skjema(r.Lager, new(r.Mappe, () => r.Naa), Utkast.Rediger(r.Finn("Møte")), null, () => r.Naa, r.Vent.Vent);
        await s.StartAsync();
        s.VelgKalender(r.Felles.Id);
        Assert.IsType<Lagresteg.VelgSending>(s.Lagre());   // samme konto: samme møte
        s.VelgKalender(r.Annen.Id);
        Assert.Contains("kari@forening.example.com", Assert.IsType<Lagresteg.BekreftFlytting>(s.Lagre()).Tekst);
        Assert.IsType<Lagresteg.VelgSending>(s.Lagre(flytt: true));
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Empty(r.Google.Kall);
        Assert.IsType<Lagresteg.Lagret>(s.Lagre(send: false, flytt: true));
        await r.Lager.BakgrunnFerdigAsync();
        Assert.All(r.Google.Kall, k => Assert.False(k.Send));
    });

    // ---- Småting i motoren ----

    [Fact]
    public void Feilet_kalenderliste_for_en_konto_synes_og_hentes_igjen() => Kjor(async r =>
    {
        r.Google.Legg(r.Annen, "b1", "Styremøte", P(1, 6, 8), P(1, 6, 9));
        int n = 0;
        r.Google.Feil = h => h == "kalendere" && ++n == 2 ? (FalskGoogle.Tidsavbrudd, false) : null;
        await r.HentAsync();
        Assert.Contains("kalenderlista til kari@forening.example.com", r.Lager.IkkeHentet);
        await r.Lager.HentRundtAsync(r.Naa, vist: true);
        Assert.Empty(r.Lager.IkkeHentet);
        Assert.Equal("Styremøte", Assert.Single(r.Paa(1, 6)).Tittel);
    });

    [Fact]
    public void Angre_venter_paa_mikrofonen() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Frokost", P(1, 6, 8), P(1, 6, 9));
        await r.HentAsync();
        bool snakker = true;
        r.Vent.Luft = true;
        r.Lager.HoldBoble = () => snakker;
        r.Lager.SlettIBakgrunnen(r.Finn("Frokost"), Omfang.DenneBare, false);
        await Task.Delay(100);
        Assert.Empty(r.Google.Kall);
        r.Lager.Meldinger.Boble!.Angre();
        snakker = false;
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Empty(r.Google.Kall);
        Assert.Single(r.Paa(1, 6));
    });

    [Fact]
    public void En_annen_forekomst_folger_med_naar_serien_deles_foer_den_er_sendt() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "s1", "Yoga", P(1, 4, 9), P(1, 4, 10), "RRULE:FREQ=DAILY;COUNT=10");
        await r.HentAsync();
        var elleve = r.Paa(1, 11).Single();
        r.Google.Feil = _ => (FalskGoogle.UtenNett, false);
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Paa(1, 9).Single()) with { Tittel = "Pilates" }, r.Privat, Omfang.DenneOgSenere, false);
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(elleve) with { Notat = "Ta med matte" }, r.Privat, Omfang.DenneBare, false);
        await r.Lager.BakgrunnFerdigAsync();
        await SendAsync(r);
        Assert.Null(r.Lager.Meldinger.Feil);
        Assert.Equal(("Pilates", "Ta med matte"), (Assert.Single(r.Paa(1, 11)).Tittel, r.Paa(1, 11).Single().Notat));
        Assert.Equal(10, r.Lager.AlleHendelser.Count(h => h.Tittel is "Yoga" or "Pilates"));
    });

    // ---- 1: utlogging Tor ikke har valgt ----

    private static Motor NyMotor(Rigg r, FalskServer s, FalskHttp http) => new(s, r.Mappe, handler: http, klokke: () => r.Naa, vent: r.Vent.Vent, nokler: r.Nokler);

    private static FalskHttp Http(Rigg r) => new((m, kropp) =>
    {
        string url = m.RequestUri!.AbsoluteUri;
        if (url.Contains("calendarList")) return FalskHttp.Json("""{"items":[{"id":"kari@example.com","summary":"Kari","accessRole":"owner","primary":true}]}""");
        if (m.Method == HttpMethod.Post) return FalskHttp.Json(kropp);
        return FalskHttp.Json("""{"items":[]}""");
    });

    [Fact]
    public void N1_mister_innloggingen_beholder_alt_og_sender_naar_samme_konto_er_inne_igjen() => Enkelttraad.Kjor(async () =>
    {
        var r = new Rigg();
        var (s, http) = (new FalskServer(), Http(r));
        using var m = NyMotor(r, s, http);
        await m.OppdaterAsync();
        await s.LoggUtAsync();   // serveren nektet å fornye innloggingen
        await m.InnloggingEndretAsync();
        m.Lager.LagreIBakgrunnen(Rigg.Ny("Usendt"), m.Lager.Standard!, Omfang.Alle, false);
        await m.Lager.BakgrunnFerdigAsync();
        Assert.Equal((1, "Usendt"), (m.Lager.VenterPaaSending, m.Lager.Hendelser(P(1, 6)).Single().Tittel));
        Assert.NotEmpty(m.Lager.Kalendere);
        Assert.DoesNotContain(http.Kall, k => k.Metode == "POST");

        await m.LoggInnAsync("kari@example.com", "x");
        await m.Lager.BakgrunnFerdigAsync();
        Assert.Single(http.Kall, k => k.Metode == "POST" && k.Kropp.Contains("Usendt"));
        Assert.Equal(0, m.Lager.VenterPaaSending);
    });

    [Fact]
    public void N1_en_annen_konto_sender_aldri_koen_men_den_kommer_tilbake() => Enkelttraad.Kjor(async () =>
    {
        var r = new Rigg();
        var (s, http) = (new FalskServer(), Http(r));
        using var m = NyMotor(r, s, http);
        await m.OppdaterAsync();
        await s.LoggUtAsync();
        m.Lager.LagreIBakgrunnen(Rigg.Ny("Usendt"), m.Lager.Standard!, Omfang.Alle, false);
        s.Navn = "ola@example.com";
        await m.LoggInnAsync("ola@example.com", "x");
        await m.Lager.BakgrunnFerdigAsync();
        Assert.DoesNotContain(http.Kall, k => k.Metode == "POST");
        Assert.Equal(0, m.Lager.VenterPaaSending);
        Assert.Empty(m.Lager.Hendelser(P(1, 6)));
        s.Navn = "Kari@Example.com ";
        await m.LoggInnAsync("kari@example.com", "x");
        await m.Lager.BakgrunnFerdigAsync();
        Assert.Single(http.Kall, k => k.Metode == "POST" && k.Kropp.Contains("Usendt"));
    });

    [Fact]
    public void N1_logg_ut_sier_foerst_hva_som_gaar_tapt() => Enkelttraad.Kjor(async () =>
    {
        var r = new Rigg();
        var (s, http) = (new FalskServer(), Http(r));
        using var m = NyMotor(r, s, http);
        await m.OppdaterAsync();
        r.Google.Feil = _ => (FalskGoogle.UtenNett, false);
        s.ErInnlogget = false;
        m.Lager.LagreIBakgrunnen(Rigg.Ny("Usendt"), m.Lager.Standard!, Omfang.Alle, false);
        await m.Lager.BakgrunnFerdigAsync();
        Assert.Equal(["Ny: «Usendt»"], m.IkkeSendt);
        await m.LoggUtAsync();
        Assert.Empty(m.IkkeSendt);
        Assert.Empty(m.Lager.Kalendere);
    });

    // ---- 16: låst køfil ----

    [Fact]
    public void N16_det_som_ble_lagret_mens_fila_var_laast_overlever_omstart() => Kjor(async r =>
    {
        await r.HentAsync();
        r.Google.Feil = _ => (FalskGoogle.UtenNett, false);
        r.Lager.LagreIBakgrunnen(Rigg.Ny("Gammel"), r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        r.Lager.LagreNaa();
        string fil = Path.Combine(r.Mappe, "almanakk-ko.json");
        using (File.Open(fil, FileMode.Open, FileAccess.ReadWrite, FileShare.None))
        {
            var laast = r.NyttLager();
            laast.LagreIBakgrunnen(Rigg.Ny("Fersk"), r.Privat, Omfang.Alle, false);
            await laast.BakgrunnFerdigAsync();
            laast.LagreNaa();
        }
        var nytt = r.NyttLager();
        Assert.Equal(["Ny: «Gammel»", "Ny: «Fersk»"], nytt.IkkeSendt);
        Assert.Equal(2, nytt.Hendelser(P(1, 6)).Count);
        Assert.Equal(["almanakk-ko.json"], Directory.GetFiles(r.Mappe, "almanakk-ko*").Select(Path.GetFileName));
        // Låst mens den skrives: alt er med likevel
        using (File.Open(fil, FileMode.Open, FileAccess.ReadWrite, FileShare.None))
            nytt.LagreIBakgrunnen(Rigg.Ny("Tredje"), r.Privat, Omfang.Alle, false);
        Assert.Equal(3, r.NyttLager().IkkeSendt.Count);
    });

    [Fact]
    public void N16_laast_koefil_leses_ikke_som_tom_og_skrives_aldri_over() => Kjor(async r =>
    {
        await r.HentAsync();
        r.Google.Feil = _ => (FalskGoogle.UtenNett, false);
        r.Lager.LagreIBakgrunnen(Rigg.Ny("Gammel"), r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        r.Lager.LagreNaa();
        string fil = Path.Combine(r.Mappe, "almanakk-ko.json"), foer = File.ReadAllText(fil);
        Kalenderlager nytt;
        using (File.Open(fil, FileMode.Open, FileAccess.ReadWrite, FileShare.None))
        {
            nytt = r.NyttLager();
            nytt.LagreIBakgrunnen(Rigg.Ny("Fersk"), r.Privat, Omfang.Alle, false);
            await nytt.BakgrunnFerdigAsync();
        }
        Assert.Contains("Gammel", File.ReadAllText(fil));
        r.Google.Feil = null;
        await nytt.NettTilbakeAsync();
        await nytt.BakgrunnFerdigAsync();
        Assert.Equal(["Fersk", "Gammel"], Titler(r));
    });
}
