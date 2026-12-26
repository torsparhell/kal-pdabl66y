using System.Net;
using System.Text.Json.Nodes;
using Felles.Core;

namespace Almanakk.Core.Tests;

public class GoogleTests
{
    private static readonly Guid A = Rigg.A;
    private static readonly Kalender K = new() { KontoId = A, KalenderId = "kari@example.com", Navn = "Kari", KanSkrive = true };
    private static DateTimeOffset P(int m, int d, int t = 0, int min = 0) => Tid.Paa(2027, m, d, t, min);
    private const string Kontoer = """
        [{"konto_id":"11111111-1111-1111-1111-111111111111","type":"gmail","epost":"kari@example.com","etikett":"Kari","nytt_felt":[1]},
         {"konto_id":"33333333-3333-3333-3333-333333333333","type":"imap","epost":"kari@annet.example.com","passord":"hemmelig"},
         {"konto_id":"tull","type":"gmail","epost":"x@example.com"},{"type":"gmail"}]
        """;

    // ---- Nøklene fra serveren ----

    [Fact]
    public async Task Bare_gmail_kontoene_brukes()
    {
        var s = new FalskServer { Svar = (_, _, _) => Kontoer };
        var k = Assert.Single(await new ServerNokler(s).KontoerAsync());
        Assert.Equal(new Googlekonto(A, "kari@example.com", "Kari"), k);
        Assert.Equal("rest/v1/rpc/brev_kontoer_synk", s.Kall.Single().Sti);
        Assert.DoesNotContain("hemmelig", k.ToString());
    }

    [Fact]
    public async Task Nokkelen_hentes_en_gang_deles_og_fornyes_foer_den_gaar_ut()
    {
        var naa = Oppsett.Naa;
        int n = 0;
        var s = new FalskServer { Svar = (_, _, _) => $$"""{"access_token":"k{{Interlocked.Increment(ref n)}}","expires_in":3600}""" };
        var nokler = new ServerNokler(s, () => naa);
        var alle = await Task.WhenAll(Enumerable.Range(0, 20).Select(_ => nokler.NokkelAsync(A)));
        Assert.All(alle, x => Assert.Equal("k1", x));
        Assert.Equal(("functions/v1/brev-google-tilgang", A.ToString()), (s.Kall.Single().Sti, s.Kall.Single().Json!.Str("konto_id")));
        naa = naa.AddMinutes(58);
        Assert.Equal("k1", await nokler.NokkelAsync(A));
        naa = naa.AddMinutes(1);
        Assert.Equal("k2", await nokler.NokkelAsync(A));
        nokler.Forkast(A, "k1");   // en gammel nøkkel tar ikke bort den nye
        Assert.Equal("k2", await nokler.NokkelAsync(A));
        await s.LoggUtAsync();
        Assert.Equal("k3", await nokler.NokkelAsync(A));
    }

    [Fact]
    public async Task Utgaatt_innlogging_spoer_ikke_om_igjen_med_en_gang()
    {
        var naa = Oppsett.Naa;
        var s = new FalskServer { Svar = (_, _, _) => throw new SupabaseFeil("Feil", 409, false, """{"feil":"google_utgatt"}""") };
        var nokler = new ServerNokler(s, () => naa);
        for (int i = 0; i < 3; i++) Assert.Equal(GoogleFeiltype.MaaLoggeInn, (await Assert.ThrowsAsync<GoogleFeil>(() => nokler.NokkelAsync(A))).Type);
        Assert.Single(s.Kall);
        naa = naa.AddMinutes(3);
        await Assert.ThrowsAsync<GoogleFeil>(() => nokler.NokkelAsync(A));
        Assert.Equal(2, s.Kall.Count);
    }

    [Fact]
    public async Task Uten_nett_kan_proves_igjen()
    {
        var nokler = new ServerNokler(new FalskServer { Svar = (_, _, _) => throw FalskServer.UtenNett });
        var f = await Assert.ThrowsAsync<GoogleFeil>(() => nokler.NokkelAsync(A));
        Assert.True(f.BliIKoen && f.AldriSendt && f.Forbigaaende);
    }

    // ---- Nettet ----

