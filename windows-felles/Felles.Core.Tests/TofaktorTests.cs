using System.Net.Http;
using System.Text;
using Xunit;
using static Felles.Core.Tests.FalskNett;

namespace Felles.Core.Tests;

/// <summary>Koden fra kode-appen (29.12.2026): ingenting lagres eller sendes før den er godtatt.</summary>
public class TofaktorTests
{
    internal static string Jwt(string innhold) =>
        "e30." + Convert.ToBase64String(Encoding.UTF8.GetBytes(innhold)).TrimEnd('=').Replace('+', '-').Replace('/', '_') + ".x";

    private static HttpResponseMessage Okt(string aal, string navn, string metode = "password", string status = "verified") =>
        Svar(200, "{\"access_token\":\"" + Jwt("{\"aal\":\"" + aal + "\",\"amr\":[{\"method\":\"" + metode + "\"}],\"n\":\"" + navn + "\"}")
            + "\",\"refresh_token\":\"forny-" + navn + "\",\"expires_in\":3600,\"user\":{\"email\":\"kari@example.com\",\"factors\":[{\"id\":\"f1\",\"factor_type\":\"totp\",\"status\":\"" + status + "\"}]}}");

    private static FalskNett Tjener(int feilstatus = 422) => new(kall =>
        kall.Sti.EndsWith("/challenge") ? Svar(200, """{"id":"u1"}""")
        : kall.Sti.EndsWith("/verify") ? (kall.Innhold!.Contains("123456") ? Okt("aal2", "2", "totp") : Svar(feilstatus, """{"error_code":"mfa_verification_failed"}"""))
        : kall.Sti.Contains("token") ? Okt("aal1", "1") : Svar(200, "ok"));

    [Fact]
    public async Task Passord_er_bare_halve_innloggingen_og_koden_fullforer()
    {
        var nett = Tjener();
        var h = new MinneHemmeligheter();
        var k = new SupabaseKlient(h, nett);
        int endret = 0;
        k.InnloggingEndret += (_, _) => endret++;

        var krever = await Assert.ThrowsAsync<SupabaseFeil>(() => k.LoggInnAsync("kari@example.com", "x"));
        Assert.True(krever.KreverKode);
        Assert.True(k.VenterPaaKode);
        Assert.False(k.ErInnlogget);
        Assert.Null(k.Konto);
        Assert.Null(h.Hent("supabase.refresh"));
        Assert.Null(await k.TilgangEllerNullAsync());
        await Assert.ThrowsAsync<SupabaseFeil>(() => k.SendAsync(HttpMethod.Get, "rest/v1/a"));
        Assert.Equal(0, nett.Antall("rest/v1"));
        Assert.Equal(0, endret);

        var feil = await Assert.ThrowsAsync<SupabaseFeil>(() => k.BekreftKodeAsync("999999"));
        Assert.StartsWith("Feil kode", feil.Message);
        Assert.True(k.VenterPaaKode);
        Assert.Null(h.Hent("supabase.refresh"));

        await k.BekreftKodeAsync("123456");
        Assert.True(k.ErInnlogget);
        Assert.False(k.VenterPaaKode);
        Assert.Equal("kari@example.com", k.Konto);
        Assert.Equal("forny-2", h.Hent("supabase.refresh"));
        Assert.Equal(1, endret);
        Assert.Equal("ok", await k.SendAsync(HttpMethod.Get, "rest/v1/a"));
        Assert.Contains("\"challenge_id\":\"u1\"", nett.Alle.Last(x => x.Sti.EndsWith("/verify")).Innhold);
        Assert.StartsWith("Bearer e30.", nett.Alle.First(x => x.Sti.EndsWith("/challenge")).Hoder["Authorization"]);
    }

    [Fact]
    public async Task Tilbake_glemmer_den_halve_innloggingen()
    {
        var k = new SupabaseKlient(new MinneHemmeligheter(), Tjener());
        await Assert.ThrowsAsync<SupabaseFeil>(() => k.LoggInnAsync("kari@example.com", "x"));
        k.AvbrytKode();
        Assert.False(k.VenterPaaKode);
        await Assert.ThrowsAsync<SupabaseFeil>(() => k.BekreftKodeAsync("123456"));
        Assert.False(k.ErInnlogget);
    }

    [Theory]
    [InlineData(401, false)]
    [InlineData(403, false)]
    [InlineData(429, true)]
    [InlineData(500, true)]
    public async Task Andre_feil_enn_feil_kode(int status, bool venter)
    {
        var k = new SupabaseKlient(new MinneHemmeligheter(), Tjener(status));
        await Assert.ThrowsAsync<SupabaseFeil>(() => k.LoggInnAsync("kari@example.com", "x"));
        var feil = await Assert.ThrowsAsync<SupabaseFeil>(() => k.BekreftKodeAsync("999999"));
        Assert.DoesNotContain("Feil kode", feil.Message);
        Assert.Equal(venter, k.VenterPaaKode);
    }

    [Theory]
    [InlineData("aal1", "passkey", "verified")]
    [InlineData("aal2", "totp", "verified")]
    [InlineData("aal1", "password", "unverified")]
    public async Task Bekreftet_okt_eller_konto_uten_kode_app_gar_rett_inn(string aal, string metode, string status)
    {
        var k = new SupabaseKlient(new MinneHemmeligheter(), new FalskNett(_ => Okt(aal, "1", metode, status)));
        await k.LoggInnAsync("kari@example.com", "x");
        Assert.True(k.ErInnlogget);
        Assert.False(k.VenterPaaKode);
    }

    [Fact]
    public async Task Lagret_innlogging_uten_kode_ber_om_koden_og_kallet_er_ikke_sendt()
    {
        var h = new MinneHemmeligheter();
        h.Sett("supabase.refresh", "forny-0");
        h.Sett("supabase.epost", "kari@example.com");
        var nett = Tjener();
        var k = new SupabaseKlient(h, nett);
        int endret = 0;
        k.InnloggingEndret += (_, _) => endret++;

        var feil = await Assert.ThrowsAsync<SupabaseFeil>(() => k.SendAsync(HttpMethod.Post, "rest/v1/a", "{}"));
        Assert.Equal(401, feil.Status);
        Assert.True(feil.IkkeSendt);
        Assert.Equal(0, nett.Antall("rest/v1"));
        Assert.Equal(1, endret);
        Assert.True(k.VenterPaaKode);
        Assert.False(k.ErInnlogget);

        await k.BekreftKodeAsync("123456");
        Assert.Equal("kari@example.com", k.Konto);
        Assert.Equal("ok", await k.SendAsync(HttpMethod.Post, "rest/v1/a", "{}"));
    }
}
