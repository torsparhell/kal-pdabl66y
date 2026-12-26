using System.Net.Http;
using System.Text;
using System.Text.Json.Nodes;
using Felles.Core;

namespace Almanakk.Core;

/// <summary>
/// Loggen på serveren over hva som har skjedd i kalenderne. Sendes bare når en måned er endret, eller ett døgn etter sist.
/// Feiler stille: loggen er et sikkerhetsnett, og skal aldri forstyrre.
/// </summary>
public sealed class Kalenderlogg
{
    private sealed record Sendt(ulong Sum, double Tid);
    private const double Doegn = 24 * 3600;

    private readonly ISupabase _server;
    private readonly string _fil;
    private readonly Func<DateTimeOffset> _naa;
    private readonly Dictionary<string, Sendt> _sendt;
    private readonly List<Task> _jobber = [];

    public Kalenderlogg(ISupabase server, string mappe, Func<DateTimeOffset>? klokke = null)
    {
        (_server, _fil, _naa) = (server, Path.Combine(mappe, "kalender-logg-summer.json"), klokke ?? (() => DateTimeOffset.Now));
        double grense = _naa().ToUnixTimeSeconds() - 60 * Doegn;
        _sendt = (Js.LesFil<Dictionary<string, Sendt>>(_fil) ?? []).Where(p => p.Value != null && p.Value.Tid > grense).ToDictionary(p => p.Key, p => p.Value);
    }

    /// <summary>Kobler loggen til Google-klienten.</summary>
    public void Foelg(GoogleKalender google)
    {
        google.Hentet = (k, fra, til, rader) => Start(() => SynkAsync(k, fra, til, rader));
        google.Egen = (k, handling, r) => Start(() => EgenAsync(k, handling, r));
    }

    private void Start(Func<Task> jobb)
    {
        lock (_jobber) { _jobber.RemoveAll(t => t.IsCompleted); _jobber.Add(Task.Run(jobb)); }
    }

    /// <summary>Venter på det som er i gang (når appen lukkes, og i testene).</summary>
    public Task FerdigAsync() { lock (_jobber) return Task.WhenAll(_jobber); }

    private static ulong Fnv(params string?[] deler)
    {
        ulong h = 14695981039346656037;
        unchecked
        {
            foreach (string? d in deler)
            {
                foreach (byte b in Encoding.UTF8.GetBytes(d ?? "\u0001")) h = (h ^ b) * 1099511628211;
                h = (h ^ 0xFF) * 1099511628211;
            }
        }
        return h;
    }

    internal static Dictionary<string, ulong> Summer(Kalender k, DateTimeOffset fra, DateTimeOffset til, IEnumerable<Loggrad> rader)
    {
        var maaneder = new List<string>();
        for (var m = fra; m < til && maaneder.Count < 36; m = Tid.LeggTilMaaneder(m, 1)) maaneder.Add(Tid.MaanedNokkel(m));
        string utenfor = $"utenfor-{maaneder.FirstOrDefault()}-{maaneder.LastOrDefault()}";
        var ut = maaneder.Append(utenfor).ToDictionary(n => k.Id + "|" + n, _ => 0UL);
        foreach (var r in rader)
        {
            string m = r.Start is { Length: >= 7 } s ? s[..7] : "";
            string n = k.Id + "|" + (maaneder.Contains(m) ? m : utenfor);
            ut[n] = unchecked(ut[n] + Fnv(r.Id, r.Status, r.Tittel, r.Start, r.Slutt));
        }
        return ut;
    }

    internal async Task SynkAsync(Kalender k, DateTimeOffset fra, DateTimeOffset til, IReadOnlyList<Loggrad> rader)
    {
        var summer = Summer(k, fra, til, rader);
        double naa = _naa().ToUnixTimeSeconds();
        lock (_sendt) if (!summer.Any(p => !_sendt.TryGetValue(p.Key, out var s) || s.Sum != p.Value || naa - s.Tid > Doegn)) return;
        var kropp = new JsonObject
        {
            ["p_kalender"] = k.KalenderId, ["p_navn"] = k.Navn, ["p_fra"] = Js.Iso(fra), ["p_til"] = Js.Iso(til),
            ["p_hendelser"] = new JsonArray(rader.Select(r => (JsonNode?)new JsonObject
            {
                ["id"] = r.Id, ["status"] = r.Status, ["tittel"] = r.Tittel, ["start"] = r.Start, ["slutt"] = r.Slutt,
                ["oppdatert"] = r.Oppdatert, ["laget_av"] = r.LagetAv,
            }).ToArray()),
        };
        if (!await KallAsync("kalender_logg_synk", kropp).ConfigureAwait(false)) return;
        lock (_sendt)
        {
            foreach (var (n, sum) in summer) _sendt[n] = new(sum, naa);
            Js.SkrivFil(_fil, _sendt);
        }
    }

    internal Task EgenAsync(Kalender k, string handling, Loggrad r) => KallAsync("kalender_logg_egen", new()
    {
        ["p_kalender"] = k.KalenderId, ["p_navn"] = k.Navn, ["p_hendelse"] = r.Id, ["p_handling"] = handling, ["p_kilde"] = "almanakk",
        ["p_tittel"] = r.Tittel, ["p_start"] = r.Start, ["p_slutt"] = r.Slutt,
    });

    private async Task<bool> KallAsync(string funksjon, JsonObject felt)
    {
        try { await _server.SendAsync(HttpMethod.Post, "rest/v1/rpc/" + funksjon, felt.ToJsonString(Js.Valg)).ConfigureAwait(false); return true; }
        catch (SupabaseFeil) { return false; }
    }
}
