using System.Net;
using System.Net.Http;
using System.Runtime.CompilerServices;
using System.Text.Json.Nodes;
using Felles.Core;

[assembly: CollectionBehavior(DisableTestParallelization = true)]

namespace Almanakk.Core.Tests;

internal static class Oppsett
{
    [ModuleInitializer]
    internal static void Start() => Tid.Sone = TimeZoneInfo.FindSystemTimeZoneById("Europe/Oslo");

    /// <summary>Tirsdag 5. januar 2027 kl. 10.</summary>
    public static readonly DateTimeOffset Naa = Tid.Paa(2027, 1, 5, 10);

    public static string Mappe()
    {
        string m = Path.Combine(Path.GetTempPath(), "almanakk-test-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(m);
        return m;
    }
}

/// <summary>Kjører testen på én tråd, slik lageret kjører på UI-tråden.</summary>
internal sealed class Enkelttraad : SynchronizationContext
{
    private readonly System.Collections.Concurrent.BlockingCollection<(SendOrPostCallback, object?)> _ko = [];
    public override void Post(SendOrPostCallback d, object? state) { try { _ko.Add((d, state)); } catch (InvalidOperationException) { } }

    public static void Kjor(Func<Task> test)
    {
        var (gammel, meg) = (Current, new Enkelttraad());
        SetSynchronizationContext(meg);
        try
        {
            var t = test();
            t.ContinueWith(_ => meg._ko.CompleteAdding(), TaskScheduler.Default);
            foreach (var (d, s) in meg._ko.GetConsumingEnumerable()) d(s);
            t.GetAwaiter().GetResult();
        }
        finally { SetSynchronizationContext(gammel); }
    }
}

/// <summary>Pauser som går over med en gang, unntatt dem testen holder igjen.</summary>
internal sealed class FalskVent
{
    private readonly List<(TimeSpan T, TaskCompletionSource K)> _holdt = [];
    /// <summary>Pauser på minst så mange sekunder venter til <see cref="Slipp"/>.</summary>
    public double HoldFra { get; set; } = double.MaxValue;
    /// <summary>Hver pause slipper annet arbeid til, så en venting i løkke ikke låser tråden.</summary>
    public bool Luft { get; set; }
    public List<TimeSpan> Alle { get; } = [];

    public Task Vent(TimeSpan t, CancellationToken ct)
    {
        Alle.Add(t);
        if (ct.IsCancellationRequested) return Task.FromCanceled(ct);
        if (t.TotalSeconds < HoldFra) return Luft ? Task.Delay(1, ct) : Task.CompletedTask;
        var k = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        ct.Register(() => k.TrySetCanceled(ct));
        _holdt.Add((t, k));
        return k.Task;
    }

    public void Slipp()
    {
        HoldFra = double.MaxValue;
        foreach (var (_, k) in _holdt) k.TrySetResult();
        _holdt.Clear();
    }
}

internal sealed class FalskeNokler(params Googlekonto[] kontoer) : INokkelleverandor
{
    public GoogleFeil? Feil { get; set; }
    public int Hentet { get; private set; }
    public List<string> Forkastet { get; } = [];
    public Task<IReadOnlyList<Googlekonto>> KontoerAsync(CancellationToken avbryt = default) => Feil == null ? Task.FromResult<IReadOnlyList<Googlekonto>>(kontoer) : Task.FromException<IReadOnlyList<Googlekonto>>(Feil);
    public Task<string> NokkelAsync(Guid konto, CancellationToken avbryt = default) => Task.FromResult("nokkel-" + ++Hentet);
    public void Forkast(Guid konto, string nokkel) => Forkastet.Add(nokkel);
    public void Nullstill() { }
}

/// <summary>Google Kalender i minnet. Tar imot og gir de samme feltene som den ekte.</summary>
internal sealed class FalskGoogle : IGoogleKalender
{
    public readonly Dictionary<(string Kalender, string Id), JsonObject> Alt = [];
    public readonly List<Kalender> Kalendere = [];
    /// <summary>«opprett», «endre», «slett», «flytt» med id og om deltakerne fikk beskjed.</summary>
    public readonly List<(string Hva, string Id, bool Send, JsonObject? Felt)> Kall = [];
    /// <summary>Gir feilen kallet skal få. Andre verdi: om Google likevel utførte det.</summary>
    public Func<string, (GoogleFeil Feil, bool Utfort)?>? Feil { get; set; }
    /// <summary>Alle kall til denne kontoen svarer «må logge inn».</summary>
    public Guid? FeilKonto { get; set; }
    public List<Tidsrom> Opptatt { get; } = [];
    public Func<Task>? FoerHenting { get; set; }

