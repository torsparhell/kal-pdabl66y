using System.Net.Http;

namespace Gjoremal.Prove;

/// <summary>Klokka i prøvemodus: lørdag 26. desember 2026 kl. 13 i Oslo da appen ble startet, og så går den som vanlig.</summary>
internal sealed class Proveklokke : IKlokke
{
    private static readonly DateTimeOffset Start = new(2026, 12, 26, 12, 0, 0, TimeSpan.Zero);
    private readonly System.Diagnostics.Stopwatch _gaatt = System.Diagnostics.Stopwatch.StartNew();
    public DateTimeOffset Naa => Start + _gaatt.Elapsed;
    public TimeZoneInfo Sone { get; } = TimeZoneInfo.FindSystemTimeZoneById("Europe/Oslo");
}

/// <summary>
/// En liten database i minnet til prøvemodus. Ingen nettkall, ingenting lagres når appen lukkes, og ingenting kan nå den ekte
/// databasen: denne klassen har ingen adresse å sende til.
/// </summary>
internal sealed class FalskSupabase : ISupabase
{
    private readonly Dictionary<string, List<JsonObject>> _tabeller = new();
    private int _nr;
    /// <summary>Serveren sier nei til nye oppgaver.</summary>
    public bool AvviserNye { get; set; }

    public FalskSupabase(bool innlogget) => Konto = innlogget ? "prove@example.com" : null;

    public bool ErInnlogget => Konto != null;
    public string? Konto { get; private set; }
    public event EventHandler? InnloggingEndret;

    public async Task LoggInnAsync(string epost, string passord, CancellationToken avbryt = default)
    {
        await Task.Delay(500, avbryt);
        if (epost.Trim().Length == 0 || passord.Length == 0) throw new SupabaseFeil("Feil e-post eller passord.", 400, false);
        Konto = epost.Trim();
        InnloggingEndret?.Invoke(this, EventArgs.Empty);
    }

    public Task LoggUtAsync()
    {
        Konto = null;
        InnloggingEndret?.Invoke(this, EventArgs.Empty);
        return Task.CompletedTask;
    }

    public List<JsonObject> Tabell(string navn) => _tabeller.TryGetValue(navn, out var t) ? t : _tabeller[navn] = new();
    public void Legg(string tabell, JsonObject rad) => Tabell(tabell).Add(rad);
    public void Config(string id, JsonNode verdi) => Legg("config", new JsonObject { ["id"] = id, ["tekst"] = verdi.ToJsonString() });

    public async Task<string> SendAsync(HttpMethod metode, string sti, string? json = null, IReadOnlyDictionary<string, string>? hoder = null, CancellationToken avbryt = default)
    {
        await Task.Delay(15, avbryt);
        if (!ErInnlogget) throw new SupabaseFeil("Du er logget ut.", 401, false);
        if (AvviserNye && metode == HttpMethod.Post && sti.StartsWith("rest/v1/tasks", StringComparison.Ordinal)) throw new SupabaseFeil("Avvist i prøvemodus.", 400, false);
        return Svar(metode.Method, sti, json == null ? null : JsonNode.Parse(json));
    }

    private string Svar(string metode, string sti, JsonNode? data)
    {
        string[] deler = sti.Split('?', 2);
        switch (deler[0])
        {
            case "rest/v1/rpc/gjoreliste_uke": return Provedata.Uke((string?)data?["fra"] ?? "").ToJsonString();
            case "rest/v1/rpc/handle_varer": return Provedata.Varer().ToJsonString();
            case "functions/v1/gjoreliste-utkast": return Provedata.Utkast((string?)data?["task_id"] ?? "").ToJsonString();
            case "functions/v1/gjoreliste-si": return Si(data);
            case "functions/v1/app-claude": return AppClaude(data);
        }
        if (!deler[0].StartsWith("rest/v1/", StringComparison.Ordinal) || deler[0].Contains("/rpc/")) return "[]";
        List<JsonObject> tabell = Tabell(deler[0]["rest/v1/".Length..]);
        Dictionary<string, string> q = (deler.Length > 1 ? deler[1] : "").Split('&', StringSplitOptions.RemoveEmptyEntries).Select(p => p.Split('=', 2))
            .GroupBy(p => p[0]).ToDictionary(g => g.Key, g => Uri.UnescapeDataString(g.Last().ElementAtOrDefault(1) ?? ""));
        bool Passer(JsonObject r) => q.All(p => p.Key is "select" or "order" or "limit" or "offset" or "on_conflict" || Filter(r[p.Key], p.Value));
        switch (metode)
        {
            case "GET":
                IEnumerable<JsonObject> rader = tabell.Where(Passer);
                if (q.TryGetValue("offset", out string? o) && int.TryParse(o, out int hopp)) rader = rader.Skip(hopp);
                if (q.TryGetValue("limit", out string? l) && int.TryParse(l, out int maks)) rader = rader.Take(maks);
                return new JsonArray(rader.Select(r => r.DeepClone()).ToArray()).ToJsonString();
            case "POST":
                if (data is JsonObject ny && tabell.All(r => (string?)r["id"] != (string?)ny["id"])) tabell.Add((JsonObject)ny.DeepClone());
                return "";
            case "PATCH":
                foreach (JsonObject r in tabell.Where(Passer).ToList())
                    foreach (var (navn, v) in data as JsonObject ?? new JsonObject()) r[navn] = v?.DeepClone();
                return "";
            default:
                tabell.RemoveAll(Passer);
                return "";
        }
    }

