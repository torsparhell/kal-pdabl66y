using System.Text.Json.Nodes;

namespace Almanakk.Core.Tests;

public class LagerTests
{
    private static DateTimeOffset P(int m, int d, int t = 0, int min = 0) => Tid.Paa(2027, m, d, t, min);
    private static void Kjor(Func<Rigg, Task> test) => Enkelttraad.Kjor(() => test(new Rigg()));

    [Fact]
    public void Henter_viser_og_husker_paa_disk() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Frokost", P(1, 6, 8), P(1, 6, 9));
        r.Google.Legg(r.Felles, "a2", "Ferie", P(1, 6), P(1, 7), mer: u => u.HeleDagen = true);
        await r.HentAsync();
        Assert.Equal(["Ferie", "Frokost"], r.Paa(1, 6).Select(h => h.Tittel));
        Assert.Equal(["Ferie"], r.Paa(1, 7).Select(h => h.Tittel));
        r.Lager.LagreNaa();
        r.Google.Feil = _ => (FalskGoogle.UtenNett, false);
        r.Nokler.Feil = FalskGoogle.UtenNett;
        var uten = r.NyttLager();
        Assert.Equal(2, uten.Hendelser(P(1, 6)).Count);
        await uten.OppdaterAsync(r.Naa);
        Assert.Equal(2, uten.Hendelser(P(1, 6)).Count);
        Assert.Null(uten.Meldinger.Feil);
    });

    [Fact]
    public void En_konto_uten_innlogging_stopper_ikke_de_andre() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Frokost", P(1, 6, 8), P(1, 6, 9));
        int n = 0;
        r.Google.Feil = hva => hva == "kalendere" && ++n == 2 ? (new GoogleFeil(GoogleFeiltype.MaaLoggeInn, "Logg inn"), false) : null;
        await r.HentAsync();
        Assert.Single(r.Paa(1, 6));
        Assert.Equal([Rigg.B], r.Lager.TrengerInnlogging);
        Assert.Null(r.Lager.Meldinger.Feil);
    });

    [Fact]
    public void Ny_hendelse_vises_straks_og_faar_id_fra_utkastet() => Kjor(async r =>
    {
        await r.HentAsync();
        var u = Rigg.Ny("Middag");
        string id = r.Lager.LagreIBakgrunnen(u, r.Privat, Omfang.Alle, false);
        Assert.Equal("Middag", r.Lager.Hendelse(id)!.Tittel);
        Assert.True(Kalenderlager.ErLokal(id));
        await r.Lager.BakgrunnFerdigAsync();
        var h = Assert.Single(r.Paa(1, 6));
        Assert.Equal(GoogleKalender.KlientId(u.Id), h.HendelseId);
        Assert.False(Assert.Single(r.Google.Kall).Send);
    });

    [Fact]
    public void Nytt_forsok_etter_borte_svar_gir_aldri_dublett() => Kjor(async r =>
    {
        await r.HentAsync();
        int forsok = 0;
        r.Google.Feil = hva => hva == "opprett" && ++forsok == 1 ? (FalskGoogle.Tidsavbrudd, true) : null;
        r.Lager.LagreIBakgrunnen(Rigg.Ny("Middag") with { Deltakere = [Rigg.Ola] }, r.Privat, Omfang.Alle, true);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal(1, r.Lager.VenterPaaSending);
        await r.Lager.NettTilbakeAsync();
        Assert.Equal(0, r.Lager.VenterPaaSending);
        Assert.Single(r.Google.Alt);
        Assert.Single(r.Google.Kall);   // én invitasjon
        Assert.Single(r.Paa(1, 6));
    });

    [Fact]
    public void Uten_nett_ligger_endringen_i_koen_ogsaa_etter_omstart() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Frokost", P(1, 6, 8), P(1, 6, 9));
        await r.HentAsync();
        r.Google.Feil = _ => (FalskGoogle.UtenNett, false);
        r.Lager.LagreIBakgrunnen(Rigg.Ny("Ny uten nett"), r.Privat, Omfang.Alle, false);
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Finn("Frokost")) with { Tittel = "Brunsj" }, r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        r.Lager.LagreNaa();
        Assert.Equal(["Brunsj", "Ny uten nett"], r.Paa(1, 6).Select(h => h.Tittel));
        r.Google.Feil = null;
        var nytt = r.NyttLager();
        Assert.Equal(2, nytt.VenterPaaSending);
        await nytt.OppdaterAsync(r.Naa);
        await nytt.BakgrunnFerdigAsync();
        Assert.Equal(["Brunsj", "Ny uten nett"], nytt.Hendelser(P(1, 6)).Select(h => h.Tittel));
        Assert.Equal(2, r.Google.Alt.Count);
    });

    [Fact]
    public void Ny_hendelse_endret_foer_den_er_sendt_blir_en() => Kjor(async r =>
    {
        await r.HentAsync();
        r.Google.Feil = _ => (FalskGoogle.UtenNett, false);
        string id = r.Lager.LagreIBakgrunnen(Rigg.Ny("Kladd"), r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Lager.Hendelse(id)!) with { Tittel = "Ferdig" }, r.Privat, Omfang.Alle, false);
        Assert.Equal(1, r.Lager.VenterPaaSending);
        r.Google.Feil = null;
        await r.Lager.NettTilbakeAsync();
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal("Ferdig", Assert.Single(r.Google.Alt).Value.Str("summary"));
        Assert.Equal("Ferdig", Assert.Single(r.Paa(1, 6)).Tittel);
    });

    [Fact]
    public void Slett_kan_angres_uten_at_noe_er_sendt() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Frokost", P(1, 6, 8), P(1, 6, 9));
        await r.HentAsync();
        r.Vent.HoldFra = 6;
        r.Lager.SlettIBakgrunnen(r.Finn("Frokost"), Omfang.DenneBare, false);
        Assert.Empty(r.Paa(1, 6));
        await Task.Yield();
        r.Lager.Meldinger.Boble!.Angre();
        r.Vent.Slipp();
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Single(r.Paa(1, 6));
        Assert.Empty(r.Google.Kall);
        Assert.Null(r.Lager.Meldinger.Boble);

        r.Lager.SlettIBakgrunnen(r.Finn("Frokost"), Omfang.DenneBare, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Empty(r.Google.Alt);
    });

    [Fact]
    public void Slettet_hendelse_kommer_ikke_tilbake_ved_henting() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Frokost", P(1, 6, 8), P(1, 6, 9));
        await r.HentAsync();
        r.Vent.HoldFra = 6;
        r.Lager.SlettIBakgrunnen(r.Finn("Frokost"), Omfang.DenneBare, false);
        await r.Lager.OppdaterAsync(r.Naa);
        Assert.Empty(r.Paa(1, 6));
        r.Vent.Slipp();
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Empty(r.Google.Alt);
    });

    [Fact]
    public void Bare_det_som_er_endret_sendes() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Frokost", P(1, 6, 8), P(1, 6, 9), mer: u => { u.Notat = "Ta med brød"; u.Deltakere = [Rigg.Ola]; });
        await r.HentAsync();
        // Ola svarer ja på en annen enhet i mellomtiden
        r.Google.Alt[(r.Privat.Id, "a1")]["attendees"]![0]!["responseStatus"] = "accepted";
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Finn("Frokost")) with { Sted = "Kafé" }, r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal(["location"], r.Google.Kall.Single().Felt!.Select(p => p.Key));
        var u = Utkast.Rediger(r.Finn("Frokost"));
        u.Deltakere = [.. u.Deltakere.Select(d => d with { Status = null }), new("eva@example.com")];
        r.Lager.LagreIBakgrunnen(u with { Eksisterende = r.Finn("Frokost") with { Deltakere = [Rigg.Ola] } }, r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        var til = r.Google.Kall[^1].Felt!["attendees"]!.AsArray();
        Assert.Equal(["accepted", null], til.Select(d => d.Str("responseStatus")));
    });

    [Fact]
    public void Avvist_endring_gir_banner_og_kan_proves_igjen() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Frokost", P(1, 6, 8), P(1, 6, 9));
        await r.HentAsync();
        r.Google.Feil = hva => hva == "endre" ? (new GoogleFeil(GoogleFeiltype.Server, "Google avviste endringen (HTTP 400).", 400), false) : null;
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Finn("Frokost")) with { Tittel = "Brunsj" }, r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal("Google Kalender · feilkode HTTP 400", r.Lager.Meldinger.Feil!.Overskrift);
        Assert.DoesNotContain("…", r.Lager.Meldinger.Feil.Tekst);
        Assert.Equal("Frokost", Assert.Single(r.Paa(1, 6)).Tittel);
        r.Google.Feil = null;
        await r.Lager.ProvIgjenAsync();
        Assert.Equal("Brunsj", Assert.Single(r.Paa(1, 6)).Tittel);
        Assert.Null(r.Lager.Meldinger.Feil);
    });

    [Fact]
    public void Flytt_til_annen_kalender_samme_konto_beholder_id() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Frokost", P(1, 6, 8), P(1, 6, 9));
        await r.HentAsync();
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Finn("Frokost")), r.Felles, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal((r.Felles.Id, "a1"), Assert.Single(r.Google.Alt).Key);
        Assert.Equal(r.Felles.Id, Assert.Single(r.Paa(1, 6)).KalenderNokkel);
    });

    [Fact]
    public void Flytt_til_annen_konto_lager_ny_og_tar_bort_den_gamle() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Frokost", P(1, 6, 8), P(1, 6, 9));
        await r.HentAsync();
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Finn("Frokost")), r.Annen, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal(r.Annen.Id, Assert.Single(r.Google.Alt).Key.Kalender);
        Assert.Equal(r.Annen.Id, Assert.Single(r.Paa(1, 6)).KalenderNokkel);
    });

    [Fact]
    public void Invitasjon_blir_aldri_en_skyggekopi_paa_en_annen_konto() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Styremøte", P(1, 6, 8), P(1, 6, 9));
        r.Google.Alt[(r.Privat.Id, "a1")]["attendees"] = JsonNode.Parse("""[{"email":"ola@example.com","organizer":true},{"email":"kari@example.com","self":true}]""");
        await r.HentAsync();
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(r.Finn("Styremøte")), r.Annen, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Empty(r.Google.Kall);
        Assert.Equal(r.Privat.Id, Assert.Single(r.Paa(1, 6)).KalenderNokkel);
        Assert.Contains("invitert", r.Lager.Meldinger.Feil!.Tekst);
    });

    [Fact]
    public void Svar_beholder_andres_ferske_svar_og_sender_ingenting() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Styremøte", P(1, 6, 8), P(1, 6, 9));
        r.Google.Alt[(r.Privat.Id, "a1")]["attendees"] = JsonNode.Parse("""[{"email":"ola@example.com","organizer":true},{"email":"kari@example.com","self":true},{"email":"eva@example.com"}]""");
        await r.HentAsync();
        Assert.True(r.Lager.KanSvare(r.Finn("Styremøte")));
        r.Google.Alt[(r.Privat.Id, "a1")]["attendees"]![2]!["responseStatus"] = "declined";
        await r.Lager.SvarAsync(r.Finn("Styremøte"), Motesvar.Ja);
        var k = Assert.Single(r.Google.Kall);
        Assert.False(k.Send);
        Assert.Equal([null, "accepted", "declined"], k.Felt!["attendees"]!.AsArray().Select(d => d.Str("responseStatus")));

        r.Google.Feil = _ => (FalskGoogle.UtenNett, false);
        await r.Lager.SvarAsync(r.Finn("Styremøte"), Motesvar.Nei);
        Assert.Equal(Motesvar.Ja, r.Finn("Styremøte").MittSvar());
        Assert.StartsWith("Svaret ble ikke lagret", r.Lager.Meldinger.Feil!.Tekst);
    });

    [Fact]
    public void Dra_med_deltakere_spor_foerst() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Møte", P(1, 6, 8), P(1, 6, 9), mer: u => u.Deltakere = [Rigg.Ola]);
        r.Google.Legg(r.Privat, "a2", "Alene", P(1, 6, 8), P(1, 6, 9));
        await r.HentAsync();
        r.Vent.HoldFra = 5;
        var f = r.Lager.Flytt(r.Finn("Møte"), P(1, 7, 8))!;
        Assert.Empty(r.Google.Kall);
        Assert.Equal("Møte", r.Paa(1, 6)[0].Tittel);
        r.Lager.Flytt(f, send: true);
        await Task.Delay(20);
        Assert.True(r.Google.Kall.Single(k => k.Id == "a1").Send);
        Assert.Null(r.Lager.Meldinger.Boble);

        Assert.Null(r.Lager.FlyttTilDagenEtter(r.Finn("Alene")));
        Assert.Equal("Flyttet til torsdag 7. januar", r.Lager.Meldinger.Boble!.Tekst);
        r.Lager.Meldinger.Boble.Angre();
        r.Vent.Slipp();
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal(P(1, 6, 8), r.Finn("Alene").Start);
        Assert.All(r.Google.Kall.Where(k => k.Id == "a2"), k => Assert.False(k.Send));
    });

    [Fact]
    public void Heldags_flyttet_over_vintertid_beholder_lengden() => Kjor(async r =>
    {
        r.Naa = P(10, 20);
        r.Google.Legg(r.Privat, "a1", "Tur", P(10, 30), P(10, 31), mer: u => u.HeleDagen = true);
        await r.HentAsync();
        r.Lager.Flytt(r.Finn("Tur"), P(10, 31));
        await r.Lager.BakgrunnFerdigAsync();
        var o = r.Google.Alt.Single().Value;
        Assert.Equal(("2027-10-31", "2027-11-02"), (o.Felt("start").Str("date"), o.Felt("end").Str("date")));
    });

    [Fact]
    public void Skjul_og_vis_igjen() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Bursdag Per", P(1, 6), P(1, 6), mer: u => u.HeleDagen = true);
        await r.HentAsync();
        r.Vent.HoldFra = 5;
        r.Lager.Skjul(r.Finn("Bursdag Per"), false);
        Assert.Empty(r.Paa(1, 6));
        Assert.Equal("«Bursdag Per» er skjult", r.Lager.Meldinger.Boble!.Tekst);
        r.Lager.Meldinger.Boble.Angre();
        Assert.Single(r.Paa(1, 6));
        r.Inn.Endre(i => i.SkjulBursdager = true);
        Assert.Empty(r.Paa(1, 6));
        Assert.Empty(r.Google.Kall);
        r.Vent.Slipp();
    });

    [Fact]
    public void Kalendersett_bestemmer_hva_som_vises() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Privat", P(1, 6, 8), P(1, 6, 9));
        r.Google.Legg(r.Felles, "a2", "Felles", P(1, 6, 8), P(1, 6, 9));
        await r.HentAsync();
        r.Inn.Veksle(r.Felles.Id, r.Lager.Kalendere.Select(k => k.Id));
        Assert.Equal(["Privat"], r.Paa(1, 6).Select(h => h.Tittel));
        r.Inn.VelgSett(null);
        Assert.Equal(2, r.Paa(1, 6).Count);
    });

    [Fact]
    public void Samme_kalender_fra_to_kontoer_vises_en_gang() => Kjor(async r =>
    {
        var kopi = r.Felles with { KontoId = Rigg.B, KanSkrive = false };
        r.Google.Kalendere.Add(kopi);
        r.Google.Legg(r.Felles, "a2", "Felles", P(1, 6, 8), P(1, 6, 9));
        r.Google.Legg(kopi, "a2", "Felles", P(1, 6, 8), P(1, 6, 9));
        await r.HentAsync();
        Assert.Equal(r.Felles.Id, Assert.Single(r.Paa(1, 6)).KalenderNokkel);
    });

    // ---- Serier ----

    private static async Task<Hendelse> Serie(Rigg r, string regel = "RRULE:FREQ=DAILY;COUNT=10", Action<Utkast>? mer = null)
    {
        r.Google.Legg(r.Privat, "s1", "Yoga", P(1, 4, 9), P(1, 4, 10), regel, mer);
        await r.HentAsync();
        return r.Paa(1, 9).Single(h => h.Tittel == "Yoga");   // nr. 6
    }

    [Fact]
    public void Denne_og_senere_deler_antallet() => Kjor(async r =>
    {
        var h = await Serie(r);
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(h) with { Tittel = "Pilates" }, r.Privat, Omfang.DenneOgSenere, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal(2, r.Google.Alt.Count);
        Assert.Equal((5, 5), (r.Lager.AlleHendelser.Count(x => x.Tittel == "Yoga"), r.Lager.AlleHendelser.Count(x => x.Tittel == "Pilates")));
        Assert.Equal(["opprett", "endre"], r.Google.Kall.Select(k => k.Hva));   // den nye før den gamle kortes av
        Assert.Equal("Pilates", Assert.Single(r.Paa(1, 9)).Tittel);
    });

    [Fact]
    public void Denne_og_senere_prover_igjen_uten_to_nye_serier() => Kjor(async r =>
    {
        var h = await Serie(r);
        int n = 0;
        r.Google.Feil = hva => hva == "endre" && ++n == 1 ? (FalskGoogle.Tidsavbrudd, false) : null;
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(h) with { Tittel = "Pilates" }, r.Privat, Omfang.DenneOgSenere, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal(1, r.Lager.VenterPaaSending);
        await r.Lager.NettTilbakeAsync();
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal(2, r.Google.Alt.Count);
        Assert.Equal((5, 5), (r.Lager.AlleHendelser.Count(x => x.Tittel == "Yoga"), r.Lager.AlleHendelser.Count(x => x.Tittel == "Pilates")));
    });

    [Fact]
    public void Hele_serien_flyttes_en_time_og_beholder_unntak() => Kjor(async r =>
    {
        var h = await Serie(r);
        await r.Lager.SlettAsync(r.Paa(1, 6).Single(), Omfang.DenneBare, false);
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(h) with { Start = P(1, 9, 11), Slutt = P(1, 9, 12) }, r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        var o = Assert.Single(r.Google.Alt).Value;
        Assert.Equal(P(1, 4, 11), o.Felt("start").Tid("dateTime"));
        Assert.Contains(o.Rader("recurrence"), l => l!.ToString().StartsWith("EXDATE"));
    });

    [Fact]
    public void Bare_denne_endrer_en_forekomst() => Kjor(async r =>
    {
        var h = await Serie(r);
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(h) with { Tittel = "Avlyst" }, r.Privat, Omfang.DenneBare, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal("Avlyst", Assert.Single(r.Paa(1, 9)).Tittel);
        Assert.Equal("Yoga", Assert.Single(r.Paa(1, 10)).Tittel);
    });

    [Fact]
    public void Slett_denne_og_senere() => Kjor(async r =>
    {
        var h = await Serie(r);
        r.Lager.SlettIBakgrunnen(h, Omfang.DenneOgSenere, false);
        Assert.Empty(r.Paa(1, 10));
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Single(r.Paa(1, 8));
        Assert.Empty(r.Paa(1, 9));
        Assert.Empty(r.Paa(1, 10));
    });

    [Fact]
    public void Aldri_gjor_serien_til_en_hendelse() => Kjor(async r =>
    {
        var h = await Serie(r);
        r.Lager.LagreIBakgrunnen(Utkast.Rediger(h) with { GjentakelseHentet = true, Gjentakelse = null }, r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal(P(1, 9, 9), r.Lager.AlleHendelser.Single(x => x.Tittel == "Yoga").Start);
    });

    [Fact]
    public void Ny_serie_vises_med_alle_forekomstene() => Kjor(async r =>
    {
        await r.HentAsync();
        r.Lager.LagreIBakgrunnen(Rigg.Ny("Kor") with { Gjentakelse = new() { Hyppighet = Hyppighet.Ukentlig, Til = P(1, 27) } }, r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal([6, 13, 20, 27], r.Lager.AlleHendelser.Where(h => h.Tittel == "Kor").Select(h => Tid.Dagtall(h.Start)).Order());
        Assert.DoesNotContain(r.Lager.AlleHendelser, h => Kalenderlager.ErLokal(h.Id));
    });

    // ---- Møterom, digitale møter, søk ----

    [Fact]
    public void Moterom_legges_i_kasserer_kalenderen_med_rommet_som_gjest() => Kjor(async r =>
    {
        await r.HentAsync();
        r.Google.Opptatt.Add(new(P(1, 6, 12, 30), P(1, 6, 13)));
        var s = new Skjema(r.Lager, new(r.Mappe, () => r.Naa), Rigg.Ny("Styremøte"), r.Rom.Id, () => r.Naa, r.Vent.Vent);
        await s.StartAsync();
        Assert.Equal(r.Annen.Id, s.KalenderNokkel);
        Assert.Equal("Møterom Storsalen", s.U.Sted);
        Assert.Equal("Booket", s.Rom.Single().Tekst(s.U));
        s.VeksleRom(s.Rom.Single());
        Assert.Equal(("", "Opptatt 12:30–13:00"), (s.U.Sted, s.Rom.Single().Tekst(s.U)));
    });

    [Fact]
    public void Digitale_moter_merkes_en_gang_uten_beskjed() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Statusmøte", P(1, 6, 8), P(1, 6, 9), mer: u => { u.Sted = "https://teams.microsoft.com/l/meetup-join/x"; u.Deltakere = [Rigg.Ola]; });
        r.Google.Alt[(r.Privat.Id, "a1")]["summary"] = "Statusmøte";
        r.Google.Legg(r.Privat, "a2", "Frokost", P(1, 6, 8), P(1, 6, 9));
        await r.HentAsync();
        await r.HentAsync();
        var k = Assert.Single(r.Google.Kall);
        Assert.Equal(("Statusmøte (digitalt)", false), (k.Felt!.Str("summary"), k.Send));
        Assert.Contains(r.Paa(1, 6), h => h.Tittel == "Statusmøte (digitalt)");
    });

    [Fact]
    public void Sok_deler_i_kommende_og_tidligere() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Tannlege", P(1, 4, 8), P(1, 4, 9));
        r.Google.Legg(r.Privat, "a2", "Tannlege kontroll", P(9, 6, 8), P(9, 6, 9));
        await r.HentAsync();
        var s = new Kalendersok(r.Lager, () => r.Naa, r.Vent.Vent);
        await s.SettAsync("tannlege");
        Assert.Equal((1, 1, false, null), (s.Kommende.Count, s.Tidligere.Count, s.Soker, s.Feil));
        r.Google.Feil = _ => (FalskGoogle.UtenNett, false);
        await s.SettAsync("tann");
        Assert.Equal("Søket feilet", s.Feil);
        Assert.Equal(2, s.Kommende.Count + s.Tidligere.Count);
    });

    // ---- TPO ----

    private static string Tpo(DateTimeOffset s, DateTimeOffset e) => $"Sove før\n\n{JobbNotat.StartMerke}\n⚠️ Avvik fra TPO\nTPO: Kveld 15:00–23:00\nTPO-forslag: Kveld|{s.ToUnixTimeSeconds()}|{e.ToUnixTimeSeconds()}|2027-01-06|TPO: Kveld 15:00–23:00\nTPO-nå: Oslo → Lillehammer\n\n{JobbNotat.SluttMerke}";

    [Fact]
    public void Endret_vakt_godtas_avvises_og_angres() => Kjor(async r =>
    {
        var jobb = new Kalender { KontoId = Rigg.A, KalenderId = "jobb@group.example.com", Navn = "Oppdiktet jobb", KanSkrive = true, Eier = true };
        r.Google.Kalendere.Add(jobb);
        r.Google.Legg(jobb, "v1", "Dag (tog)", P(1, 6, 7), P(1, 6, 15), mer: u => u.Notat = Tpo(P(1, 6, 15), P(1, 6, 23)));
        await r.HentAsync();
        Assert.Equal("1 vakt endret i TPO", r.Lager.EndredeVakterTekst);
        var h = r.Lager.EndredeVakter.Single();
        var f = Assert.Single(JobbNotat.Forslag(h.Notat));
        Assert.Equal(("Kveld 15:00–23:00", "Dag 07:00–15:00", "Oslo → Lillehammer"), (f.Naa, TpoForslag.Foer(h), f.Innhold.Single()));
        r.Vent.HoldFra = 5;
        var svar = r.Lager.AvvisTpo(h, f)!;
        for (int i = 0; i < 40; i++) await Task.Yield();
        Assert.Empty(r.Lager.TpoKlare);   // serveren får ikke vite noe så lenge det kan angres
        Assert.True(svar.KanAngres());
        Assert.Empty(r.Lager.EndredeVakter);
        Assert.Equal("Sove før\nAvvist i Almanakk 05.01.2027: 2027-01-06|TPO: Kveld 15:00–23:00", r.Finn("Dag (tog)").Notat);
        svar.Angre();
        r.Vent.Slipp();
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Empty(r.Lager.TpoKlare);
        Assert.Empty(r.Lager.IkkeSendt);
        h = r.Lager.EndredeVakter.Single();
        r.Lager.GodtaTpo(h, f);
        await r.Lager.BakgrunnFerdigAsync();
        var ny = r.Finn("Kveld");
        Assert.Equal((P(1, 6, 15), P(1, 6, 23), "Sove før"), (ny.Start, ny.Slutt, ny.Notat));
        Assert.All(r.Google.Kall, k => Assert.False(k.Send));
    });

    [Fact]
    public void Notatrader_og_skadet_forslag()
    {
        var rader = JobbNotat.Rader(Tpo(P(1, 6, 15), P(1, 6, 23)), "Dag (tog)");
        Assert.Equal([(Notatrad.Overskrift, "Tog"), (Notatrad.Egen, "Sove før")], rader);
        Assert.Empty(JobbNotat.Forslag($"{JobbNotat.StartMerke}\nTPO-forslag: tull\n"));
        Assert.Single(JobbNotat.Forslag($"{JobbNotat.StartMerke}\nTPO-forslag: SLETT|a|b|c\n"), f => f.Slett && f.Naa == "Ikke på jobb i TPO");
    }
}
