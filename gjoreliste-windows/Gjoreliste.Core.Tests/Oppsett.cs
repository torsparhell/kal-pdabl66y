using System.Text.Json.Nodes;
using Felles.Core;
using Gjoreliste.Core;
using Xunit;

namespace Gjoreliste.Core.Tests;

internal sealed class Falskklokke : IKlokke
{
    private readonly List<(DateTimeOffset Naar, TaskCompletionSource Ferdig)> _venter = new();

    public DateTimeOffset Naa { get; private set; }
    public TimeZoneInfo Sone { get; init; } = TimeZoneInfo.FindSystemTimeZoneById("Europe/Oslo");

    public Falskklokke(string tid = "2026-12-28T10:00:00Z") => Naa = DateTimeOffset.Parse(tid);

    public Task Vent(TimeSpan tid, CancellationToken avbryt)
    {
        var ferdig = new TaskCompletionSource();
        _venter.Add((Naa + tid, ferdig));
        avbryt.Register(() => ferdig.TrySetCanceled(avbryt));
        return ferdig.Task;
    }

    /// <summary>Flytter klokka, og slipper fram det som ventet, i rekkefølge.</summary>
    public void Frem(double sekunder)
    {
        DateTimeOffset til = Naa.AddSeconds(sekunder);
        while (_venter.Any(v => v.Naar <= til))
        {
            var neste = _venter.MinBy(v => v.Naar);
            _venter.Remove(neste);
            if (neste.Naar > Naa) Naa = neste.Naar;
            neste.Ferdig.TrySetResult();
        }
        Naa = til;
    }

    public void Sett(string tid) => Naa = DateTimeOffset.Parse(tid);
}

internal sealed record Kall(string Metode, string Sti, JsonNode? Data)
{
    public string Tabell => Sti.Split('?')[0].Replace("rest/v1/", "");
}

/// <summary>En liten database i minnet, som svarer med en gang.</summary>
internal sealed class FalskSupabase : ISupabase
{
    public Dictionary<string, List<JsonObject>> Tabeller { get; } = new();
    public List<Kall> Kall { get; } = new();
    public Dictionary<string, Func<JsonNode?, string>> Svar { get; } = new();
    /// <summary>Gir en feil for et kall, eller null.</summary>
    public Func<Kall, SupabaseFeil?>? Feil { get; set; }
    /// <summary>Kalles etter at databasen er endret eller lest, før svaret kommer fram.</summary>
    public Func<Kall, Task>? Underveis { get; set; }

    public bool ErInnlogget { get; set; } = true;
    public string? Konto { get; set; } = "test@example.com";
    public event EventHandler? InnloggingEndret;

    public static SupabaseFeil UtenNett => new("Uten nett", null, utenNett: true);
    public static SupabaseFeil Kode(int k) => new("Feil", k, utenNett: false);

    /// <summary>Kontoen har kode-app: passordet er bare halve innloggingen.</summary>
    public bool KodeApp { get; set; }
    public bool VenterPaaKode { get; private set; }

    public async Task BekreftKodeAsync(string kode, CancellationToken avbryt = default)
    {
        if (kode != "123456") throw Kode(422);
        (KodeApp, VenterPaaKode) = (false, false);
        await LoggInnAsync("test@example.com", "x", avbryt);
    }

    public void AvbrytKode() => VenterPaaKode = false;

    public Task LoggInnAsync(string epost, string passord, CancellationToken avbryt = default)
    {
        if (passord == "feil") throw Kode(400);
        if (KodeApp)
        {
            VenterPaaKode = true;
            throw new SupabaseFeil("Skriv koden", null, utenNett: false) { KreverKode = true };
        }
        (ErInnlogget, Konto) = (true, epost);
        InnloggingEndret?.Invoke(this, EventArgs.Empty);
        return Task.CompletedTask;
    }

    public Task LoggUtAsync()
    {
        (ErInnlogget, Konto) = (false, null);
        InnloggingEndret?.Invoke(this, EventArgs.Empty);
        return Task.CompletedTask;
    }

    public List<JsonObject> Tabell(string navn) => Tabeller.TryGetValue(navn, out var t) ? t : Tabeller[navn] = new();
    public JsonObject? Rad(string tabell, string id) => Tabell(tabell).FirstOrDefault(r => (string?)r["id"] == id);
    public void Legg(string tabell, string json) => Tabell(tabell).Add((JsonObject)JsonNode.Parse(json)!);
    public void Config(string id, string json) => Tabell("config").Add(new JsonObject { ["id"] = id, ["tekst"] = json });
    public IEnumerable<Kall> Skrevet(string? tabell = null) => Kall.Where(k => k.Metode != "GET" && !k.Sti.Contains("/rpc/") && (tabell == null || k.Tabell == tabell));

    public async Task<string> SendAsync(HttpMethod metode, string sti, string? json = null, IReadOnlyDictionary<string, string>? hoder = null, CancellationToken avbryt = default)
    {
        var kall = new Kall(metode.Method, sti, json == null ? null : JsonNode.Parse(json));
        Kall.Add(kall);
        if (!ErInnlogget) throw Kode(401);
        if (Feil?.Invoke(kall) is SupabaseFeil feil) throw feil;
        string svar = Utfor(kall, hoder);
        if (Underveis != null) await Underveis(kall);
        return svar;
    }