    private static (GoogleNett Nett, FalskHttp Http, FalskeNokler Nokler, FalskVent Vent) Nett(Func<HttpRequestMessage, string, HttpResponseMessage> svar)
    {
        var (http, nokler, vent) = (new FalskHttp(svar), new FalskeNokler(), new FalskVent());
        return (new(nokler, http, vent.Vent), http, nokler, vent);
    }

    [Fact]
    public async Task Hoeyst_fire_samtidig()
    {
        var (nett, http, _, _) = Nett((_, _) => FalskHttp.Json("{}"));
        http.Pause = TimeSpan.FromMilliseconds(15);
        await Task.WhenAll(Enumerable.Range(0, 20).Select(_ => nett.SendAsync(A, null, HttpMethod.Get, "https://example.com/")));
        Assert.Equal(20, http.Kall.Count);
        Assert.InRange(http.Mest, 2, 4);
    }

    [Fact]
    public async Task Kvotefeil_venter_lenger_for_hver_gang()
    {
        int n = 0;
        var (nett, http, _, vent) = Nett((_, _) => ++n < 4 ? FalskHttp.Json("""{"error":{"errors":[{"reason":"rateLimitExceeded"}]}}""", HttpStatusCode.Forbidden) : FalskHttp.Json("{}"));
        await nett.SendAsync(A, Googledel.Kalender, HttpMethod.Get, "https://example.com/");
        Assert.Equal([1, 2, 4], vent.Alle.Select(t => (int)t.TotalSeconds));
        n = -100;
        Assert.Equal(GoogleFeiltype.Travel, (await Assert.ThrowsAsync<GoogleFeil>(() => nett.SendAsync(A, null, HttpMethod.Get, "https://example.com/"))).Type);
        Assert.Equal(4 + 5, http.Kall.Count);
    }

    [Fact]
    public async Task Avvist_nokkel_fornyes_en_gang()
    {
        var (nett, http, nokler, _) = Nett((r, _) => r.Headers.Authorization!.Parameter == "nokkel-1" ? FalskHttp.Json("{}", HttpStatusCode.Unauthorized) : FalskHttp.Json("{}"));
        await nett.SendAsync(A, Googledel.Kalender, HttpMethod.Get, "https://example.com/");
        Assert.Equal(["nokkel-1", "nokkel-2"], http.Kall.Select(k => k.Nokkel));
        Assert.Equal(["nokkel-1"], nokler.Forkastet);
        var (dod, h2, _, _) = Nett((_, _) => FalskHttp.Json("{}", HttpStatusCode.Unauthorized));
        await Assert.ThrowsAsync<GoogleFeil>(() => dod.SendAsync(A, Googledel.Kalender, HttpMethod.Get, "https://example.com/"));
        Assert.Equal(2, h2.Kall.Count);
        Assert.Equal(Tilgangsstatus.MaaLoggeInn, dod.Tilgang.Status(A, Googledel.Kalender));
    }

    [Fact]
    public async Task Manglende_scope_gjelder_bare_den_ene_funksjonen()
    {
        var (nett, _, _, _) = Nett((r, _) => r.RequestUri!.AbsolutePath.Contains("drive")
            ? FalskHttp.Json("""{"error":{"code":403,"details":[{"reason":"ACCESS_TOKEN_SCOPE_INSUFFICIENT"}]}}""", HttpStatusCode.Forbidden) : FalskHttp.Json("""{"items":[]}"""));
        await new GoogleKalender(nett).KalendereAsync(A);
        var f = await Assert.ThrowsAsync<GoogleFeil>(() => new GoogleDisk(nett, Oppsett.Mappe()).LagMotenotaterAsync(Rigg.Ny("Møte"), A, []));
        Assert.Equal(GoogleFeiltype.ManglerTilgang, f.Type);
        Assert.Equal((Tilgangsstatus.Ok, Tilgangsstatus.Mangler, Tilgangsstatus.Ukjent),
            (nett.Tilgang.Status(A, Googledel.Kalender), nett.Tilgang.Status(A, Googledel.DiskSkriv), nett.Tilgang.Status(A, Googledel.Epost)));
        Assert.Contains("Lenker fra Disk virker", nett.Tilgang.Tekst(A, Googledel.DiskSkriv));
        Assert.Null(nett.Tilgang.Tekst(A, Googledel.Kalender));
    }

