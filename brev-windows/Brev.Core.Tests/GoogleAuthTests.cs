using System.Net;
using System.Text;
using Xunit;

namespace Brev.Core.Tests;

public class PkceTests
{
    [Fact]
    public void Challenge_stemmer_med_eksempelet_i_RFC_7636()
    {
        Assert.Equal("E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM", Pkce.ChallengeFor("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"));
    }

    [Fact]
    public void Verifier_har_riktig_lengde_og_bare_tillatte_tegn()
    {
        var a = Pkce.CreateVerifier();
        var b = Pkce.CreateVerifier();
        Assert.Equal(64, a.Length);
        Assert.NotEqual(a, b);
        Assert.True(a.All(c => char.IsAsciiLetterOrDigit(c) || "-._~".Contains(c)));
        Assert.Throws<ArgumentOutOfRangeException>(() => Pkce.CreateVerifier(10));
    }

    [Fact]
    public void Challenge_er_base64url_uten_utfylling()
    {
        var challenge = Pkce.ChallengeFor(Pkce.CreateVerifier());
        Assert.Equal(43, challenge.Length);
        Assert.False(challenge.Contains('+') || challenge.Contains('/') || challenge.Contains('='));
    }

    [Fact]
    public void Innloggingsadressen_har_PKCE_og_riktige_tilganger()
    {
        var uri = GoogleAuth.BuildAuthorizationUri("klient-id.example", "http://127.0.0.1:51234", "utfordring", "tilstand", "noen@example.com");
        var query = GoogleAuth.ParseQuery(uri.Query);

        Assert.Equal("accounts.google.com", uri.Host);
        Assert.Equal("klient-id.example", query["client_id"]);
        Assert.Equal("http://127.0.0.1:51234", query["redirect_uri"]);
        Assert.Equal("code", query["response_type"]);
        Assert.Equal("https://mail.google.com/ openid email", query["scope"]);
        Assert.Equal("utfordring", query["code_challenge"]);
        Assert.Equal("S256", query["code_challenge_method"]);
        Assert.Equal("tilstand", query["state"]);
        Assert.Equal("offline", query["access_type"]);
        Assert.Equal("noen@example.com", query["login_hint"]);
    }
}

public class TilgangsnokkelTests
{
    private static readonly DateTimeOffset Start = new(2026, 12, 12, 12, 0, 0, TimeSpan.Zero);

