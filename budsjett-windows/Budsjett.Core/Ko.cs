using System.Security.Cryptography;
using System.Text.Json;
using System.Text.Json.Nodes;
using Felles.Core;

namespace Budsjett.Core;

/// <summary>En endring som venter på nett.</summary>
public sealed record Endring
{
    public string Id { get; init; } = Json.NyId();
    public required string Handling { get; init; }
    public required JsonObject Body { get; init; }
    /// <summary>Måneden endringen gjelder (yyyy-MM-dd), eller null når den ikke gjelder én måned.</summary>
    public string? Maned { get; init; }
    /// <summary>Antall mislykkede forsøk ved feil på serveren.</summary>
    public int Forsok { get; init; }
    /// <summary>
    /// «sett_kategori»: kategorien hver transaksjon hadde før endringen («» = trengte kategori, «-» = overføring eller
    /// startsaldo uten kategori). Trengs for å regne endringen på nytt oppå tallene ved ny lasting, for da har lageret på
    /// PC-en alt den nye kategorien.
    /// </summary>
    public IReadOnlyDictionary<string, string>? Gamle { get; init; }
    /// <summary>E-posten til den som gjorde endringen. Den sendes aldri på en annen konto.</summary>
    public string? Konto { get; init; }
    /// <summary>Rekkefølgen endringene ble gjort i, i denne økta. Lest fra disken er den 0: de er alltid eldst.</summary>
    internal long Nr { get; init; }
    /// <summary>Hvor mange som går ut av «Til gjennomgang» med endringen, talt da den ble lagt i køen.</summary>
    public int? Fjernes { get; init; }

    internal IReadOnlySet<string> Ider => Body["ids"] is JsonArray a
        ? a.Select(n => n?.GetValueKind() == JsonValueKind.String ? (string?)n : null).OfType<string>().ToHashSet() : new HashSet<string>();

    // ---- Hva endringen rører ----

    private const string Hele = "|*";
    private IReadOnlyList<string>? _berorer;

    /// <summary>Det endringen skriver til: beløpet i en kategori og måned, eller raden. To endringer av det samme må gå i rekkefølge.</summary>
    internal IReadOnlyList<string> Berorer => _berorer ??= Finn();
    private IReadOnlyList<string> Finn()
    {
        string? T(string navn) => Body[navn] is JsonValue v && v.GetValueKind() == JsonValueKind.String ? (string?)v : null;
        string I(string? id) => "m:" + (Maned ?? "") + "|" + id;
        return Handling switch
        {
            "fordel" => new[] { I(T("kategori_id")) },
            "fordel_flere" => Body["belop"] is JsonObject b ? b.Select(p => I(p.Key)).ToList() : Array.Empty<string>(),
            "flytt" => new[] { T("fra_kategori_id"), T("til_kategori_id") }.OfType<string>().Select(I).ToList(),
            "auto_fordel" or "fordel_smart" or "fordel_ki" => new[] { "m:" + (Maned ?? "") + Hele },
            "prognose_sett" => new[] { "p:" + (Maned ?? "") + "|" + T("kategori_id") },
            _ => new[] { T("id"), T("ny_id") }.Concat(Ider).OfType<string>().Select(id => "r:" + id).ToList(),
        };
    }

    internal bool Kolliderer(Endring annen) => Berorer.Any(a => annen.Berorer.Any(b => Likt(a, b)));
    internal static bool Likt(string a, string b) => a == b
        || (a.EndsWith(Hele, StringComparison.Ordinal) && b.StartsWith(a[..^1], StringComparison.Ordinal))
        || (b.EndsWith(Hele, StringComparison.Ordinal) && a.StartsWith(b[..^1], StringComparison.Ordinal));
}

/// <summary>
/// Køen med endringer uten nett. Fordeling, flytting, kategorisering og godkjenning regnes ut her med en gang, så budsjettet
/// på skjermen stemmer. Når nettet er tilbake, sendes køen i rekkefølge, og tallene hentes fra databasen, som regner nøyaktig.
/// </summary>
public sealed class Ko
{
    private readonly string _fil;
    private readonly IFilvern _vern;

