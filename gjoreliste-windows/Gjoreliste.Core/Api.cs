using System.Net.Http.Headers;
using System.Text;
using System.Text.Json.Nodes;
using Felles.Core;

namespace Gjoreliste.Core;

/// <summary>Filene i Storage-bøtta «gjoreliste». ISupabase sender bare tekst, så filer har sin egen kontrakt.</summary>
public interface IFillager
{
    Task LastOppAsync(string sti, byte[] innhold, string type, CancellationToken avbryt = default);
    Task<byte[]> HentAsync(string sti, CancellationToken avbryt = default);
}

/// <summary>Den ekte utgaven, med innloggingen fra <see cref="SupabaseKlient.TilgangEllerNullAsync"/>.</summary>
public sealed class SupabaseFillager : IFillager, IDisposable
{
    private readonly Func<CancellationToken, Task<string?>> _tilgang;
    private readonly HttpClient _http;
    private readonly string _adresse;

    public SupabaseFillager(Func<CancellationToken, Task<string?>> tilgang, HttpMessageHandler? handler = null, string? adresse = null)
    {
        _tilgang = tilgang;
        _http = handler == null ? new HttpClient() : new HttpClient(handler, disposeHandler: false);
        _http.Timeout = TimeSpan.FromSeconds(60);
        _adresse = (adresse ?? Supabaseprosjekt.Adresse).TrimEnd('/') + "/storage/v1/object/";
    }

    public void Dispose() => _http.Dispose();

    public async Task LastOppAsync(string sti, byte[] innhold, string type, CancellationToken avbryt = default)
    {
        using var kropp = new ByteArrayContent(innhold);
        kropp.Headers.ContentType = new MediaTypeHeaderValue(type);
        await KallAsync(HttpMethod.Post, "gjoreliste/" + Sti(sti), kropp, avbryt).ConfigureAwait(false);
    }

    public Task<byte[]> HentAsync(string sti, CancellationToken avbryt = default) =>
        KallAsync(HttpMethod.Get, "authenticated/gjoreliste/" + Sti(sti), null, avbryt);

    private static string Sti(string sti) => string.Join('/', sti.Split('/').Select(Uri.EscapeDataString));

    private async Task<byte[]> KallAsync(HttpMethod metode, string sti, HttpContent? kropp, CancellationToken avbryt)
    {
        string tilgang = await _tilgang(avbryt).ConfigureAwait(false)
            ?? throw new SupabaseFeil("Fikk ikke kontakt med serveren, eller du er ikke logget inn.", null, utenNett: true);
        try
        {
            using var req = new HttpRequestMessage(metode, _adresse + sti) { Content = kropp };
            req.Headers.TryAddWithoutValidation("apikey", Supabaseprosjekt.Nokkel);
            req.Headers.TryAddWithoutValidation("Authorization", "Bearer " + tilgang);
            using HttpResponseMessage svar = await _http.SendAsync(req, avbryt).ConfigureAwait(false);
            byte[] data = await svar.Content.ReadAsByteArrayAsync(avbryt).ConfigureAwait(false);
            if (svar.IsSuccessStatusCode) return data;
            throw new SupabaseFeil("Filen kunne ikke overføres.", (int)svar.StatusCode, utenNett: false, Encoding.UTF8.GetString(data));
        }
        catch (Exception feil) when (feil is HttpRequestException or IOException || (feil is OperationCanceledException && !avbryt.IsCancellationRequested))
        {
            throw new SupabaseFeil("Fikk ikke kontakt med serveren. Sjekk nettforbindelsen og prøv igjen.", null, utenNett: true, indre: feil);
        }
    }
}

/// <summary>PostgREST-kallene motoren bruker, bygd på ISupabase.</summary>
internal sealed class Api
{
    private static readonly Dictionary<string, string> Minimal = new() { ["Prefer"] = "return=minimal" };
    private static readonly Dictionary<string, string> Ignorer = new() { ["Prefer"] = "resolution=ignore-duplicates,return=minimal" };
    private readonly ISupabase _s;

    public Api(ISupabase s) => _s = s;

    public ISupabase Supabase => _s;

    public async Task<JsonArray> VelgAsync(string tabell, params (string Navn, string Verdi)[] sporring)
    {
        string sti = "rest/v1/" + tabell + "?" + string.Join('&', sporring.Select(q => q.Navn + "=" + Uri.EscapeDataString(q.Verdi)));
        return Array(await _s.SendAsync(HttpMethod.Get, sti));
    }

    /// <summary>Alle radene, side for side. Supabase gir høyst 1000 per kall og kutter resten uten å si fra.</summary>
    public async Task<List<JsonNode?>> VelgAlleAsync(string tabell, int side = 500, string felt = "*", params (string Navn, string Verdi)[] sporring)
    {
        var alle = new List<JsonNode?>();
        for (int fra = 0; ; fra += side)
        {
            var q = new List<(string, string)> { ("select", felt) };
            q.AddRange(sporring);
            q.Add(("order", "id.asc"));
            q.Add(("limit", side.ToString()));
            q.Add(("offset", fra.ToString()));
            JsonArray bit = await VelgAsync(tabell, q.ToArray());
            alle.AddRange(bit);
            if (bit.Count < side || fra > 50_000) return alle;
        }
    }

    public Task SettInnAsync(string tabell, JsonObject rad, bool ignorer = false) =>
        _s.SendAsync(HttpMethod.Post, "rest/v1/" + tabell + (ignorer ? "?on_conflict=id" : ""), Json.Tekst(rad), ignorer ? Ignorer : Minimal);

    public Task OppdaterAsync(string tabell, string id, JsonObject felter) =>
        _s.SendAsync(HttpMethod.Patch, "rest/v1/" + tabell + "?id=eq." + Uri.EscapeDataString(id), Json.Tekst(felter), Minimal);

    public Task SlettAsync(string tabell, string id) =>
        _s.SendAsync(HttpMethod.Delete, "rest/v1/" + tabell + "?id=eq." + Uri.EscapeDataString(id), null, Minimal);

    public async Task<JsonArray> RpcAsync(string navn, JsonObject body) =>
        Array(await _s.SendAsync(HttpMethod.Post, "rest/v1/rpc/" + navn, Json.Tekst(body)));

    public async Task<JsonNode?> FunksjonAsync(string navn, JsonObject body, TimeSpan frist)
    {
        using var stopp = new CancellationTokenSource(frist);
        try
        {
            return Json.Les(await _s.SendAsync(HttpMethod.Post, "functions/v1/" + navn, Json.Tekst(body), null, stopp.Token));
        }
        catch (OperationCanceledException feil)
        {
            throw new SupabaseFeil("Serveren svarte ikke i tide. Prøv igjen.", null, utenNett: true, indre: feil);
        }
    }

    public static string IdListe(IEnumerable<string> ider) =>
        "in.(" + string.Join(',', ider.Select(i => "\"" + i.Replace("\"", "") + "\"")) + ")";

    private static JsonArray Array(string svar) =>
        Json.Les(svar) as JsonArray ?? throw new SupabaseFeil("Svaret fra databasen kunne ikke leses. Si fra til Claude.", null, utenNett: false, svar);
}
