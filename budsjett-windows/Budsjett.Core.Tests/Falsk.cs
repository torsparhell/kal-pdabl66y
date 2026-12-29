global using Xunit;
using System.Net.Http;
using System.Text.Json;
using System.Text.Json.Nodes;
using Felles.Core;

namespace Budsjett.Core.Tests;

/// <summary>Et kall appen gjorde.</summary>
public sealed record Kall(string Handling, JsonObject Body);

/// <summary>Supabase uten nett. Alle navn, beløp og kontoer i testene er oppdiktede.</summary>
public sealed class FalskSupabase : ISupabase
{
    private readonly object _laas = new();
    public List<Kall> Logg { get; } = new();
    public Dictionary<string, Func<JsonObject, string>> Svar { get; } = new();
    /// <summary>Feilen for hvert kall. Null slipper det gjennom.</summary>
    public Func<string, JsonObject, Exception?>? Feil { get; set; }
    /// <summary>Holder et kall tilbake til oppgaven er ferdig.</summary>
    public Func<string, Task?>? Vent { get; set; }

    public bool ErInnlogget { get; set; } = true;
    /// <summary>Kontoen den som logger inn, får.</summary>
    public string Navn { get; set; } = "test@example.com";
    public string? Konto => ErInnlogget ? Navn : null;
    public event EventHandler? InnloggingEndret;

    /// <summary>Kontoen har kode-app: passordet er bare halve innloggingen.</summary>
    public bool KodeApp { get; set; }
    public bool VenterPaaKode { get; private set; }

    public async Task BekreftKodeAsync(string kode, CancellationToken avbryt = default)
    {
        if (kode != "123456") throw new SupabaseFeil("Feil kode. Prøv igjen.", 422, utenNett: false);
        (KodeApp, VenterPaaKode) = (false, false);
        await LoggInnAsync("", "", avbryt);
    }

    public void AvbrytKode() => VenterPaaKode = false;

    public Task LoggInnAsync(string epost, string passord, CancellationToken avbryt = default)
    {
        if (KodeApp)
        {
            VenterPaaKode = true;
            throw new SupabaseFeil("Skriv koden", null, utenNett: false) { KreverKode = true };
        }
        if (Feil?.Invoke("logg_inn", new()) is { } f) throw f;
        ErInnlogget = true;
        InnloggingEndret?.Invoke(this, EventArgs.Empty);
        return Task.CompletedTask;
    }

    public Task LoggUtAsync()
    {
        ErInnlogget = false;
        InnloggingEndret?.Invoke(this, EventArgs.Empty);
        return Task.CompletedTask;
    }

    public async Task<string> SendAsync(HttpMethod metode, string sti, string? json = null, IReadOnlyDictionary<string, string>? hoder = null, CancellationToken avbryt = default)
    {
        const string rot = "functions/v1/budsjett/";
        Assert.StartsWith(rot, sti);
        Assert.Equal(HttpMethod.Post, metode);
        var handling = sti[rot.Length..];
        var body = JsonNode.Parse(json!)!.AsObject();
        lock (_laas) Logg.Add(new(handling, body));
        if (Vent?.Invoke(handling) is { } v) await v;
        if (Feil?.Invoke(handling, body) is { } f) throw f;
        return Svar.TryGetValue(handling, out var s) ? s(body) : """{"ok":true}""";
    }

    public IReadOnlyList<Kall> Av(string handling) { lock (_laas) return Logg.Where(k => k.Handling == handling).ToList(); }
    public IReadOnlyList<Kall> Endringer { get { lock (_laas) return Logg.Where(k => !Mellomlager.Lese.Contains(k.Handling) && k.Handling is not ("stempel" or "planlagte_kjor" or "flytt_forslag")).ToList(); } }

    // ---- Feilene nettlaget gir ----
    public static Exception UtenNett() => new SupabaseFeil("Uten nett", null, true, null, new HttpRequestException(HttpRequestError.ConnectionError));
    public static Exception Tidsavbrudd() => new TaskCanceledException();
    public static Exception Status(int kode, string feil = "") =>
        new SupabaseFeil("Feil", kode, kode is 408 or 429 or 502 or 503 or 504, new JsonObject { ["feil"] = feil }.ToJsonString());
}

