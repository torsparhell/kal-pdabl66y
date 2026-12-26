using System.Net.Http;
using Xunit;
using static Felles.Core.Tests.FalskNett;

namespace Felles.Core.Tests;

public class SupabaseKlientTests
{
    private static MinneHemmeligheter Lagret()
    {
        var h = new MinneHemmeligheter();
        h.Sett("supabase.refresh", "forny-0");
        h.Sett("supabase.epost", "kari@example.com");
        return h;
    }

    [Fact]
    public async Task LoggInn_lagrer_bare_fornyelsen_og_eposten()
    {
        var nett = new FalskNett(_ => Token("1"));
        var h = new MinneHemmeligheter();
        var k = new SupabaseKlient(h, nett);
        int endret = 0;
        k.InnloggingEndret += (_, _) => endret++;
        Assert.False(k.ErInnlogget);

        await k.LoggInnAsync("  kari@example.com ", "passord");

        Assert.True(k.ErInnlogget);
        Assert.Equal("kari@example.com", k.Konto);
        Assert.Equal(1, endret);
        Assert.Equal("forny-1", h.Hent("supabase.refresh"));
        var kall = Assert.Single(nett.Alle);
        Assert.Equal("/auth/v1/token?grant_type=password", kall.Sti);
        Assert.Contains("\"email\":\"kari@example.com\"", kall.Innhold);
        Assert.Equal(Supabaseprosjekt.Nokkel, kall.Hoder["apikey"]);
    }

    [Theory]
    [InlineData("", "x")]
    [InlineData("a@b.no", "")]
    public async Task LoggInn_uten_felt_spor_ikke_serveren(string epost, string passord)
    {
        var nett = new FalskNett(_ => Token("1"));
        await Assert.ThrowsAsync<SupabaseFeil>(() => new SupabaseKlient(new MinneHemmeligheter(), nett).LoggInnAsync(epost, passord));
        Assert.Empty(nett.Alle);
    }

    [Fact]
    public async Task Feil_passord_beholder_innloggingen_som_var()
    {
        var k = new SupabaseKlient(Lagret(), new FalskNett(_ => Svar(400, """{"error_code":"invalid_credentials"}""")));
        var feil = await Assert.ThrowsAsync<SupabaseFeil>(() => k.LoggInnAsync("a@b.no", "feil"));
        Assert.False(feil.UtenNett);
        Assert.StartsWith("Feil e-post eller passord", feil.Message);
        Assert.True(k.ErInnlogget);
    }

    [Fact]
    public async Task Samtidige_kall_deler_en_fornyelse()
    {
        var nett = new FalskNett(async (kall, ct) =>
        {
            if (!kall.Sti.Contains("token")) return Svar(200, "[]");
            await Task.Delay(100, ct);
            return Token("1");
        });
        var h = Lagret();
        var k = new SupabaseKlient(h, nett);
        await Task.WhenAll(Enumerable.Range(0, 20).Select(_ => k.SendAsync(HttpMethod.Get, "rest/v1/tasks?select=*")));
        Assert.Equal(1, nett.Antall("token"));
        Assert.Equal(20, nett.Antall("tasks"));
        Assert.All(nett.Alle.Where(x => x.Sti.Contains("tasks")), x => Assert.Equal("Bearer tilgang-1", x.Hoder["Authorization"]));
        Assert.Equal("forny-1", h.Hent("supabase.refresh"));
    }

    [Fact]
    public async Task Avvist_nokkel_fornyes_en_gang_ogsa_for_mange_samtidige()
    {
        int nr = 0;
        var nett = new FalskNett(kall => kall.Sti.Contains("token") ? Token((++nr).ToString())
            : kall.Hoder["Authorization"] == "Bearer tilgang-1" ? Svar(401) : Svar(200, "ok"));
        var k = new SupabaseKlient(Lagret(), nett);
        var svar = await Task.WhenAll(Enumerable.Range(0, 10).Select(_ => k.SendAsync(HttpMethod.Get, "rest/v1/a")));
        Assert.All(svar, s => Assert.Equal("ok", s));
        Assert.Equal(2, nett.Antall("token"));
    }