    private string Utfor(Kall k, IReadOnlyDictionary<string, string>? hoder)
    {
        if (Svar.TryGetValue(k.Sti.Split('?')[0], out var f)) return f(k.Data);
        if (k.Sti.Contains("/rpc/") || k.Sti.StartsWith("functions/")) return "[]";
        List<JsonObject> tabell = Tabell(k.Tabell);
        Dictionary<string, string> q = (k.Sti.Split('?') is [_, var s] ? s : "").Split('&', StringSplitOptions.RemoveEmptyEntries)
            .Select(p => p.Split('=', 2)).GroupBy(p => p[0]).ToDictionary(g => g.Key, g => Uri.UnescapeDataString(g.Last()[1]));
        bool Passer(JsonObject r) => q.All(p => p.Key is "select" or "order" or "limit" or "offset" or "on_conflict" || Filter(r[p.Key], p.Value));
        switch (k.Metode)
        {
            case "GET":
                IEnumerable<JsonObject> rader = tabell.Where(Passer).ToList();
                if (q.TryGetValue("offset", out string? o)) rader = rader.Skip(int.Parse(o));
                if (q.TryGetValue("limit", out string? l)) rader = rader.Take(int.Parse(l));
                return new JsonArray(rader.Select(r => r.DeepClone()).ToArray()).ToJsonString();
            case "POST":
                var ny = (JsonObject)k.Data!.DeepClone();
                if (Rad(k.Tabell, (string)ny["id"]!) != null)
                {
                    if (hoder != null && hoder.TryGetValue("Prefer", out string? p) && p.Contains("ignore-duplicates")) return "";
                    throw Kode(409);
                }
                tabell.Add(ny);
                return "";
            case "PATCH":
                foreach (JsonObject r in tabell.Where(Passer))
                    foreach (var (navn, v) in (JsonObject)k.Data!) r[navn] = v?.DeepClone();
                return "";
            default:
                tabell.RemoveAll(r => Passer(r));
                return "";
        }
    }

    private static string Verdi(JsonNode? n) => n == null ? "null" : n.GetValueKind() == System.Text.Json.JsonValueKind.String ? (string)n! : n.ToJsonString();

    private static bool Filter(JsonNode? n, string f)
    {
        string v = Verdi(n);
        if (f.StartsWith("eq.")) return v == f[3..] || (v == "null" && f == "eq.false");
        if (f.StartsWith("gte.")) return string.CompareOrdinal(v, f[4..]) >= 0;
        if (f.StartsWith("in.(")) return f[4..^1].Split(',').Select(x => x.Trim('"')).Contains(v);
        throw new InvalidOperationException("Ukjent filter: " + f);
    }
}

/// <summary>Et motoroppsett med falsk klokke og database. Mandag 28. desember 2026 kl. 11 i Oslo.</summary>
public abstract class Motortest
{
    internal readonly FalskSupabase Db = new();
    internal readonly Falskklokke Klokke;
    internal readonly Disk Disk = new(null);
    internal readonly List<string> Feil = new();
    /// <summary>1 = aldri gull og aldri spørsmål.</summary>
    internal double Terning = 0.9999;

    protected Motortest(string tid = "2026-12-28T10:00:00Z")
    {
        Klokke = new Falskklokke(tid);
    }

    /// <summary>
    /// xunit setter en egen kontekst rett før hver test og venter på alt som er i gang. Uten den kjører motoren alt med en
    /// gang, på testens egen tråd.
    /// </summary>
    protected static void UtenKontekst() => SynchronizationContext.SetSynchronizationContext(null);

    protected Motor Ny()
    {
        UtenKontekst();
        return new(Db, new Motoroppsett
        {
            Disk = Disk, Klokke = Klokke, Vent = Klokke.Vent, Tilfeldig = () => Terning, Feillogg = (sted, tekst, feil) => Feil.Add(sted + ": " + tekst + " " + feil),
        });
    }

    protected Motor Lastet()
    {
        Motor m = Ny();
        Task t = m.LastAsync();
        Assert.True(t.IsCompletedSuccessfully);
        return m;
    }

    /// <summary>En oppgave i databasen. Ekstra er flere felt som JSON.</summary>
    protected void Oppgave(string id, string ekstra = "", string tittel = "", string laget = "2026-12-28T06:00:00+00:00") =>
        Db.Legg("tasks", "{\"id\":\"" + id + "\",\"t\":\"" + (tittel.Length == 0 ? "Oppgave " + id : tittel) + "\",\"p\":\"inn\",\"c\":\"Data\",\"done\":false,\"dropped\":false,\"origin\":\"claude\",\"created_at\":\""
            + laget + "\",\"updated_at\":\"v1\"" + (ekstra.Length == 0 ? "" : "," + ekstra) + "}");

    internal static string Tekst(JsonNode? n) => n == null ? "null" : n.ToJsonString();
}