    public Ko(string fil, IFilvern? vern = null)
    {
        _fil = fil;
        _vern = vern ?? new UtenVern();
    }

    public IReadOnlyList<Endring> Les() => Les("ko");

    /// <summary>Det som var sendt uten svar da appen ble lukket, og som ikke tåler å sendes igjen.</summary>
    public IReadOnlyList<Endring> LesUsikre() => Les("usikre");

    private IReadOnlyList<Endring> Les(string felt)
    {
        for (var forsok = 0; ; forsok++)
        {
            try
            {
                if (!File.Exists(_fil)) return Array.Empty<Endring>();
                using var dok = JsonDocument.Parse(_vern.Apne(File.ReadAllText(_fil)));
                return dok.RootElement.Liste(felt, LesEndring);
            }
            catch (IOException) when (forsok < 5) { Thread.Sleep(50); }   // låst et øyeblikk av for eksempel virusskanneren
            catch (Exception e) when (e is JsonException or IOException or UnauthorizedAccessException or CryptographicException or FormatException)
            {
                // Endringene kan ikke leses nå. Fila settes til side, så den ikke skrives over og er borte for godt.
                try { File.Move(_fil, _fil + ".uleselig", overwrite: true); } catch (Exception f) when (f is IOException or UnauthorizedAccessException) { }
                return Array.Empty<Endring>();
            }
        }
    }