    [Fact]
    public async Task Avvist_to_ganger_gir_feil_men_logger_ikke_ut()
    {
        int nr = 0;
        var nett = new FalskNett(kall => kall.Sti.Contains("token") ? Token((++nr).ToString()) : Svar(401));
        var k = new SupabaseKlient(Lagret(), nett);
        var feil = await Assert.ThrowsAsync<SupabaseFeil>(() => k.SendAsync(HttpMethod.Get, "rest/v1/a"));
        Assert.Equal(401, feil.Status);
        Assert.True(k.ErInnlogget);
        Assert.Equal(2, nett.Antall("rest/v1/a"));
    }

    [Theory]
    [InlineData(400, "", true)]
    [InlineData(401, "", true)]
    [InlineData(403, """{"error_code":"user_banned"}""", true)]
    [InlineData(403, "<html>brannmur</html>", false)]
    [InlineData(429, "", false)]
    [InlineData(500, "", false)]
    [InlineData(502, "", false)]
    public async Task Logger_ut_bare_nar_fornyelsen_avvises(int kode, string tekst, bool ut)
    {
        var h = Lagret();
        var k = new SupabaseKlient(h, new FalskNett(_ => Svar(kode, tekst)));
        int endret = 0;
        k.InnloggingEndret += (_, _) => endret++;
        var feil = await Assert.ThrowsAsync<SupabaseFeil>(() => k.SendAsync(HttpMethod.Get, "rest/v1/a"));
        Assert.Equal(!ut, k.ErInnlogget);
        Assert.Equal(!ut, feil.UtenNett);
        Assert.Equal(ut ? 1 : 0, endret);
        Assert.Equal(ut ? null : "forny-0", h.Hent("supabase.refresh"));
    }

    [Fact]
    public async Task Nettbrudd_under_fornyelse_beholder_innloggingen_og_neste_kall_prover_igjen()
    {
        bool nede = true;
        var nett = new FalskNett(kall => nede ? throw new HttpRequestException("nede") : kall.Sti.Contains("token") ? Token("1") : Svar(200, "ok"));
        var k = new SupabaseKlient(Lagret(), nett);
        var feil = await Assert.ThrowsAsync<SupabaseFeil>(() => k.SendAsync(HttpMethod.Get, "rest/v1/a"));
        Assert.True(feil.UtenNett);
        Assert.Null(feil.Status);
        Assert.True(k.ErInnlogget);
        Assert.Null(await k.TilgangEllerNullAsync());
        nede = false;
        Assert.Equal("ok", await k.SendAsync(HttpMethod.Get, "rest/v1/a"));
    }

