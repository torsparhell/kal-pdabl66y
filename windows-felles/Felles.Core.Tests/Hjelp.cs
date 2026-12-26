using System.Collections.Concurrent;
using System.Net;

namespace Felles.Core.Tests;

/// <summary>Svarer i stedet for nettet, og husker det som ble spurt om.</summary>
internal sealed class FalskNett : HttpMessageHandler
{
    private readonly Func<Kall, CancellationToken, Task<HttpResponseMessage>> _svar;
    public FalskNett(Func<Kall, CancellationToken, Task<HttpResponseMessage>> svar) => _svar = svar;
    public FalskNett(Func<Kall, HttpResponseMessage> svar) : this((k, _) => Task.FromResult(svar(k))) { }

    public sealed record Kall(string Metode, string Sti, string? Innhold, Dictionary<string, string> Hoder);
    public ConcurrentQueue<Kall> Alle { get; } = new();
    public int Antall(string sti) => Alle.Count(k => k.Sti.Contains(sti));

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage req, CancellationToken ct)
    {
        var hoder = req.Headers.Concat(req.Content?.Headers ?? Enumerable.Empty<KeyValuePair<string, IEnumerable<string>>>())
            .ToDictionary(h => h.Key, h => string.Join(",", h.Value), StringComparer.OrdinalIgnoreCase);
        var kall = new Kall(req.Method.Method, req.RequestUri!.PathAndQuery, req.Content == null ? null : await req.Content.ReadAsStringAsync(ct), hoder);
        Alle.Enqueue(kall);
        return await _svar(kall, ct);
    }

    public static HttpResponseMessage Svar(int kode, string tekst = "") => new((HttpStatusCode)kode) { Content = new StringContent(tekst) };
    public static HttpResponseMessage Token(string navn, int sekunder = 3600) =>
        Svar(200, $$$"""{"access_token":"tilgang-{{{navn}}}","refresh_token":"forny-{{{navn}}}","expires_in":{{{sekunder}}},"user":{"email":"kari@example.com"}}""");
}

internal sealed class Mappe : IDisposable
{
    public string Sti { get; } = Directory.CreateTempSubdirectory("felles-test-").FullName;
    public string Fil(string navn) => Path.Combine(Sti, navn);
    public void Dispose()
    {
        try { Directory.Delete(Sti, true); } catch (IOException) { }
    }
}