/// <summary>En klokke testen flytter selv. Ventinger er ferdige når tiden er kommet dit.</summary>
public sealed class StyrtKlokke : IKlokke
{
    private readonly object _laas = new();
    private readonly List<(DateTimeOffset Tid, TaskCompletionSource Ferdig)> _venter = new();
    private DateTimeOffset _naa;
    public StyrtKlokke(string norskTid) => Sett(norskTid);
    public DateTimeOffset Naa { get { lock (_laas) return _naa; } }
    public void Sett(string norskTid) { lock (_laas) _naa = Tid(norskTid); }

    public static DateTimeOffset Tid(string norskTid)
    {
        var d = DateTime.Parse(norskTid, System.Globalization.CultureInfo.InvariantCulture);
        return new DateTimeOffset(d, Dato.Oslo.GetUtcOffset(d));
    }

    public Task Vent(TimeSpan tid, CancellationToken avbryt = default)
    {
        var f = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        lock (_laas) _venter.Add((_naa + tid, f));
        avbryt.Register(() => f.TrySetCanceled(avbryt));
        return f.Task;
    }

    public void Frem(TimeSpan tid)
    {
        List<TaskCompletionSource> ferdige;
        lock (_laas)
        {
            _naa += tid;
            ferdige = _venter.Where(v => v.Tid <= _naa).Select(v => v.Ferdig).ToList();
            _venter.RemoveAll(v => v.Tid <= _naa);
        }
        foreach (var f in ferdige) f.TrySetResult();
    }
}

/// <summary>Et helt oppsett med eget lager på disken.</summary>
public sealed class Rigg : IDisposable
{
    public string Mappe { get; } = Path.Combine(Path.GetTempPath(), "budsjett-test-" + Guid.NewGuid().ToString("N"));
    public FalskSupabase Nett { get; } = new();
    public StyrtKlokke Klokke { get; } = new("2026-12-15 12:00");
    public JsonObject Maned { get; set; } = Data.Oversikt(Data.Kategori("a", fordelt: 100), Data.Kategori("b"));
    public List<JsonObject> Transaksjoner { get; } = new();
    public JsonObject Kategorier { get; set; } = Data.Kategorier();

    public Rigg()
    {
        Directory.CreateDirectory(Mappe);
        Nett.Svar["oversikt"] = b =>
        {
            var o = Maned.DeepClone().AsObject();
            o["maned"] = (string?)b["maned"];
            return o.ToJsonString();
        };
        Nett.Svar["kategorier"] = _ => Kategorier.ToJsonString();
        Nett.Svar["transaksjoner"] = b =>
        {
            var liste = Transaksjoner.Select(t => JsonSerializer.SerializeToElement(t)).ToList();
            // Som serveren: nyeste først
            var treff = Mellomlager.Utvalg(liste.Select(e => Transaksjon.Les(e)!), b).OrderByDescending(t => t.Dato, StringComparer.Ordinal)
                .Skip((int?)b["offset"] ?? 0).Take((int?)b["limit"] ?? 200);
            var rader = Transaksjoner.ToDictionary(t => (string)t["id"]!);
            return new JsonObject { ["transaksjoner"] = new JsonArray(treff.Select(t => rader[t.Id].DeepClone()).ToArray()) }.ToJsonString();
        };
    }

    public Innstillingsfil<Innstillinger> Innstillinger() => new(Path.Combine(Mappe, "innstillinger.json"));

    /// <summary>En ny app med det som ligger på disken. Forhåndshentingen er av, så loggen bare har det testen gjør.</summary>
    public Lager Start(bool forhandshent = false)
    {
        var i = Innstillinger();
        i.Verdi.Forhandshentet = forhandshent ? null : Klokke.Naa.AddYears(1);
        i.Lagre();
        return new Lager(Nett, Mappe, i, null, Klokke);
    }

    public async Task<Lager> StartOgLast()
    {
        var l = Start();
        await l.LastAsync();
        await Ro(l);
        Nett.Logg.Clear();
        return l;
    }

    public Mellomlager Mellomlager => new(Path.Combine(Mappe, "mellomlager"));
    public IReadOnlyList<Endring> KoPaDisk => new Ko(Path.Combine(Mappe, "budsjett-ko.json")).Les();

    public void UtenNett() => Nett.Feil = (_, _) => FalskSupabase.UtenNett();
    public void MedNett() => Nett.Feil = null;