    [Fact]
    public async Task Vanlig_403_er_ikke_manglende_scope()
    {
        var (nett, _, _, _) = Nett((_, _) => FalskHttp.Json("""{"error":{"errors":[{"reason":"forbiddenForNonOrganizer"}]}}""", HttpStatusCode.Forbidden));
        Assert.Equal((GoogleFeiltype.Server, "HTTP 403"), await Assert.ThrowsAsync<GoogleFeil>(() => nett.SendAsync(A, Googledel.Kalender, HttpMethod.Get, "https://example.com/")) is var f ? (f.Type, f.Kode) : default);
        Assert.Equal(Tilgangsstatus.Ukjent, nett.Tilgang.Status(A, Googledel.Kalender));
    }

    // ---- Kalenderen ----

    [Fact]
    public async Task Leser_hendelser_med_ukjente_og_manglende_felt()
    {
        string side1 = """
            {"nextPageToken":"p2","items":[
              {"id":"a","summary":"Møte","start":{"dateTime":"2027-01-06T09:00:00Z","timeZone":"UTC"},"end":{"dateTime":"2027-01-06T10:00:00Z"},"eventType":"nytt","attendees":[{"email":"ola@example.com","responseStatus":"finnesIkke"},{"displayName":"uten adresse"}],"reminders":{"useDefault":false,"overrides":[{"method":"popup","minutes":10}]},"conferenceData":{"entryPoints":[{"entryPointType":"video","uri":"javascript:alert(1)"}]}},
              {"id":"b","start":{"date":"2027-01-06"},"end":{"date":"2027-01-08"}},
              {"id":"c","status":"cancelled"},{"id":"d"},{"summary":"uten id"},null,"tekst",7]}
            """;
        var (nett, http, _, _) = Nett((r, _) => FalskHttp.Json(r.RequestUri!.Query.Contains("pageToken=p2") ? """{"items":[{"id":"e","summary":"Side 2","start":{"date":"2027-01-09"},"end":{"date":"2027-01-10"}}]}""" : side1));
        var h = await new GoogleKalender(nett).HendelserAsync(K, P(1, 1), P(2, 1));
        Assert.Equal(["a", "b", "e"], h.Select(x => x.HendelseId));
        Assert.Equal((P(1, 6, 10), 10, null), (h[0].Start, h[0].Varsel, h[0].Videolenke));
        Assert.Equal(("(Uten tittel)", true, P(1, 6), P(1, 8)), (h[1].Tittel, h[1].HeleDagen, h[1].Start, h[1].Slutt));
        Assert.Contains("showDeleted=true", http.Kall[0].Url);
    }

    [Fact]
    public async Task Klarer_seg_uten_showDeleted()
    {
        var (nett, http, _, _) = Nett((r, _) => r.RequestUri!.Query.Contains("showDeleted") ? FalskHttp.Json("{}", HttpStatusCode.BadRequest) : FalskHttp.Json("""{"items":[]}"""));
        Assert.Empty(await new GoogleKalender(nett).HendelserAsync(K, P(1, 1), P(2, 1)));
        Assert.Equal(2, http.Kall.Count);
    }

    [Fact]
    public async Task Heldags_sendes_med_eksklusiv_sluttdato_og_tiden_med_sone()
    {
        var u = new Utkast { Tittel = "Ferie", Start = P(3, 27), Slutt = P(3, 28), HeleDagen = true };
        var f = GoogleKalender.Felt(u);
        Assert.Equal(("2027-03-27", "2027-03-29"), (f.Felt("start").Str("date"), f.Felt("end").Str("date")));
        f = GoogleKalender.Felt(Rigg.Ny("Møte"));
        Assert.Equal((P(1, 6, 12), "Europe/Oslo"), (f.Felt("start").Tid("dateTime"), f.Felt("start").Str("timeZone")));
        await Task.CompletedTask;
    }

    [Theory]
    [InlineData(false, "sendUpdates=none")] [InlineData(true, "sendUpdates=all")]
    public async Task SendUpdates_er_alltid_med(bool send, string forventet)
    {
        const string h = """{"id":"a","start":{"date":"2027-01-06"},"end":{"date":"2027-01-07"}}""";
        var (nett, http, _, _) = Nett((_, _) => FalskHttp.Json(h));
        var g = new GoogleKalender(nett);
        await g.OpprettAsync(K, [], send, "abcde");
        await g.EndreAsync(K, "a", [], send);
        await g.FlyttAsync(K, K with { KalenderId = "b" }, "a", send);
        await g.SlettAsync(K, "a", send);
        Assert.All(http.Kall, k => Assert.Contains(forventet, k.Url));
    }