    [Fact]
    public async Task Avbrutt_kall_mister_ikke_den_nye_fornyelsesnokkelen()
    {
        var slipp = new TaskCompletionSource();
        var h = Lagret();
        var k = new SupabaseKlient(h, new FalskNett(async (kall, _) =>
        {
            if (kall.Sti.Contains("token")) { await slipp.Task; return Token("1"); }
            return Svar(200, "ok");
        }));
        using var avbryt = new CancellationTokenSource();
        var kall = k.SendAsync(HttpMethod.Get, "rest/v1/a", avbryt: avbryt.Token);
        avbryt.Cancel();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => kall);
        slipp.SetResult();
        Assert.Equal("ok", await k.SendAsync(HttpMethod.Get, "rest/v1/a"));
        Assert.Equal("forny-1", h.Hent("supabase.refresh"));
    }

    [Fact]
    public async Task Utlogging_mens_fornyelsen_gar_logger_ikke_inn_igjen()
    {
        var spurt = new TaskCompletionSource();
        var slipp = new TaskCompletionSource();
        var h = Lagret();
        var k = new SupabaseKlient(h, new FalskNett(async (_, _) => { spurt.TrySetResult(); await slipp.Task; return Token("1"); }));
        var kall = k.SendAsync(HttpMethod.Get, "rest/v1/a");
        await spurt.Task;
        await k.LoggUtAsync();
        slipp.SetResult();
        await Assert.ThrowsAsync<SupabaseFeil>(() => kall);
        Assert.False(k.ErInnlogget);
        Assert.Null(h.Hent("supabase.refresh"));
    }

    [Fact]
    public async Task LoggUt_avslutter_bare_denne_innloggingen_hos_serveren()
    {
        var nett = new FalskNett(kall => kall.Sti.Contains("token") ? Token("1") : Svar(204));
        var k = new SupabaseKlient(new MinneHemmeligheter(), nett);
        await k.LoggInnAsync("kari@example.com", "x");
        await k.LoggUtAsync();
        Assert.False(k.ErInnlogget);
        Assert.Null(k.Konto);
        Assert.Equal("/auth/v1/logout?scope=local", nett.Alle.Last().Sti);
        var feil = await Assert.ThrowsAsync<SupabaseFeil>(() => k.SendAsync(HttpMethod.Get, "rest/v1/a"));
        Assert.Equal(401, feil.Status);
    }

    [Fact]
    public async Task Nokkel_som_snart_gar_ut_fornyes_for_kallet()
    {
        var naa = DateTimeOffset.UtcNow;
        int nr = 0;
        var nett = new FalskNett(kall => kall.Sti.Contains("token") ? Token((++nr).ToString()) : Svar(200));
        var k = new SupabaseKlient(Lagret(), nett, () => naa);
        await k.SendAsync(HttpMethod.Get, "rest/v1/a");
        naa += TimeSpan.FromMinutes(58);
        await k.SendAsync(HttpMethod.Get, "rest/v1/a");
        Assert.Equal(1, nett.Antall("token"));
        naa += TimeSpan.FromSeconds(90);
        await k.SendAsync(HttpMethod.Get, "rest/v1/a");
        Assert.Equal(2, nett.Antall("token"));
    }

    [Fact]
    public async Task Send_tar_med_innhold_og_hoder_men_ikke_andres_nokler()
    {
        var nett = new FalskNett(kall => kall.Sti.Contains("token") ? Token("1") : Svar(201));
        var k = new SupabaseKlient(Lagret(), nett);
        await k.SendAsync(HttpMethod.Post, "/rest/v1/tasks", """{"tittel":"Kjøpe melk"}""",
            new Dictionary<string, string> { ["Prefer"] = "return=minimal", ["apikey"] = "x", ["Authorization"] = "x" });
        var kall = nett.Alle.Last();
        Assert.Equal("/rest/v1/tasks", kall.Sti);
        Assert.Contains("Kjøpe melk", kall.Innhold);
        Assert.StartsWith("application/json", kall.Hoder["Content-Type"]);
        Assert.Equal("return=minimal", kall.Hoder["Prefer"]);
        Assert.Equal(Supabaseprosjekt.Nokkel, kall.Hoder["apikey"]);
        Assert.Equal("Bearer tilgang-1", kall.Hoder["Authorization"]);
    }

    [Theory]
    [InlineData("https://ond.example/x")]
    [InlineData("//ond.example/x")]
    [InlineData("")]
    public async Task Send_godtar_bare_stier_i_prosjektet(string sti) =>
        await Assert.ThrowsAsync<ArgumentException>(() => new SupabaseKlient(Lagret(), new FalskNett(_ => Svar(200))).SendAsync(HttpMethod.Get, sti));

    [Theory]
    [InlineData(409, """{"message":"duplicate key"}""", false, "Endringen kolliderer med noe som alt er lagret.")]
    [InlineData(503, "", true, "Serveren har en feil hos seg selv akkurat nå (feil 503). Prøv igjen om litt.")]
    [InlineData(500, """{"melding":"Claude svarte ikke."}""", false, "Claude svarte ikke.")]
    public async Task Serverfeil_far_norsk_melding_og_raa_tekst(int kode, string tekst, bool utenNett, string melding)
    {
        var k = new SupabaseKlient(Lagret(), new FalskNett(kall => kall.Sti.Contains("token") ? Token("1") : Svar(kode, tekst)));
        var feil = await Assert.ThrowsAsync<SupabaseFeil>(() => k.SendAsync(HttpMethod.Get, "rest/v1/a"));
        Assert.Equal((kode, utenNett, melding, tekst), (feil.Status!.Value, feil.UtenNett, feil.Message, feil.Raa));
    }

    [Fact]
    public async Task Tidsavbrudd_er_uten_nett()
    {
        var k = new SupabaseKlient(Lagret(), new FalskNett(async (kall, ct) =>
        {
            if (kall.Sti.Contains("token")) return Token("1");
            await Task.Delay(Timeout.Infinite, ct);
            return Svar(200);
        }), frist: TimeSpan.FromMilliseconds(100));
        Assert.True((await Assert.ThrowsAsync<SupabaseFeil>(() => k.SendAsync(HttpMethod.Get, "rest/v1/a"))).UtenNett);
    }

    [Fact]
    [System.Runtime.Versioning.SupportedOSPlatform("windows")]
    public void Appnavnet_er_prefiks_i_Legitimasjonsbehandling()
    {
        if (!OperatingSystem.IsWindows()) return;
        Assert.Equal("Gjoremal/supabase.refresh", new WindowsHemmeligheter("Gjoremal").Fulltnavn("supabase.refresh"));
        Assert.Throws<ArgumentException>(() => new WindowsHemmeligheter("Brev/x"));
    }

    // ---- «Kallet ble aldri sendt» ----

    [Theory]
    [InlineData(429)]
    [InlineData(500)]
    [InlineData(503)]
    [InlineData(200)]   // et svar som ikke kan leses
    public async Task Fornyelse_som_feiler_sier_at_kallet_ikke_ble_sendt(int kode)
    {
        var nett = new FalskNett(_ => Svar(kode, "rart"));
        var feil = await Assert.ThrowsAsync<SupabaseFeil>(() => new SupabaseKlient(Lagret(), nett).SendAsync(HttpMethod.Post, "rest/v1/a", "{}"));
        Assert.True(feil.IkkeSendt);
        Assert.Equal(0, nett.Antall("rest/v1/a"));
    }

    [Fact]
    public async Task Nettbrudd_under_fornyelsen_sier_at_kallet_ikke_ble_sendt()
    {
        var nett = new FalskNett(_ => throw new HttpRequestException("brudd"));
        var feil = await Assert.ThrowsAsync<SupabaseFeil>(() => new SupabaseKlient(Lagret(), nett).SendAsync(HttpMethod.Post, "rest/v1/a", "{}"));
        Assert.True(feil.IkkeSendt);
        Assert.True(feil.UtenNett);
    }

    [Fact]
    public async Task Frist_som_gar_ut_under_fornyelsen_sier_at_kallet_ikke_ble_sendt()
    {
        var nett = new FalskNett(async (_, ct) => { await Task.Delay(Timeout.Infinite, ct); return Svar(200); });
        using var frist = new CancellationTokenSource(50);
        var feil = await Assert.ThrowsAnyAsync<OperationCanceledException>(() =>
            new SupabaseKlient(Lagret(), nett, frist: TimeSpan.FromSeconds(2)).SendAsync(HttpMethod.Post, "rest/v1/a", "{}", avbryt: frist.Token));
        Assert.True(Assert.IsType<SupabaseFeil>(feil.InnerException).IkkeSendt);
    }

    [Theory]
    [InlineData(400)]
    [InlineData(429)]
    [InlineData(502)]
    [InlineData(503)]
    [InlineData(504)]
    [InlineData(0)]   // brudd midt i kallet
    public async Task Feil_fra_selve_kallet_sier_aldri_at_det_ikke_ble_sendt(int kode)
    {
        var nett = new FalskNett(kall => kall.Sti.Contains("token") ? Token("1") : kode == 0 ? throw new HttpRequestException("brudd") : Svar(kode));
        var feil = await Assert.ThrowsAsync<SupabaseFeil>(() => new SupabaseKlient(Lagret(), nett).SendAsync(HttpMethod.Post, "rest/v1/a", "{}"));
        Assert.False(feil.IkkeSendt);
    }

    [Fact]
    public async Task Kall_som_avvises_prover_ikke_igjen_paa_en_annen_konto()
    {
        SupabaseKlient? k = null;
        var nett = new FalskNett(async (kall, _) =>
        {
            if (kall.Sti.Contains("grant_type=password"))
                return Svar(200, """{"access_token":"tilgang-ola","refresh_token":"forny-ola","expires_in":3600,"user":{"email":"ola@example.com"}}""");
            if (kall.Sti.Contains("token")) return Token("1");
            // Mens Karis kall er på vei, logger Ola inn
            await k!.LoggInnAsync("ola@example.com", "x");
            return Svar(401);
        });
        k = new SupabaseKlient(Lagret(), nett);
        Assert.Equal(401, (await Assert.ThrowsAsync<SupabaseFeil>(() => k.SendAsync(HttpMethod.Post, "rest/v1/a", "{}"))).Status);
        Assert.Equal(1, nett.Antall("rest/v1/a"));
    }
}