    public static GoogleFeil UtenNett => new(GoogleFeiltype.UtenNett, "Uten nett.", indre: new HttpRequestException(HttpRequestError.NameResolutionError));
    public static GoogleFeil Tidsavbrudd => new(GoogleFeiltype.UtenNett, "Google svarte ikke i tide.");

    private T Kjor<T>(string hva, Func<T> gjor, Guid konto = default)
    {
        if (FeilKonto == konto) throw new GoogleFeil(GoogleFeiltype.MaaLoggeInn, "Må logge inn.", 401);
        if (Feil?.Invoke(hva) is not { } f) return gjor();
        if (f.Utfort) gjor();
        throw f.Feil;
    }

    private static Hendelse Les(JsonObject o, Kalender k) => GoogleKalender.LesHendelse(JsonNode.Parse(o.ToJsonString()), k) ?? throw new GoogleFeil(GoogleFeiltype.Server, "Finnes ikke.", 410);
    private JsonObject Hent(Kalender k, string id)
    {
        if (Alt.TryGetValue((k.Id, id), out var o)) return o;
        int i = id.LastIndexOf('_');   // en forekomst som ikke er endret for seg
        if (i > 0 && Alt.TryGetValue((k.Id, id[..i]), out var m) && Forekomster(m).FirstOrDefault(f => f.Str("id") == id) is { } f) return f;
        throw new GoogleFeil(GoogleFeiltype.Server, "Finnes ikke.", 404);
    }

    public Hendelse Legg(Kalender k, string id, string tittel, DateTimeOffset start, DateTimeOffset slutt, string? regel = null, Action<Utkast>? mer = null)
    {
        var u = new Utkast { Tittel = tittel, Start = start, Slutt = slutt };
        mer?.Invoke(u);
        var f = GoogleKalender.Felt(u);
        f["id"] = id;
        if (regel != null) f["recurrence"] = new JsonArray(regel);
        Alt[(k.Id, id)] = f;
        return Les(f, k);
    }

    /// <summary>Daglige og ukentlige serier uten dager, nok til testene.</summary>
    private static IEnumerable<JsonObject> Forekomster(JsonObject m)
    {
        var linjer = m.Rader("recurrence").Select(l => l!.GetValue<string>()).ToList();
        if (linjer.FirstOrDefault(l => l.StartsWith("RRULE")) is not { } l || Regel.Les(l) is not { } r) yield break;
        bool dag = m.Felt("start").Str("dateTime") == null;
        DateTimeOffset T(string felt) => dag ? Tid.FraLokal(DateTime.Parse(m.Felt(felt).Str("date")!)) : m.Felt(felt).Tid("dateTime")!.Value;
        DateTimeOffset start = T("start"), slutt = T("end");
        for (int n = 0; n < (r.Antall ?? 60); n++)
        {
            var s = Tid.LeggTilDager(start, n * r.Intervall * (r.Hyppighet == Hyppighet.Ukentlig ? 7 : 1));
            if (r.Til is { } til && s > til) yield break;
            string hale = dag ? Tid.Lokal(s).ToString("yyyyMMdd") : s.UtcDateTime.ToString("yyyyMMdd'T'HHmmss'Z'");
            if (linjer.Any(x => x.StartsWith("EXDATE") && x.EndsWith(hale))) continue;
            var o = (JsonObject)m.DeepClone();
            o.Remove("recurrence");
            o["id"] = m.Str("id") + "_" + hale;
            o["recurringEventId"] = m.Str("id");
            var e = dag ? Tid.LeggTilDager(s, Tid.DagerMellom(start, slutt)) : s + (slutt - start);
            var f = GoogleKalender.Felt(new() { Start = s, Slutt = dag ? Tid.LeggTilDager(e, -1) : e, HeleDagen = dag });
            (o["start"], o["end"]) = (f["start"]!.DeepClone(), f["end"]!.DeepClone());
            yield return o;
        }
    }