    private sealed class FakeHandler : HttpMessageHandler
    {
        public int Calls;
        public string LastBody = "";
        public Func<int, string> Reply = n => $"{{\"access_token\":\"nokkel-{n}\",\"expires_in\":3600}}";

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            Calls++;
            LastBody = request.Content == null ? "" : await request.Content.ReadAsStringAsync(cancellationToken);
            return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(Reply(Calls), Encoding.UTF8, "application/json") };
        }
    }

    [Fact]
    public void Nokkel_regnes_som_utgaatt_ett_minutt_for_tiden()
    {
        var token = new AccessToken("abc", Start.AddMinutes(10));
        Assert.True(token.IsUsable(Start));
        Assert.True(token.IsUsable(Start.AddMinutes(8)));
        Assert.False(token.IsUsable(Start.AddMinutes(9)));
        Assert.False(token.IsUsable(Start.AddMinutes(11)));
        Assert.False(new AccessToken("", Start.AddMinutes(10)).IsUsable(Start));
    }

    [Fact]
    public async Task Fornyes_forst_naar_den_er_utgaatt()
    {
        var now = Start;
        var handler = new FakeHandler();
        var secrets = new InMemorySecretStore();
        var id = Guid.NewGuid();
        secrets.Set(SecretKeys.GoogleRefreshToken(id), "fornyelse-1");
        var auth = new GoogleAuth(new GoogleClientConfig("klient", "hemmelig"), secrets, new HttpClient(handler), () => now);

        Assert.Equal("nokkel-1", await auth.GetAccessTokenAsync(id));
        Assert.Equal("nokkel-1", await auth.GetAccessTokenAsync(id));
        Assert.Equal(1, handler.Calls);

        var fields = GoogleAuth.ParseQuery(handler.LastBody);
        Assert.Equal("refresh_token", fields["grant_type"]);
        Assert.Equal("fornyelse-1", fields["refresh_token"]);
        Assert.Equal("klient", fields["client_id"]);
        Assert.Equal("hemmelig", fields["client_secret"]);

        now = Start.AddMinutes(59).AddSeconds(30);
        Assert.Equal("nokkel-2", await auth.GetAccessTokenAsync(id));
        Assert.Equal(2, handler.Calls);

        auth.InvalidateAccessToken(id);
        Assert.Equal("nokkel-3", await auth.GetAccessTokenAsync(id));
    }

    [Fact]
    public async Task Remember_lagrer_fornyelsesnokkelen_og_bruker_den_ferske_nokkelen()
    {
        var handler = new FakeHandler();
        var secrets = new InMemorySecretStore();
        var id = Guid.NewGuid();
        var auth = new GoogleAuth(new GoogleClientConfig("klient", "hemmelig"), secrets, new HttpClient(handler), () => Start);

        auth.Remember(id, new GoogleSignInResult("noen@example.com", "fornyelse", "fersk", Start.AddHours(1)));

        Assert.True(auth.HasSignIn(id));
        Assert.Equal("fornyelse", secrets.Get(SecretKeys.GoogleRefreshToken(id)));
        Assert.Equal("fersk", await auth.GetAccessTokenAsync(id));
        Assert.Equal(0, handler.Calls);

        auth.Forget(id);
        Assert.False(auth.HasSignIn(id));
    }

    [Fact]
    public async Task Uten_lagret_innlogging_maa_brukeren_logge_inn()
    {
        var auth = new GoogleAuth(new GoogleClientConfig("klient", "hemmelig"), new InMemorySecretStore(), new HttpClient(new FakeHandler()), () => Start);
        var ex = await Assert.ThrowsAsync<GoogleAuthException>(() => auth.GetAccessTokenAsync(Guid.NewGuid()));
        Assert.Equal(GoogleAuthErrorKind.NeedsSignIn, ex.Kind);
    }

    [Fact]
    public async Task Invalid_grant_betyr_at_innloggingen_har_gaatt_ut()
    {
        var handler = new FakeHandler { Reply = _ => "{\"error\":\"invalid_grant\",\"error_description\":\"Token has been expired or revoked.\"}" };
        var secrets = new InMemorySecretStore();
        var id = Guid.NewGuid();
        secrets.Set(SecretKeys.GoogleRefreshToken(id), "gammel");
        var auth = new GoogleAuth(new GoogleClientConfig("klient", "hemmelig"), secrets, new HttpClient(handler), () => Start);

        var ex = await Assert.ThrowsAsync<GoogleAuthException>(() => auth.GetAccessTokenAsync(id));
        Assert.Equal(GoogleAuthErrorKind.NeedsSignIn, ex.Kind);
        Assert.Contains("Logg inn med Google", ex.Message);
    }

    [Fact]
    public async Task Uten_klient_id_sier_feilen_at_Google_innlogging_mangler()
    {
        var secrets = new InMemorySecretStore();
        var id = Guid.NewGuid();
        secrets.Set(SecretKeys.GoogleRefreshToken(id), "fornyelse");
        var auth = new GoogleAuth(new GoogleClientConfig("", ""), secrets, new HttpClient(new FakeHandler()), () => Start);

        Assert.False(auth.IsConfigured);
        var ex = await Assert.ThrowsAsync<GoogleAuthException>(() => auth.GetAccessTokenAsync(id));
        Assert.Equal(GoogleAuthErrorKind.NotConfigured, ex.Kind);
    }
}
