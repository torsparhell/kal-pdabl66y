using System.Globalization;
using System.Net;
using System.Net.Http;
using System.Text;
using System.Text.Json.Nodes;

namespace Almanakk.Skjerm.Prove;

/// <summary>Later som. Alt i minnet: ingen nettverkskall, og innloggingen er borte når appen lukkes.</summary>
internal sealed class FalskSupabase(bool innlogget) : ISupabase
{
    public bool ErInnlogget => Konto != null;
    public string? Konto { get; private set; } = innlogget ? "tor@eksempel.no" : null;
    public event EventHandler? InnloggingEndret;

    public async Task LoggInnAsync(string epost, string passord, CancellationToken avbryt = default)
    {
        await Task.Delay(400, avbryt);
        if (string.IsNullOrWhiteSpace(epost) || passord.Length == 0) throw new SupabaseFeil("Skriv e-post og passord.", null, false);
        Konto = epost.Trim();
        InnloggingEndret?.Invoke(this, EventArgs.Empty);
    }

    public Task LoggUtAsync()
    {
        Konto = null;
        InnloggingEndret?.Invoke(this, EventArgs.Empty);
        return Task.CompletedTask;
    }

    public Task<string> SendAsync(HttpMethod metode, string sti, string? json = null, IReadOnlyDictionary<string, string>? hoder = null, CancellationToken avbryt = default)
    {
        string tabell = sti.Split('?')[0].Replace("rest/v1/", "");
        JsonNode? kropp = json == null ? null : JsonNode.Parse(json);
        return Task.FromResult(tabell switch
        {
            "mote_forslag" => Forslag(metode, sti, kropp),
            "mote_forslag_tider" => Tider(kropp),
            "mote_forslag_svar" => Svar(sti, kropp),
            "kalender_endringsforslag" when metode == HttpMethod.Get => new JsonArray(Provedata.Endringer.Where(e => sti.Contains((string)e["event_id"]!) && (string)e["status"]! == "ny").Select(e => (JsonNode?)e.DeepClone()).ToArray()).ToJsonString(),
            "kalender_endringsforslag" => Endring(sti, kropp),
            _ => "[]",
        });
    }

    private static string Id(string sti) => sti.Split("eq.")[^1].Split('&')[0];

    private static string Forslag(HttpMethod metode, string sti, JsonNode? kropp)
    {
        var alle = Provedata.Forslag;
        if (metode == HttpMethod.Post)
        {
            var ny = (JsonObject)kropp!.DeepClone();
            (ny["id"], ny["token"], ny["status"], ny["oppdatert"], ny["tider"], ny["svar"]) = (Guid.NewGuid().ToString(), "prove" + alle.Count, "apen", Provedata.Iso(Provedata.Naa()), new JsonArray(), new JsonArray());
            alle.Insert(0, ny);
            return new JsonArray(ny.DeepClone()).ToJsonString();
        }
        if (metode == HttpMethod.Delete) { alle.RemoveAll(f => (string)f["id"]! == Id(sti)); return ""; }
        if (metode == HttpMethod.Patch)
        {
            foreach (var f in alle.Where(f => (string)f["id"]! == Id(sti))) foreach (var (n, v) in (JsonObject)kropp!) f[n] = v?.DeepClone();
            return "";
        }
        return new JsonArray(alle.Where(f => !sti.Contains("id=eq.") || (string)f["id"]! == Id(sti)).Select(f => (JsonNode?)f.DeepClone()).ToArray()).ToJsonString();
    }

    private static string Tider(JsonNode? kropp)
    {
        foreach (var t in (JsonArray)kropp!)
        {
            var o = (JsonObject)t!.DeepClone();
            o["id"] = Guid.NewGuid().ToString();
            ((JsonArray)Provedata.Forslag.First(f => (string)f["id"]! == (string)o["forslag"]!)["tider"]!).Add(o);
        }
        return "";
    }

    private static string Svar(string sti, JsonNode? kropp)
    {
        foreach (var s in Provedata.Forslag.SelectMany(f => (JsonArray)f["svar"]!).Where(s => (string)s!["id"]! == Id(sti))) s!["godkjent"] = kropp!["godkjent"]?.DeepClone();
        return "";
    }

    private static string Endring(string sti, JsonNode? kropp)
    {
        foreach (var e in Provedata.Endringer.Where(e => Uri.EscapeDataString((string)e["nokkel"]!) == Id(sti))) e["status"] = kropp!["status"]?.DeepClone();
        return "";
    }
}

