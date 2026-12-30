using System.Net;
using System.Text;
using Xunit;

namespace Brev.Core.Tests;

public sealed class KontosynkTests
{
    private static readonly Guid KontoA = Guid.Parse("11111111-1111-1111-1111-111111111111");
    private static readonly Guid KontoB = Guid.Parse("22222222-2222-2222-2222-222222222222");

    private static ServerKonto Imap(Guid id, string epost, string passord = "hemmelig") => new()
    {
        KontoId = id, Etikett = "KontoA.no", Epost = epost, Type = "imap", ImapHost = "mail.example.no", ImapPort = 993,
        Brukernavn = epost, Passord = passord,
    };

    private static ServerKonto Gmail(Guid id, string epost) => new()
    {
        KontoId = id, Etikett = "Gmail KontoB", Epost = epost, Type = "gmail", ImapHost = "imap.gmail.com", ImapPort = 993,
        Brukernavn = epost, Farge = 3,
    };

    [Fact]
    public void Nye_kontoer_fra_serveren_legges_til_med_passord_for_IMAP_og_aldri_for_Gmail()
    {
        var r = Kontosynk.SlaSammen(Array.Empty<Account>(), new[] { Imap(KontoA, "tor@example.no"), Gmail(KontoB, "k@example.no") });

        Assert.Equal(2, r.Kontoer.Count);
        Assert.All(r.Kontoer, k => Assert.True(k.FraServer));
        Assert.Equal(new[] { KontoA, KontoB }, r.LagtTil);
        Assert.Equal("hemmelig", r.Passord[KontoA]);
        Assert.False(r.Passord.ContainsKey(KontoB));
        var gmail = r.Kontoer.Single(k => k.Id == KontoB);
        Assert.Equal(AccountKind.Gmail, gmail.Kind);
        Assert.Equal("smtp.gmail.com", gmail.SmtpHost);
        Assert.Equal(3, gmail.ColorIndex);
        // Uten SMTP på serveren: samme maskin som IMAP (webhotellet)
        Assert.Equal("mail.example.no", r.Kontoer.Single(k => k.Id == KontoA).SmtpHost);
    }

    [Fact]
    public void Konto_lagt_til_for_hand_med_samme_epost_byttes_ut_og_beholder_signaturen()
    {
        var forHand = new Account { Email = "TOR@example.no", Label = "Min", ImapHost = "mail.example.no", SmtpHost = "smtp.x", SmtpPort = 587, Signature = "Hilsen Tor" };
        var r = Kontosynk.SlaSammen(new[] { forHand }, new[] { Imap(KontoA, "tor@example.no") });

        var konto = Assert.Single(r.Kontoer);
        Assert.Equal(KontoA, konto.Id);
        Assert.Equal("Hilsen Tor", konto.Signature);
        Assert.Equal("smtp.x", konto.SmtpHost);
        Assert.Equal(587, konto.SmtpPort);
        Assert.Contains(forHand.Id, r.Fjernet);
    }

    [Fact]
    public void Konto_fjernet_pa_iPhone_fjernes_her_men_kontoer_lagt_til_for_hand_blir()
    {
        var hentet = new Account { Id = KontoB, Email = "k@example.no", Kind = AccountKind.Gmail, FraServer = true };
        var egen = new Account { Email = "annen@example.no", ImapHost = "imap.annen.no" };
        var r = Kontosynk.SlaSammen(new[] { hentet, egen }, new[] { Imap(KontoA, "tor@example.no") });

        Assert.Equal(new[] { KontoB }, r.Fjernet);
        Assert.Contains(r.Kontoer, k => k.Id == egen.Id && !k.FraServer);
        Assert.Contains(r.Kontoer, k => k.Id == KontoA);
        Assert.True(r.Endret);
    }

    [Fact]
    public void Uendret_liste_gir_ingen_endring_og_beholder_rekkefolgen()
    {
        var forste = Kontosynk.SlaSammen(Array.Empty<Account>(), new[] { Gmail(KontoB, "k@example.no"), Imap(KontoA, "tor@example.no") });
        var omvendt = forste.Kontoer.Reverse().ToList();
        var andre = Kontosynk.SlaSammen(omvendt, new[] { Gmail(KontoB, "k@example.no"), Imap(KontoA, "tor@example.no") });

        Assert.False(andre.Endret);
        Assert.Equal(omvendt.Select(k => k.Id), andre.Kontoer.Select(k => k.Id));
    }