    /// <summary>Lar alt som er satt i gang, bli ferdig.</summary>
    public static async Task Ro(Lager l)
    {
        for (var i = 0; i < 6; i++)
        {
            await Task.Delay(2);
            await l.Bakgrunn;
        }
    }

    /// <summary>Venter til noe har skjedd, uansett hvor treg disken er akkurat nå. Skjer det aldri, feiler sjekken etterpå.</summary>
    public static async Task Til(Func<bool> skjedd)
    {
        for (var i = 0; i < 500 && !skjedd(); i++) await Task.Delay(10);
    }

    /// <summary>Angre-tiden går ut.</summary>
    public async Task AngretidenUt(Lager l)
    {
        Klokke.Frem(TimeSpan.FromSeconds(7));
        await Ro(l);
    }

    public void Dispose()
    {
        try { Directory.Delete(Mappe, true); } catch (IOException) { }
    }
}

public static class Data
{
    public static JsonElement E(string json) => JsonDocument.Parse(json).RootElement.Clone();
    public static JsonElement E(JsonNode n) => E(n.ToJsonString());

    public static JsonObject Kategori(string id, decimal fordelt = 0, decimal brukt = 0, string? navn = null) => new()
    {
        ["id"] = id, ["navn"] = navn ?? "Kategori " + id, ["fordelt"] = fordelt, ["aktivitet"] = -brukt, ["tilgjengelig"] = fordelt - brukt,
    };

    public static JsonObject Oversikt(params JsonObject[] kategorier) => new()
    {
        ["maned"] = "2026-12-01", ["klar_til_fordeling"] = 1000, ["inntekt_maned"] = 0, ["ukategorisert"] = 0, ["ikke_godkjent"] = 0,
        ["grupper"] = new JsonArray(new JsonObject { ["id"] = "g", ["navn"] = "Variable kostnader", ["sortering"] = 1, ["kategorier"] = new JsonArray(kategorier) }),
        ["kontoer"] = new JsonArray(Konto("k1", "Brukskonto", 5000), Konto("k2", "Sparekonto", 20000, "sparekonto")),
    };

    public static JsonObject Konto(string id, string navn, decimal saldo, string type = "brukskonto", bool paBudsjett = true) =>
        new() { ["id"] = id, ["navn"] = navn, ["type"] = type, ["pa_budsjett"] = paBudsjett, ["saldo"] = saldo };

    public static JsonObject Kategorier() => new()
    {
        ["grupper"] = new JsonArray(new JsonObject { ["id"] = "g", ["navn"] = "Variable kostnader", ["sortering"] = 1, ["skjult"] = false }),
        ["kategorier"] = new JsonArray(Info("inn", "Inntekt", "inntekt"), Info("a", "Kategori a"), Info("b", "Kategori b")),
    };

    public static JsonObject Info(string id, string navn, string? spesial = null) =>
        new() { ["id"] = id, ["navn"] = navn, ["gruppe_id"] = "g", ["spesial"] = spesial, ["skjult"] = false, ["sortering"] = 3, ["notat"] = "husk" };

    public static JsonObject Trans(string id, decimal belop, string? kategori = null, string dato = "2026-12-05", bool godkjent = false, string kilde = "bank", string? motpart = "Butikken") => new()
    {
        ["id"] = id, ["konto_id"] = "k1", ["konto"] = "Brukskonto", ["dato"] = dato, ["belop"] = belop, ["motpart"] = motpart, ["tekst"] = "KJØP " + id,
        ["kategori_id"] = kategori, ["kategori"] = kategori == null ? null : "Kategori " + kategori, ["godkjent"] = godkjent, ["kilde"] = kilde, ["deler"] = new JsonArray(),
    };

    public static JsonObject Del(string? kategori, decimal belop) => new() { ["id"] = Guid.NewGuid().ToString(), ["kategori_id"] = kategori, ["belop"] = belop };
    public static Transaksjon T(JsonObject o) => Transaksjon.Les(E(o))!;
    public static Oversikt O(JsonObject o) => Core.Oversikt.Les(E(o))!;
    public static DateOnly D(string iso) => Dato.Les(iso)!.Value;
    public static string N(string s) => s.Replace(' ', '\u00a0').Replace('-', '\u2212');
}