internal sealed class FalskeNokler : INokkelleverandor
{
    public Task<IReadOnlyList<Googlekonto>> KontoerAsync(CancellationToken avbryt = default) => Task.FromResult<IReadOnlyList<Googlekonto>>([Provedata.Privat, Provedata.Kasserer]);
    public Task<string> NokkelAsync(Guid konto, CancellationToken avbryt = default) => Task.FromResult(konto.ToString());
    public void Forkast(Guid konto, string nokkel) { }
    public void Nullstill() { }
}

/// <summary>Google, Yr og Kartverket i minnet. Kjenner den ikke adressen, svarer den 404. Den kaller aldri nettet.</summary>
internal sealed class FalskNett : HttpMessageHandler
{
    private static HttpResponseMessage Svar(JsonNode? j, HttpStatusCode kode = HttpStatusCode.OK) => new(kode) { Content = new StringContent(j?.ToJsonString() ?? "", Encoding.UTF8, "application/json") };

    /// <summary>Selvtesten kan svare i stedet, for eksempel med en feil. Null = det vanlige svaret.</summary>
    public static Func<HttpRequestMessage, Task<HttpResponseMessage?>>? Fang { get; set; }
    /// <summary>Alt som ble skrevet til Google, i rekkefølge.</summary>
    public static List<string> Skrevet { get; } = [];

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage m, CancellationToken avbryt)
    {
        if (Fang is { } fang && await fang(m) is { } svar) return svar;
        if (m.Method != HttpMethod.Get && m.RequestUri!.AbsolutePath.Contains("/calendars/")) Skrevet.Add($"{m.Method} {m.RequestUri!.PathAndQuery} {(m.Content == null ? "" : await m.Content.ReadAsStringAsync(avbryt))}");
        string url = m.RequestUri!.AbsoluteUri, sti = m.RequestUri.AbsolutePath;
        string kropp = m.Content == null || m.Content.Headers.ContentType?.MediaType != "application/json" ? "" : await m.Content.ReadAsStringAsync(avbryt);
        await Task.Delay(30, avbryt);
        string konto = m.Headers.Authorization?.Parameter ?? "";
        lock (Provedata.Laas) return Rute(m.Method, m.RequestUri, url, sti, kropp == "" ? null : JsonNode.Parse(kropp), konto);
    }

    private static string? Param(Uri u, string navn) => u.Query.TrimStart('?').Split('&').Select(d => d.Split('=', 2)).Where(d => d[0] == navn && d.Length == 2).Select(d => Uri.UnescapeDataString(d[1])).FirstOrDefault();

    private static HttpResponseMessage Rute(HttpMethod metode, Uri u, string url, string sti, JsonNode? kropp, string konto)
    {
        if (sti.EndsWith("/calendarList")) return Svar(new JsonObject { ["items"] = new JsonArray(Provedata.Kalendere.Where(k => k.Konto.Id.ToString() == konto).Select(k => (JsonNode?)k.Json()).ToArray()) });
        if (sti.EndsWith("/freeBusy"))
        {
            // Rommet er opptatt 09–12 den 21., og bare det som ligger i tidsrommet det spørres om, kommer tilbake
            bool treffer = DateTimeOffset.Parse((string)kropp!["timeMin"]!, CultureInfo.InvariantCulture) < Provedata.D(21, 12) && DateTimeOffset.Parse((string)kropp["timeMax"]!, CultureInfo.InvariantCulture) > Provedata.D(21, 9);
            var ut = new JsonObject();
            foreach (var i in (JsonArray)kropp!["items"]!) ut[(string)i!["id"]!] = new JsonObject { ["busy"] = treffer ? new JsonArray(new JsonObject { ["start"] = Provedata.Iso(Provedata.D(21, 9)), ["end"] = Provedata.Iso(Provedata.D(21, 12)) }) : new JsonArray() };
            return Svar(new JsonObject { ["calendars"] = ut });
        }
        if (sti.Contains("/calendar/v3/calendars/"))
        {
            string[] d = sti.Split("/calendars/")[1].Split('/');
            string kal = Uri.UnescapeDataString(d[0]);
            if (!Provedata.Google.TryGetValue(kal, out var alt)) return Svar(null, HttpStatusCode.NotFound);
            if (d.Length == 2 && metode == HttpMethod.Get)
            {
                DateTimeOffset fra = DateTimeOffset.Parse(Param(u, "timeMin")!), til = DateTimeOffset.Parse(Param(u, "timeMax")!);
                string? q = Param(u, "q");
                return Svar(new JsonObject { ["items"] = new JsonArray(alt.Values.SelectMany(o => Provedata.Forekomster(o, alt))
                    .Where(o => Provedata.Tid1(o, "end") > fra && Provedata.Tid1(o, "start") < til && (q == null || o.ToJsonString(Provedata.Lesbar).Contains(q, StringComparison.OrdinalIgnoreCase)))
                    .Select(o => (JsonNode?)o.DeepClone()).ToArray()) });
            }
            if (d.Length == 2 && metode == HttpMethod.Post)
            {
                var ny = (JsonObject)kropp!.DeepClone();
                string nid = (string?)ny["id"] ?? Guid.NewGuid().ToString("N");
                ny["id"] = nid;
                alt[nid] = ny;
                return Svar(ny.DeepClone());
            }
            string id = Uri.UnescapeDataString(d[2]);
            if (!alt.TryGetValue(id, out var o1))
                o1 = alt.Values.ToList().SelectMany(x => Provedata.Forekomster(x, alt)).FirstOrDefault(x => (string)x["id"]! == id);
            if (o1 == null) return Svar(null, HttpStatusCode.NotFound);
            if (d.Length == 4 && d[3] == "instances") return Svar(new JsonObject { ["items"] = new JsonArray(Provedata.Forekomster(o1, alt).Select(x => (JsonNode?)x.DeepClone()).ToArray()) });
            if (d.Length == 4 && d[3] == "move")
            {
                alt.Remove(id);
                Provedata.Google[Param(u, "destination")!][id] = o1;
                return Svar(o1.DeepClone());
            }
            if (metode == HttpMethod.Get) return Svar(o1.DeepClone());
            if (metode == HttpMethod.Delete)
            {
                if (!alt.Remove(id)) { var borte = (JsonObject)o1.DeepClone(); borte["status"] = "cancelled"; alt[id] = borte; }
                return Svar(null, HttpStatusCode.NoContent);
            }
            var e = (JsonObject)o1.DeepClone();
            var foer = e["attendees"] is JsonArray a ? a.ToDictionary(x => (string)x!["email"]!, x => ((bool?)x!["self"], (bool?)x["organizer"])) : [];
            foreach (var (n, v) in (JsonObject)kropp!) e[n] = v?.DeepClone();
            foreach (string t in new[] { "start", "end" }) if (e[t] is JsonObject to) foreach (string n in to.Where(p => p.Value == null).Select(p => p.Key).ToList()) to.Remove(n);
            if (e["attendees"] is JsonArray ny2) foreach (var x in ny2) if (foer.TryGetValue((string)x!["email"]!, out var f)) { if (f.Item1 == true) x["self"] = true; if (f.Item2 == true) x["organizer"] = true; }
            alt[id] = e;
            return Svar(e.DeepClone());
        }
        if (sti.Contains("/gmail/v1/users/me/messages"))
        {
            if (konto != Provedata.Privat.Id.ToString()) return Svar(new JsonObject { ["messages"] = new JsonArray() });
            if (sti.EndsWith("/messages")) return Svar(new JsonObject { ["messages"] = url.Contains("Styrem") ? new JsonArray(new JsonObject { ["id"] = "epost1" }) : new JsonArray() });
            return Svar(Provedata.Epost());
        }
        if (sti.Contains("/locationforecast/")) return Svar(Provedata.Yr());
        if (sti.Contains("/stedsnavn/")) return Svar(new JsonObject { ["navn"] = new JsonArray(new[] { ("Eksempelby", "Prøvekommune"), ("Eksempelvik", "Prøvekommune") }.Select(s => (JsonNode?)new JsonObject
            { ["skrivemåte"] = s.Item1, ["representasjonspunkt"] = new JsonObject { ["nord"] = 60.1, ["øst"] = 10.2 }, ["kommuner"] = new JsonArray(new JsonObject { ["kommunenavn"] = s.Item2 }) }).ToArray()) });
        // Google Disk: kontoen har ikke gitt tilgang, så knappen viser forklaringen
        if (sti.Contains("/drive/v3/")) return Svar(new JsonObject { ["error"] = new JsonObject { ["code"] = 403, ["message"] = "Request had insufficient authentication scopes.", ["errors"] = new JsonArray(new JsonObject { ["reason"] = "insufficientPermissions" }) } }, HttpStatusCode.Forbidden);
        return Svar(null, HttpStatusCode.NotFound);
    }
}