    public Task<IReadOnlyList<Kalender>> KalendereAsync(Guid konto, CancellationToken avbryt = default) =>
        Gjor(() => Kjor<IReadOnlyList<Kalender>>("kalendere", () => Kalendere.Where(k => k.KontoId == konto).ToList()));

    public async Task<IReadOnlyList<Hendelse>> HendelserAsync(Kalender k, DateTimeOffset fra, DateTimeOffset til, CancellationToken avbryt = default)
    {
        if (FoerHenting != null) await FoerHenting();
        return Kjor<IReadOnlyList<Hendelse>>("hendelser", () =>
        {
            var mine = Alt.Where(p => p.Key.Kalender == k.Id).Select(p => p.Value).ToList();
            var endret = mine.Select(o => o.Str("id")).ToHashSet();
            return mine.SelectMany(o => o.ContainsKey("recurrence") && o.Rader("recurrence").Any() ? Forekomster(o).Where(f => !endret.Contains(f.Str("id"))) : [o])
                .Select(o => GoogleKalender.LesHendelse(o, k)).OfType<Hendelse>().Where(h => h.Slutt > fra && h.Start < til).ToList();
        });
    }

    public async Task<IReadOnlyList<Hendelse>> SokAsync(Kalender k, string tekst, DateTimeOffset fra, DateTimeOffset til, int maks, CancellationToken avbryt = default) =>
        (await HendelserAsync(k, fra, til, avbryt)).Where(h => h.Tittel.Contains(tekst, StringComparison.OrdinalIgnoreCase)).Take(maks).ToList();

    public Task<(Hendelse Hendelse, IReadOnlyList<string> Regler)> HentAsync(Kalender k, string id, CancellationToken avbryt = default) => Gjor(() => Kjor("hent", () =>
    {
        var o = Hent(k, id);
        return (Les(o, k), (IReadOnlyList<string>)o.Rader("recurrence").Select(l => l!.GetValue<string>()).ToList());
    }));

    public Task<JsonObject> HentRaaAsync(Kalender k, string id, CancellationToken avbryt = default) => Gjor(() => Kjor("hent", () => (JsonObject)Hent(k, id).DeepClone()));

    public Task<int> ForekomsterFoerAsync(Kalender k, string serie, Hendelse forekomst, CancellationToken avbryt = default) =>
        Gjor(() => Forekomster(Hent(k, serie)).Count(f => Les(f, k).Start < forekomst.OpprinneligStart));

    public Task<Hendelse> OpprettAsync(Kalender k, JsonObject felt, bool send, string? id, CancellationToken avbryt = default) => Gjor(() => Kjor("opprett", () =>
    {
        id ??= Guid.NewGuid().ToString("N");
        if (Alt.TryGetValue((k.Id, id), out var finnes)) return Les(finnes, k);   // 409: ingen ny, ingen ny invitasjon
        Kall.Add(("opprett", id, send, felt));
        var o = (JsonObject)felt.DeepClone();
        o["id"] = id;
        Alt[(k.Id, id)] = o;
        return Les(o, k);
    }, k.KontoId));