    [Fact]
    public async Task Id_som_finnes_henter_hendelsen_i_stedet_for_aa_lage_en_til()
    {
        var (nett, http, _, _) = Nett((r, _) => r.Method == HttpMethod.Post ? FalskHttp.Json("{}", HttpStatusCode.Conflict)
            : FalskHttp.Json("""{"id":"abcde","summary":"Fra før","start":{"date":"2027-01-06"},"end":{"date":"2027-01-07"}}"""));
        Assert.Equal("Fra før", (await new GoogleKalender(nett).OpprettAsync(K, [], true, "abcde")).Tittel);
        Assert.Equal(1, http.Kall.Count(k => k.Metode == "POST"));
    }

    [Fact]
    public void Klient_id_er_lov_hos_google_og_lik_hver_gang()
    {
        var g = Guid.NewGuid();
        Assert.Equal(GoogleKalender.KlientId(g), GoogleKalender.KlientId(g));
        Assert.Matches("^[a-v0-9]{5,1024}$", GoogleKalender.KlientId(g));
    }

    [Fact]
    public async Task Sletting_av_noe_som_er_borte_er_i_orden()
    {
        var (nett, _, _, _) = Nett((_, _) => FalskHttp.Json("{}", HttpStatusCode.Gone));
        await new GoogleKalender(nett).SlettAsync(K, "a", false);
    }

    // ---- E-post og Disk ----

    private static string B64(string s) => Convert.ToBase64String(System.Text.Encoding.UTF8.GetBytes(s)).TrimEnd('=').Replace('+', '-').Replace('/', '_');

    [Fact]
    public void Den_opprinnelige_eposten_finnes() => Enkelttraad.Kjor(async () =>
    {
        var r = new Rigg();
        r.Google.Legg(r.Privat, "a1", "SV: Budsjettmøte (digitalt)", P(1, 6, 8), P(1, 6, 9), mer: u => u.Notat = "Fra: Ola <ola@example.com>\nEmne: Budsjettmøte\nHei");
        await r.HentAsync();
        string e = new JsonObject
        {
            ["internalDate"] = "1799000000000", ["payload"] = new JsonObject
            {
                ["mimeType"] = "multipart/mixed",
                ["headers"] = JsonNode.Parse("""[{"name":"From","value":"\"Nordmann, Ola\" <ola@example.com>"},{"name":"Subject","value":"Budsjettmøte"},{"name":"Message-ID","value":"<m1@example.com>"},{"name":"To","value":"kari@example.com"}]"""),
                ["parts"] = new JsonArray(new JsonObject { ["mimeType"] = "text/html", ["body"] = new JsonObject { ["data"] = B64("<p>Hei &amp; hopp</p>") } },
                    new JsonObject { ["mimeType"] = "application/pdf", ["filename"] = "sak.pdf" }, new JsonObject { ["mimeType"] = "text/calendar", ["filename"] = "invite.ics" }),
            },
        }.ToJsonString();
        var (nett, http, _, _) = Nett((q, _) => FalskHttp.Json(q.RequestUri!.Query.StartsWith("?q=") ? """{"messages":[{"id":"m1"}]}""" : e));
        var o = new Epostoppslag(nett, r.Lager);
        var h = r.Finn("SV: Budsjettmøte (digitalt)");
        await o.HentAsync(h);
        var f = Assert.IsType<Eposttilstand.Funnet>(o.For(h)).Epost;
        Assert.Equal(("Nordmann, Ola", "ola@example.com", "Hei & hopp", "sak.pdf"), (f.FraNavn, f.FraAdresse, f.Tekst, f.Vedlegg.Single()));
        Assert.Equal("brev://epost?id=&mid=%3Cm1%40example.com%3E", f.Brevlenke);
        Assert.All(http.Kall, k => Assert.Equal("GET", k.Metode));
        Assert.False(Epostoppslag.Kandidat(new Hendelse { KalenderNokkel = "k", HendelseId = "x", Notat = "Husk kake" }));

        var (uten, _, _, _) = Nett((_, _) => FalskHttp.Json("insufficient authentication scopes", HttpStatusCode.Forbidden));
        o = new(uten, r.Lager);
        await o.HentAsync(h);
        Assert.Equal("kari@example.com", Assert.IsType<Eposttilstand.ManglerTilgang>(o.For(h)).Konto.Epost);
    });