    [Fact]
    public async Task Innlogging_lagrer_bare_fornyingsnokkelen_og_henter_kontolista()
    {
        var secrets = new InMemorySecretStore();
        var handler = new FalskServer();
        var synk = new Kontosynk(secrets, new HttpClient(handler));

        await synk.LoggInnAsync("tor@example.no", "passord");
        Assert.True(synk.ErInnlogget);
        Assert.Equal("tor@example.no", synk.InnloggetSom);
        Assert.Equal("fornying-1", secrets.Get("brev.supabase.refresh"));

        var kontoer = await synk.HentKontoerAsync();
        Assert.Equal("hemmelig", Assert.Single(kontoer).Passord);
        Assert.Equal("Bearer tilgang-1", handler.SisteAutorisasjon);

        synk.LoggUt();
        Assert.False(synk.ErInnlogget);
    }

    [Fact]
    public async Task Feil_passord_gir_norsk_melding()
    {
        var synk = new Kontosynk(new InMemorySecretStore(), new HttpClient(new FalskServer { AvvisInnlogging = true }));
        var feil = await Assert.ThrowsAsync<KontosynkException>(() => synk.LoggInnAsync("tor@example.no", "feil"));
        Assert.Equal(KontosynkFeilType.FeilPassord, feil.Type);
    }

    [Fact]
    public async Task Konto_med_kode_app_er_ikke_logget_inn_for_koden_er_godtatt()
    {
        var secrets = new InMemorySecretStore();
        var handler = new FalskServer { KodeApp = true };
        var synk = new Kontosynk(secrets, new HttpClient(handler));

        var krever = await Assert.ThrowsAsync<KontosynkException>(() => synk.LoggInnAsync("tor@example.no", "passord"));
        Assert.Equal(KontosynkFeilType.KreverKode, krever.Type);
        Assert.True(synk.VenterPaaKode);
        Assert.False(synk.ErInnlogget);
        Assert.Null(secrets.Get("brev.supabase.refresh"));
        await Assert.ThrowsAsync<KontosynkException>(() => synk.HentKontoerAsync());

        var feil = await Assert.ThrowsAsync<KontosynkException>(() => synk.BekreftKodeAsync("999999"));
        Assert.Equal(KontosynkFeilType.FeilKode, feil.Type);
        Assert.True(synk.VenterPaaKode);

        await synk.BekreftKodeAsync("123456");
        Assert.True(synk.ErInnlogget);
        Assert.False(synk.VenterPaaKode);
        Assert.Equal("tor@example.no", synk.InnloggetSom);
        Assert.Single(await synk.HentKontoerAsync());
    }

    [Fact]
    public async Task Lagret_innlogging_uten_kode_ber_om_koden_og_Tilbake_glemmer_den()
    {
        var secrets = new InMemorySecretStore();
        secrets.Set("brev.supabase.refresh", "fornying-0");
        var synk = new Kontosynk(secrets, new HttpClient(new FalskServer { KodeApp = true }));
        var feil = await Assert.ThrowsAsync<KontosynkException>(() => synk.HentKontoerAsync());
        Assert.Equal(KontosynkFeilType.KreverKode, feil.Type);
        Assert.True(synk.VenterPaaKode);
        Assert.False(synk.ErInnlogget);
        synk.AvbrytKode();
        Assert.False(synk.VenterPaaKode);
        Assert.Equal(KontosynkFeilType.MaLoggeInn, (await Assert.ThrowsAsync<KontosynkException>(() => synk.BekreftKodeAsync("123456"))).Type);
    }

    private sealed class FalskServer : HttpMessageHandler
    {
        public bool AvvisInnlogging { get; init; }
        public bool KodeApp { get; init; }
        public string? SisteAutorisasjon { get; private set; }

        private static string Okt(string aal) =>
            "{\"access_token\":\"e30." + Convert.ToBase64String(Encoding.UTF8.GetBytes("{\"aal\":\"" + aal + "\"}")).TrimEnd('=')
            + ".x\",\"refresh_token\":\"fornying-1\",\"expires_in\":3600,\"user\":{\"email\":\"tor@example.no\",\"factors\":[{\"id\":\"f1\",\"factor_type\":\"totp\",\"status\":\"verified\"}]}}";

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            var sti = request.RequestUri!.PathAndQuery;
            SisteAutorisasjon = request.Headers.Authorization?.ToString();
            if (sti.EndsWith("/challenge", StringComparison.Ordinal)) return Svar(HttpStatusCode.OK, "{\"id\":\"u1\"}");
            if (sti.EndsWith("/verify", StringComparison.Ordinal))
            {
                var innhold = await request.Content!.ReadAsStringAsync(cancellationToken);
                return innhold.Contains("123456", StringComparison.Ordinal) ? Svar(HttpStatusCode.OK, Okt("aal2")) : Svar(HttpStatusCode.UnprocessableEntity, "{}");
            }
            if (KodeApp && sti.StartsWith("/auth/v1/token", StringComparison.Ordinal)) return Svar(HttpStatusCode.OK, Okt("aal1"));
            if (sti.StartsWith("/auth/v1/token", StringComparison.Ordinal))
            {
                if (AvvisInnlogging) return Svar(HttpStatusCode.BadRequest, "{\"error\":\"invalid_grant\"}");
                return Svar(HttpStatusCode.OK,
                    "{\"access_token\":\"tilgang-1\",\"refresh_token\":\"fornying-1\",\"expires_in\":3600,\"user\":{\"email\":\"tor@example.no\"}}");
            }
            if (sti == "/rest/v1/rpc/brev_kontoer_synk")
                return Svar(HttpStatusCode.OK,
                    "[{\"konto_id\":\"11111111-1111-1111-1111-111111111111\",\"epost\":\"tor@example.no\",\"type\":\"imap\",\"imap_host\":\"mail.example.no\",\"passord\":\"hemmelig\"}]");
            return Svar(HttpStatusCode.NotFound, "{}");
        }