    public Task<Hendelse> EndreAsync(Kalender k, string id, JsonObject felt, bool send, CancellationToken avbryt = default) => Gjor(() => Kjor("endre", () =>
    {
        var o = (JsonObject)Hent(k, id).DeepClone();
        Kall.Add(("endre", id, send, felt));
        // Google setter «self» og «organizer» selv i svaret
        var foer = o.Rader("attendees").Select(d => (Adr: d.Str("email"), Selv: d.Bool("self"), Arr: d.Bool("organizer"))).ToList();
        foreach (var (n, v) in felt) o[n] = v?.DeepClone();
        foreach (var d in o.Rader("attendees").OfType<JsonObject>())
            foreach (var f in foer.Where(f => f.Adr == d.Str("email"))) { if (f.Selv == true) d["self"] = true; if (f.Arr == true) d["organizer"] = true; }
        Alt[(k.Id, id)] = o;
        return Les(o, k);
    }, k.KontoId));

    public Task SlettAsync(Kalender k, string id, bool send, CancellationToken avbryt = default) => Gjor(() => Kjor("slett", () =>
    {
        Kall.Add(("slett", id, send, null));
        int i = id.LastIndexOf('_');
        if (i > 0 && !Alt.ContainsKey((k.Id, id)) && Alt.TryGetValue((k.Id, id[..i]), out var m)) ((JsonArray)m["recurrence"]!).Add("EXDATE:" + id[(i + 1)..]);
        return Alt.Remove((k.Id, id));
    }, k.KontoId));

    public Task<Hendelse> FlyttAsync(Kalender fra, Kalender til, string id, bool send, CancellationToken avbryt = default) => Gjor(() => Kjor("flytt", () =>
    {
        var o = Hent(fra, id);
        Kall.Add(("flytt", id, send, null));
        Alt.Remove((fra.Id, id));
        Alt[(til.Id, id)] = o;
        return Les(o, til);
    }));

    public Task<IReadOnlyList<Tidsrom>> OpptattAsync(Guid konto, string kalenderId, DateTimeOffset fra, DateTimeOffset til, CancellationToken avbryt = default) =>
        Gjor(() => Kjor<IReadOnlyList<Tidsrom>>("opptatt", () => Opptatt.ToList()));

    /// <summary>Svaret kommer aldri i samme øyeblikk, som på ekte.</summary>
    private static async Task<T> Gjor<T>(Func<T> f) { await Task.Yield(); return f(); }
}

/// <summary>Serveren. Ukjente kall gir tomt svar, og alt skrives ned.</summary>
internal sealed class FalskServer : ISupabase
{
    public bool ErInnlogget { get; set; } = true;
    public string Navn { get; set; } = "kari@example.com";
    public string? Konto => ErInnlogget ? Navn : null;
    public event EventHandler? InnloggingEndret;
    public List<(string Metode, string Sti, JsonNode? Json, string? Prefer)> Kall { get; } = [];
    public Func<string, string, JsonNode?, string?>? Svar { get; set; }

    public Task LoggInnAsync(string epost, string passord, CancellationToken avbryt = default) { ErInnlogget = true; InnloggingEndret?.Invoke(this, EventArgs.Empty); return Task.CompletedTask; }
    public Task LoggUtAsync() { ErInnlogget = false; InnloggingEndret?.Invoke(this, EventArgs.Empty); return Task.CompletedTask; }

    public async Task<string> SendAsync(HttpMethod metode, string sti, string? json = null, IReadOnlyDictionary<string, string>? hoder = null, CancellationToken avbryt = default)
    {
        await Task.Yield();
        var j = json == null ? null : JsonNode.Parse(json);
        lock (Kall) Kall.Add((metode.Method, sti, j, hoder?.GetValueOrDefault("Prefer")));
        return Svar?.Invoke(metode.Method, sti, j) ?? "[]";
    }