    /// <summary>Gir false når køen ikke kunne lagres. Endringen gjelder da bare til appen lukkes.</summary>
    public bool Skriv(IReadOnlyList<Endring> ko, IReadOnlyList<Endring>? usikre = null)
    {
        usikre ??= Array.Empty<Endring>();
        try
        {
            if (ko.Count == 0 && usikre.Count == 0) { File.Delete(_fil); return true; }
            static JsonArray Rader(IReadOnlyList<Endring> liste) => new(liste.Select(e => (JsonNode?)new JsonObject
            {
                ["id"] = e.Id, ["handling"] = e.Handling, ["body"] = e.Body.DeepClone(), ["maned"] = e.Maned, ["forsok"] = e.Forsok,
                ["gamle"] = e.Gamle == null ? null : new JsonObject(e.Gamle.Select(p => KeyValuePair.Create(p.Key, (JsonNode?)p.Value))),
                ["fjernes"] = e.Fjernes, ["konto"] = e.Konto,
            }).ToArray());
            Atomisk.Skriv(_fil, _vern.Lukk(new JsonObject { ["ko"] = Rader(ko), ["usikre"] = Rader(usikre) }.ToJsonString(Json.Valg)));
            return true;
        }
        catch (DirectoryNotFoundException) { return ko.Count == 0 && usikre.Count == 0; }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or CryptographicException) { return false; }
    }

    private static Endring? LesEndring(JsonElement e) =>
        e.Tekst("handling") is not { } handling || e.Felt("body") is not { ValueKind: JsonValueKind.Object } body ? null : new()
        {
            Id = e.Tekst("id") ?? Json.NyId(), Handling = handling, Body = JsonNode.Parse(body.GetRawText())!.AsObject(), Maned = e.Tekst("maned"),
            Forsok = e.Heltall("forsok") ?? 0, Fjernes = e.Heltall("fjernes"), Konto = e.Tekst("konto"),
            Gamle = e.Felt("gamle") is { ValueKind: JsonValueKind.Object } g ? g.EnumerateObject().ToDictionary(p => p.Name, p => p.Value.ToString()) : null,
        };

    // ---- Regnestykkene ----

    private static long? Ore(JsonNode? n) =>
        n is JsonValue v && v.GetValueKind() == JsonValueKind.Number && decimal.TryParse(v.ToJsonString(), System.Globalization.NumberStyles.Float,
            System.Globalization.CultureInfo.InvariantCulture, out var kr) ? Penger.FraKroner(kr) : null;

    /// <summary>Virkningen av endringen på oversikten, slik databasen ville regnet den. <paramref name="alle"/> er de lagrede transaksjonene.</summary>
    public static Oversikt Anvend(Endring e, Oversikt o, IReadOnlyList<Transaksjon> alle)
    {
        var b = e.Body;
        var klar = o.KlarTilFordeling;
        var endret = new Dictionary<string, BudsjettKategori>();
        BudsjettKategori? Finn(string? id) => id == null ? null : endret.TryGetValue(id, out var k) ? k : o.Kategori(id);
        void Sett(string? id, Func<BudsjettKategori, BudsjettKategori> f) { if (Finn(id) is { } k) endret[k.Id] = f(k); }

        var maned = e.Maned ?? (string?)b["maned"];
        var gjelder = maned == null || (maned.Length >= 7 && maned[..7] == Dato.Iso(o.Maned)[..7]);
        void Fordel(string? id, long? belop)
        {
            if (belop is not { } ny || Finn(id) is not { } k) return;
            var delta = ny - k.Fordelt;
            endret[k.Id] = k with { Fordelt = ny, Tilgjengelig = k.Tilgjengelig + delta };
            klar -= delta;
        }

        switch (e.Handling)
        {
            case "fordel" when gjelder:
                Fordel((string?)b["kategori_id"], Ore(b["belop"]));
                break;
            case "fordel_flere" when gjelder && b["belop"] is JsonObject liste:
                foreach (var (id, belop) in liste) Fordel(id, Ore(belop));
                break;
            case "flytt" when gjelder && Ore(b["belop"]) is { } belop:
            {
                string? fra = (string?)b["fra_kategori_id"], til = (string?)b["til_kategori_id"];
                if (fra == null) klar -= belop; else Sett(fra, k => k with { Fordelt = k.Fordelt - belop, Tilgjengelig = k.Tilgjengelig - belop });
                if (til == null) klar += belop; else Sett(til, k => k with { Fordelt = k.Fordelt + belop, Tilgjengelig = k.Tilgjengelig + belop });
                break;
            }
            case "sett_kategori":
            {
                o = TrekkFraGjennomgang(e, o, alle);
                var ny = (string?)b["kategori_id"];
                var ider = e.Ider;
                var prefiks = Dato.Iso(o.Maned)[..7];
                // En delt transaksjon beholder delingen på serveren
                foreach (var t in alle.Where(t => ider.Contains(t.Id) && t.Dato.StartsWith(prefiks, StringComparison.Ordinal) && !t.ErDelt))
                {
                    var gammel = e.Gamle?.GetValueOrDefault(t.Id) ?? ForEndring(t);
                    if (gammel == IkkeTrengte) { }
                    else if (gammel.Length > 0) Sett(gammel, k => k with { Aktivitet = k.Aktivitet - t.Belop, Tilgjengelig = k.Tilgjengelig - t.Belop });
                    else o = o with { Ukategorisert = Math.Max(0, (o.Ukategorisert ?? 0) - 1) };
                    if (ny != null) Sett(ny, k => k with { Aktivitet = k.Aktivitet + t.Belop, Tilgjengelig = k.Tilgjengelig + t.Belop });
                }
                break;
            }
            case "godkjenn":
                o = TrekkFraGjennomgang(e, o with { IkkeGodkjent = Math.Max(0, (o.IkkeGodkjent ?? 0) - e.Ider.Count) }, alle);
                break;
        }
        if (klar == o.KlarTilFordeling && endret.Count == 0) return o;
        return o with
        {
            KlarTilFordeling = klar,
            Grupper = o.Grupper.Select(g => g.Kategorier.Any(k => endret.ContainsKey(k.Id))
                ? g with { Kategorier = g.Kategorier.Select(k => endret.GetValueOrDefault(k.Id, k)).ToList() } : g).ToList(),
        };
    }

    private const string IkkeTrengte = "-";

    /// <summary>Verdien som huskes i <see cref="Endring.Gamle"/>.</summary>
    internal static string ForEndring(Transaksjon t) => t.KategoriId ?? (t.TrengerKategori ? "" : IkkeTrengte);

    private static Oversikt TrekkFraGjennomgang(Endring e, Oversikt o, IReadOnlyList<Transaksjon> alle) =>
        o.TilGjennomgangTall is { } n ? o with { TilGjennomgangTall = Math.Max(0, n - (e.Fjernes ?? AntallFjernes(e, alle))) } : o;

    /// <summary>
    /// Hvor mange rader endringen tar ut av «Til gjennomgang», ut fra radene slik de er før den. «Sett kategori» og så
    /// «godkjenn» for de samme radene skal bare trekke fra én gang.
    /// </summary>
    public static int AntallFjernes(Endring e, IReadOnlyList<Transaksjon> alle)
    {
        var ider = e.Ider;
        var rader = alle.Where(t => ider.Contains(t.Id));
        return e.Handling switch
        {
            // Serveren godkjenner dem samtidig
            "sett_kategori" => rader.Count(t => (!t.Godkjent || t.TrengerKategori) && !AnvendPaRad(e, t).TrengerKategori),
            // En uten kategori blir stående; en rad som ikke er lagret på PC-en, regnes med
            "godkjenn" => ider.Count - rader.Count(t => t.Godkjent || t.TrengerKategori),
            _ => 0,
        };
    }

    /// <summary>Raden slik den blir etter kategorisering, godkjenning eller sletting i køen. Andre endringer lar den stå.</summary>
    internal static Transaksjon AnvendPaRad(Endring e, Transaksjon t)
    {
        if (e.Handling is not ("sett_kategori" or "godkjenn") || !e.Ider.Contains(t.Id)) return t;
        if (e.Handling == "godkjenn" || t.ErDelt) return t with { Godkjent = true };
        // Navnet slås opp av den som viser raden
        return t with { Godkjent = true, KategoriId = (string?)e.Body["kategori_id"], Kategori = null, OverforingKontoId = null, OverforingKonto = null };
    }

    /// <summary>
    /// Transaksjonen slik den ble skrevet, lagt på lista. En ny får <see cref="Transaksjon.IkkeSendt"/>, så den kan ses og
    /// ikke føres en gang til. En endret beholder det skjemaet ikke har.
    /// </summary>
    private static IReadOnlyList<Transaksjon> MedLagret(Endring e, IReadOnlyList<Transaksjon> liste)
    {
        var id = (string?)e.Body["id"];
        var ny = id == null ? (string?)e.Body["ny_id"] : null;
        var b = e.Body.DeepClone().AsObject();
        b["id"] = id ?? ny;
        if (Transaksjon.Les(JsonSerializer.SerializeToElement(b)) is not { } t) return liste;
        t = t with { Godkjent = true, Kilde = "manuell", IkkeSendt = true };
        var i = liste.ToList().FindIndex(x => x.Id == t.Id);
        if (i < 0) return ny == null ? liste : liste.Append(t).OrderByDescending(x => x.Dato, StringComparer.Ordinal).ToList();
        var g = liste[i];
        // Bankens egne tall kan ikke endres
        if (g.FraBank) t = t with { KontoId = g.KontoId, Dato = g.Dato, Belop = g.Belop };
        t = t with
        {
            Kilde = g.Kilde, IkkeSendt = g.IkkeSendt, Avstemt = g.Avstemt, Detalj = g.Detalj, VenterFaktura = g.VenterFaktura,
            Konto = t.KontoId == g.KontoId ? g.Konto : null, Kategori = t.KategoriId == g.KategoriId ? g.Kategori : null,
            OverforingKonto = t.OverforingKontoId == g.OverforingKontoId ? g.OverforingKonto : null,
        };
        return liste.Select(x => x.Id == t.Id ? t : x).ToList();
    }

    /// <summary>Lista med endringene i køen lagt på.</summary>
    internal static IReadOnlyList<Transaksjon> AnvendPaRader(IEnumerable<Endring> ko, IReadOnlyList<Transaksjon> liste)
    {
        foreach (var e in ko)
        {
            if (e.Handling is "sett_kategori" or "godkjenn") liste = liste.Select(t => AnvendPaRad(e, t)).ToList();
            else if (e.Handling == "transaksjon_slett" && (string?)e.Body["id"] is { } id) liste = liste.Where(t => t.Id != id).ToList();
            else if (e.Handling == "transaksjon_lagre") liste = MedLagret(e, liste);
        }
        return liste;
    }
}