    private static bool Filter(JsonNode? n, string f)
    {
        string v = n == null ? "null" : n.GetValueKind() == System.Text.Json.JsonValueKind.String ? (string)n! : n.ToJsonString();
        if (f.StartsWith("eq.", StringComparison.Ordinal)) return v == f[3..] || (v == "null" && f == "eq.false");
        if (f.StartsWith("gte.", StringComparison.Ordinal)) return string.CompareOrdinal(v, f[4..]) >= 0;
        if (f.StartsWith("in.(", StringComparison.Ordinal)) return f[4..^1].Split(',').Select(x => x.Trim('"')).Contains(v);
        return true;
    }

    /// <summary>Claude «jobber» i fire sekunder og svarer med tre valg.</summary>
    private string Si(JsonNode? data)
    {
        string id = "prove-si-" + ++_nr, oppgave = (string?)data?["task_id"] ?? "";
        JsonObject rad = Provedata.SiRunde(id, oppgave, (string?)data?["tekst"] ?? "", "jobber");
        Legg("gjoreliste_si", rad);
        SynchronizationContext? traad = SynchronizationContext.Current;
        _ = Task.Delay(4000).ContinueWith(_ => traad?.Post(_ => rad["status"] = "klar", null), TaskScheduler.Default);
        return new JsonObject { ["id"] = id }.ToJsonString();
    }

    private string AppClaude(JsonNode? inn)
    {
        List<JsonObject> ko = Tabell("app_tilbakemelding");
        string id = (string?)inn?["id"] ?? "";
        switch ((string?)inn?["handling"])
        {
            case "tolk": return new JsonObject { ["type"] = "ønske", ["tittel"] = "Større skrift i lista", ["tekst"] = "Titlene i lista kan være litt større. (Oppdiktet svar i prøvemodus.)" }.ToJsonString();
            case "lagre":
                ko.Insert(0, new JsonObject { ["id"] = "tb" + ++_nr, ["app"] = "gjoreliste", ["type"] = (string?)inn?["type"], ["tittel"] = (string?)inn?["tittel"], ["status"] = "venter" });
                return "{\"id\":\"ny\"}";
            case "dropp" or "gjenopprett":
                if (ko.FirstOrDefault(r => (string?)r["id"] == id) is JsonObject rad) rad["status"] = (string?)inn?["handling"] == "dropp" ? "droppet" : "venter";
                return "{\"ok\":true}";
            default: return new JsonObject { ["rader"] = new JsonArray(ko.Where(r => (string?)r["status"] == "venter").Select(r => r.DeepClone()).ToArray()) }.ToJsonString();
        }
    }
}

/// <summary>Vedlegg i prøvemodus: ikonet til appen.</summary>
internal sealed class FalsktFillager : IFillager
{
    private readonly Dictionary<string, byte[]> _filer = new();
    public Task LastOppAsync(string sti, byte[] innhold, string type, CancellationToken avbryt = default)
    {
        _filer[sti] = innhold;
        return Task.CompletedTask;
    }
    public Task<byte[]> HentAsync(string sti, CancellationToken avbryt = default) =>
        Task.FromResult(_filer.TryGetValue(sti, out byte[]? f) ? f : File.ReadAllBytes(System.IO.Path.Combine(AppContext.BaseDirectory, "Assets", "Gjoremal.ico")));
}