    public static SupabaseFeil UtenNett => new("Uten nett.", null, true);
}

internal sealed class FalskHttp(Func<HttpRequestMessage, string, HttpResponseMessage> svar) : HttpMessageHandler
{
    public List<(string Metode, string Url, string Kropp, string? Nokkel)> Kall { get; } = [];
    public int Samtidig, Mest;
    public TimeSpan Pause { get; set; }

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage r, CancellationToken ct)
    {
        int n = Interlocked.Increment(ref Samtidig);
        lock (Kall) Mest = Math.Max(Mest, n);
        string kropp = r.Content == null ? "" : await r.Content.ReadAsStringAsync(ct);
        if (Pause > TimeSpan.Zero) await Task.Delay(Pause, ct);
        lock (Kall) Kall.Add((r.Method.Method, r.RequestUri!.AbsoluteUri, kropp, r.Headers.Authorization?.Parameter));
        try { return svar(r, kropp); } finally { Interlocked.Decrement(ref Samtidig); }
    }

    public static HttpResponseMessage Json(string json, HttpStatusCode kode = HttpStatusCode.OK) => new(kode) { Content = new StringContent(json, System.Text.Encoding.UTF8, "application/json") };
}

/// <summary>Et lager med to kontoer og oppdiktede kalendere.</summary>
internal sealed class Rigg
{
    public static readonly Guid A = Guid.Parse("11111111-1111-1111-1111-111111111111"), B = Guid.Parse("22222222-2222-2222-2222-222222222222");
    public readonly Kalender Privat = new() { KontoId = A, KalenderId = "kari@example.com", Navn = "Kari", KanSkrive = true, Primaer = true, Eier = true };
    public readonly Kalender Felles = new() { KontoId = A, KalenderId = "felles@group.example.com", Navn = "Felles", KanSkrive = true, Eier = true };
    public readonly Kalender Annen = new() { KontoId = B, KalenderId = "kari@forening.example.com", Navn = "Kasserer", KanSkrive = true, Primaer = true, Eier = true };
    public readonly Kalender Rom = new() { KontoId = B, KalenderId = "rom1@resource.example.com", Navn = "Møterom Storsalen" };
    public readonly FalskGoogle Google = new();
    public readonly FalskeNokler Nokler = new(new(A, "kari@example.com"), new(B, "kari@forening.example.com"));
    public readonly FalskVent Vent = new();
    public readonly List<string> Logg = [];
    public readonly string Mappe;
    public DateTimeOffset Naa = Oppsett.Naa;
    public readonly Innstillingslager Inn;
    public readonly Kalenderlager Lager;

    public Rigg(string? mappe = null)
    {
        Mappe = mappe ?? Oppsett.Mappe();
        Google.Kalendere.AddRange([Privat, Felles, Annen, Rom]);
        Inn = new(Path.Combine(Mappe, "innstillinger.json"), () => Naa);
        Lager = NyttLager();
    }

    public Kalenderlager NyttLager() => new(Google, Nokler, Inn, Mappe, () => Naa, Vent.Vent, (s, m, _) => Logg.Add(s + ": " + m));

    public async Task HentAsync() { await Lager.OppdaterAsync(Naa); await Lager.BakgrunnFerdigAsync(); }
    public IReadOnlyList<Hendelse> Paa(int m, int d, int aar = 2027) => Lager.Hendelser(Tid.Paa(aar, m, d));
    public Hendelse Finn(string tittel) => Lager.AlleHendelser.OrderBy(h => h.Start).First(h => h.Tittel == tittel);
    public static Utkast Ny(string tittel, int dag = 6, int time = 12) => new() { Tittel = tittel, Start = Tid.Paa(2027, 1, dag, time), Slutt = Tid.Paa(2027, 1, dag, time + 1) };
    public static Deltaker Ola => new("ola@example.com", "Ola Nordmann");
}