        private static HttpResponseMessage Svar(HttpStatusCode kode, string json) =>
            new(kode) { Content = new StringContent(json, Encoding.UTF8, "application/json") };
    }
}

public sealed class ReglerTests
{
    private static MessageSummary Epost(string fra, string emne, string tekst = "") => new()
    {
        AccountId = Guid.NewGuid(), FromAddress = fra, FromName = "", Subject = emne, Preview = tekst,
    };

    [Fact]
    public void Regel_fra_iPhone_leses_og_endringer_beholder_ukjente_felt()
    {
        var json = System.Text.Json.Nodes.JsonNode.Parse("""
            [{"id":"A1","name":"LinkedIn","enabled":true,"match":"all","action":"archive","actions":["archive","markRead"],
              "conditions":[{"id":"C1","field":"from","op":"contains","value":"linkedin"}],"treff":12,"folder":""}]
            """);
        var regel = Assert.Single(Regel.LesListe(json));
        Assert.True(regel.GjelderFor(Epost("noreply@linkedin.com", "Hei")));
        Assert.False(regel.GjelderFor(Epost("noreply@x.no", "LinkedIn")));
        Assert.False(regel.TrengerAppen);

        regel.SettHandling(RegelHandling.Slett, true);
        Assert.DoesNotContain(RegelHandling.Arkiver, regel.Handlinger);
        Assert.Equal("trash", Regel.Tekst(regel.Raw, "action"));
        Assert.Equal(12, (int)regel.Raw["treff"]!);
    }

    [Fact]
    public void Tekstregel_trenger_appen_og_forste_regel_som_passer_gjelder()
    {
        var forste = Regel.Ny(); forste.PaSlatt = true; forste.Betingelser[0].Verdi = "butikk";
        var tekst = Regel.Ny(); tekst.PaSlatt = true; tekst.Betingelser[0].Felt = RegelFelt.HvorSomHelst; tekst.Betingelser[0].Verdi = "avmeld";
        Assert.True(tekst.TrengerAppen);

        var e = Epost("tilbud@butikk.no", "Salg", "klikk her for å avmelde deg");
        Assert.Same(forste, Regel.Forste(new[] { forste, tekst }, e));
        Assert.Same(tekst, Regel.Forste(new[] { tekst, forste }, e));
        // «Inneholder ikke» i teksten venter til teksten er hentet
        tekst.Betingelser[0].Operator = RegelOperator.InneholderIkke;
        Assert.False(tekst.GjelderFor(Epost("a@b.no", "x")));
    }
}

public sealed class StemmekommandoTests
{
    [Theory]
    [InlineData("Arkiver.", Stemmehandling.Arkiver)]
    [InlineData("arkiver den", Stemmehandling.Arkiver)]
    [InlineData("Slett e-posten", Stemmehandling.Slett)]
    [InlineData("Neste.", Stemmehandling.Neste)]
    [InlineData("Lag et gjøremål", Stemmehandling.Gjoremal)]
    [InlineData("Avbryt", Stemmehandling.Avbryt)]
    [InlineData("Svar at jeg kommer, men blir litt sen", Stemmehandling.Ingen)]
    [InlineData("Slett alt jeg sa i forrige e-post og skriv at det passer fint", Stemmehandling.Ingen)]
    [InlineData("", Stemmehandling.Ingen)]
    [InlineData("Nei takk", Stemmehandling.Ingen)]
    [InlineData("Neste uke passer", Stemmehandling.Ingen)]
    [InlineData("Jeg sender oppgaven nå", Stemmehandling.Ingen)]
    [InlineData("Arkiver nå", Stemmehandling.Arkiver)]
    [InlineData("Lag gjøremål av denne", Stemmehandling.Gjoremal)]
    public void Korte_kommandoer_tolkes_og_lange_setninger_gaar_til_Claude(string tale, Stemmehandling ventet) =>
        Assert.Equal(ventet, Stemmekommando.Tolk(tale));
}