    [Fact]
    public async Task Motenotater_deles_uten_epost_fra_google()
    {
        var (nett, http, _, _) = Nett((r, _) =>
        {
            if (r.RequestUri!.Query.Contains("resumable")) { var s = FalskHttp.Json(""); s.Headers.Location = new("https://www.googleapis.com/upload/x"); return s; }
            if (r.RequestUri.AbsolutePath.EndsWith("permissions")) return FalskHttp.Json("{}", HttpStatusCode.BadRequest);
            return FalskHttp.Json("""{"id":"fil1","name":"Møtenotater","webViewLink":"https://docs.google.com/document/d/fil1/edit"}""");
        });
        var (v, ikke) = await new GoogleDisk(nett, Oppsett.Mappe()).LagMotenotaterAsync(Rigg.Ny("A & B") with { Deltakere = [Rigg.Ola] }, A, ["Ola@example.com"]);
        Assert.Equal(("fil1", "ola@example.com"), (v.FilId, ikke.Single()));
        Assert.Contains(http.Kall, k => k.Url.EndsWith("permissions?sendNotificationEmail=false"));
        Assert.Contains("<h1>A &amp; B</h1>", http.Kall.Single(k => k.Metode == "PUT").Kropp);
    }

    [Fact]
    public async Task Nokkelen_sendes_aldri_utenfor_google()
    {
        var (nett, http, _, _) = Nett((_, _) => { var s = FalskHttp.Json(""); s.Headers.Location = new("https://ond.example.com/x"); return s; });
        await Assert.ThrowsAsync<GoogleFeil>(() => new GoogleDisk(nett, Oppsett.Mappe()).LagMotenotaterAsync(Rigg.Ny("Møte"), A, []));
        Assert.DoesNotContain(http.Kall, k => k.Url.Contains("ond."));
    }

    [Fact]
    public void Lenker_fra_disk()
    {
        var v = GoogleDisk.FraLenke("https://docs.google.com/document/d/1AbCdEfGhIjKl/edit")!;
        Assert.Equal(("Google-dokument", "1AbCdEfGhIjKl"), (v.Tittel, v.FilId));
        Assert.Equal("evilgoogle.com", GoogleDisk.FraLenke("https://evilgoogle.com/document/d/1AbCdEfGhIjKl")!.Tittel);
        Assert.Null(GoogleDisk.FraLenke("javascript:alert(1)"));
        Assert.Null(GoogleDisk.FraLenke("hei"));
    }

    // ---- Vær ----

    [Fact]
    public async Task Vaer_tolkes_per_dag_og_mellomlagres()
    {
        string json = new JsonObject { ["properties"] = new JsonObject { ["timeseries"] = new JsonArray(Enumerable.Range(0, 24).Select(t => (JsonNode?)new JsonObject
        {
            ["time"] = Js.Iso(P(1, 5, t)), ["data"] = new JsonObject
            {
                ["instant"] = new JsonObject { ["details"] = new JsonObject { ["air_temperature"] = t - 10.4 } },
                ["next_6_hours"] = new JsonObject { ["summary"] = new JsonObject { ["symbol_code"] = t == 9 ? "rainshowers_day" : "clearsky_night" } },
            },
        }).ToArray()) } }.ToJsonString();
        var http = new FalskHttp((_, _) => FalskHttp.Json(json));
        var t = new Vaertjeneste(http, () => Oppsett.Naa);
        var d = (await t.VarselAsync(59.91, 10.75))[new(2027, 1, 5)];
        await t.VarselAsync(59.91, 10.75);
        Assert.Single(http.Kall);
        Assert.EndsWith("lat=59.9100&lon=10.7500", http.Kall[0].Url);
        Assert.Equal(("13° / –10°", "13°, regnbyger"), (d.Temperatur, d.Tekst));
        Assert.Empty(Vaertjeneste.Tolk("ikke json"));
    }
}
