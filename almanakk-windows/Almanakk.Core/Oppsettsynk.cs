using System.Net.Http;
using System.Text.Json.Nodes;
using Felles.Core;

namespace Almanakk.Core;

/// <summary>
/// Kalendersett, standardkalender, skjulte kalendere, vær, varsler og bursdager er like på iPhone, Mac og Windows (tabellen
/// almanakk_oppsett). Kalenderne lagres som «e-post|kalender-id», så de kjennes igjen selv om kontoene har ulik id på enhetene.
/// </summary>
public sealed class Oppsettsynk
{
    private static readonly Dictionary<string, string> Oppslag = new() { ["Prefer"] = "resolution=merge-duplicates,return=representation" };

    private readonly ISupabase _server;
    private readonly Innstillingslager _inn;
    private readonly Kalenderlager _lager;
    private readonly Func<DateTimeOffset> _naa;
    private readonly Func<TimeSpan, CancellationToken, Task> _vent;
    private readonly Action<string, string, Exception?>? _logg;
    private JsonObject? _fraServer;
    private CancellationTokenSource? _snart;
    private string _kontoer = "";
    private bool _senderAvviste;

    public Oppsettsynk(ISupabase server, Innstillingslager inn, Kalenderlager lager, Func<DateTimeOffset>? klokke = null,
        Func<TimeSpan, CancellationToken, Task>? vent = null, Action<string, string, Exception?>? logg = null)
    {
        (_server, _inn, _lager, _logg) = (server, inn, lager, logg);
        _naa = klokke ?? (() => DateTimeOffset.Now);
        _vent = vent ?? Task.Delay;
        _inn.Endret += synkes => { if (synkes) Planlegg(); };
        _lager.VedTpoKlar = () => Siste = SendAvvisteAsync();
    }

    public event Action? Endret;
    public bool Jobber { get; private set; }
    /// <summary>Vises ved «Synk nå», ikke som banner.</summary>
    public string? Feil { get; private set; }
    public DateTimeOffset? SistSynket => _inn.Verdi.LokaltSendt == default ? null : _inn.Verdi.LokaltSendt;
    internal Task Siste { get; private set; } = Task.CompletedTask;

    // ---- Nøklene ----

    /// <summary>«konto|kalender» her til «e-post|kalender» på serveren. Null når kontoen er ukjent.</summary>
    public string? TilServer(string nokkel)
    {
        int i = nokkel.IndexOf('|');
        return i > 0 && Guid.TryParse(nokkel[..i], out var id) && _lager.Konto(id) is { } k ? k.Epost.ToLowerInvariant() + nokkel[i..] : null;
    }

    public string? FraServer(string nokkel)
    {
        int i = nokkel.IndexOf('|');
        return i > 0 && _lager.Kontoer.FirstOrDefault(k => string.Equals(k.Epost, nokkel[..i], StringComparison.OrdinalIgnoreCase)) is { } k ? Kalender.Nokkel(k.Id, nokkel[(i + 1)..]) : null;
    }

    private static List<string> Tekster(JsonNode? n, string navn) => n.Rader(navn).Select(x => x is JsonValue v && v.TryGetValue(out string? s) ? s : null).OfType<string>().ToList();
    /// <summary>Kalendere fra kontoer denne PC-en ikke har. De beholdes, ellers forsvant de fra settene på telefonen.</summary>
    private IEnumerable<string> Fremmede(JsonNode? n, string navn) => Tekster(n, navn).Where(k => FraServer(k) == null);
    private static JsonArray Liste(IEnumerable<string> l) => new(l.Distinct().Select(x => (JsonNode?)x).ToArray());

    internal JsonObject LagOppsett()
    {
        var v = _inn.Verdi;
        var ut = _fraServer?.DeepClone().AsObject() ?? [];   // felt denne utgaven ikke kjenner, følger med tilbake
        var gamle = _fraServer.Rader("sett").Where(s => s.Str("id") != null).DistinctBy(s => s.Str("id")!.ToLowerInvariant()).ToDictionary(s => s.Str("id")!.ToLowerInvariant());
        ut["sett"] = new JsonArray(v.Sett.Select(s =>
        {
            var gammelt = gamle.GetValueOrDefault(s.Id.ToString("D"));
            var o = gammelt?.DeepClone().AsObject() ?? [];
            o["id"] = s.Id.ToString("D").ToUpperInvariant();
            o["navn"] = s.Navn;
            o["kalendere"] = Liste(s.Kalendere.Select(TilServer).OfType<string>().Concat(Fremmede(gammelt, "kalendere")));
            if (s.Ikon != null) o["ikon"] = s.Ikon; else o.Remove("ikon");
            return (JsonNode?)o;
        }).ToArray());
        string? standard = v.Standardkalender is { } st ? TilServer(st) : null;
        standard ??= _fraServer.Str("standardkalender") is { } fs && FraServer(fs) == null ? fs : null;
        if (standard != null) ut["standardkalender"] = standard; else ut.Remove("standardkalender");
        ut["skjulte"] = Liste(v.SkjulteKalendere.Select(TilServer).OfType<string>().Concat(Fremmede(_fraServer, "skjulte")).Order(StringComparer.Ordinal));
        ut["visVær"] = v.VisVaer;
        if (v.Vaersted is { } sted) ut["værsted"] = new JsonObject { ["name"] = sted.Navn, ["latitude"] = sted.Bredde, ["longitude"] = sted.Lengde };
        else ut.Remove("værsted");
        ut["varsler"] = v.Varsler;
        ut["varselMinutter"] = v.VarselMinutter;
        ut["skjulBursdager"] = v.SkjulBursdager;
        ut["skjulteHendelser"] = Liste(v.SkjulteHendelser.Order(StringComparer.Ordinal));
        return ut;
    }

    /// <summary>Tar i bruk oppsettet fra serveren. Et felt som mangler, lar det lokale stå.</summary>
    private void Bruk(JsonObject o) => _inn.Endre(v =>
    {
        if (o.Felt("sett") is JsonArray sett)
        {
            v.Sett = sett.Select(s => Guid.TryParse(s.Str("id"), out var id)
                ? new Kalendersett { Id = id, Navn = s.Str("navn") ?? "", Ikon = s.Str("ikon"), Kalendere = Tekster(s, "kalendere").Select(FraServer).OfType<string>().TilListe() } : null)
                .OfType<Kalendersett>().DistinctBy(s => s.Id).ToList();
            if (v.AktivtSett is { } a && v.Sett.All(s => s.Id != a)) v.AktivtSett = null;
        }
        if (o.Str("standardkalender") is { } std && FraServer(std) is { } lokal) v.Standardkalender = lokal;
        if (o.Felt("skjulte") is JsonArray) v.SkjulteKalendere = Tekster(o, "skjulte").Select(FraServer).OfType<string>().ToHashSet();
        if (o.Bool("visVær") is { } vis) v.VisVaer = vis;
        var sted = o.Felt("værsted");
        v.Vaersted = sted.Str("name") is { } navn && sted.Tall("latitude") is { } b && sted.Tall("longitude") is { } l ? new(navn, b, l) : null;
        if (o.Bool("varsler") is { } varsler) v.Varsler = varsler;
        if (o.Heltall("varselMinutter") is { } min) v.VarselMinutter = min;
        if (o.Bool("skjulBursdager") is { } burs) v.SkjulBursdager = burs;
        if (o.Felt("skjulteHendelser") is JsonArray) v.SkjulteHendelser = Tekster(o, "skjulteHendelser").ToHashSet();
    }, synkes: false);

    // ---- Synk ----

    private void Planlegg()
    {
        if (!_server.ErInnlogget) return;
        _snart?.Cancel();
        var ct = (_snart = new()).Token;
        Siste = Snart();
        async Task Snart()
        {
            try
            {
                await _vent(TimeSpan.FromSeconds(2), ct);
                while (Jobber) await _vent(TimeSpan.FromSeconds(1), ct);
                ct.ThrowIfCancellationRequested();
                await SynkAsync();
            }
            catch (OperationCanceledException) { }
        }
    }

    /// <summary>
    /// Henter og sender. Uten kontoliste gjøres ingenting: da ville alle kalenderne sett ukjente ut, og settene blitt tomme her.
    /// </summary>
    public async Task SynkAsync()
    {
        if (!_server.ErInnlogget || Jobber || _lager.Kontoer.Count == 0) return;
        Jobber = true;
        Endret?.Invoke();
        try
        {
            var rad = Js.Les(await _server.SendAsync(HttpMethod.Get, "rest/v1/almanakk_oppsett?select=data,oppdatert&id=eq.tor")).Rader().FirstOrDefault();
            var data = rad.Felt("data") as JsonObject;
            var oppdatert = rad.Tid("oppdatert") ?? DateTimeOffset.MinValue;
            _fraServer = data?.DeepClone().AsObject();
            string kontoer = Kontonavn();
            bool nyeKontoer = kontoer != _kontoer;
            var v = _inn.Verdi;
            // Nye kontoer: kalenderne deres i settene var ukjente sist, så oppsettet leses på nytt
            if (data != null && v.Endret <= v.LokaltSendt && (oppdatert > v.ServerSist || nyeKontoer))
            {
                Bruk(data);
                Merk(oppdatert);
            }
            else if (data == null || v.Endret > v.LokaltSendt)
            {
                var stempel = v.Endret;
                var svar = Js.Les(await _server.SendAsync(HttpMethod.Post, "rest/v1/almanakk_oppsett?on_conflict=id", new JsonObject
                {
                    ["id"] = "tor", ["data"] = LagOppsett(), ["enhet"] = "Windows",
                    ["oppdatert"] = _naa().UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", System.Globalization.CultureInfo.InvariantCulture),
                }.ToJsonString(Js.Valg), Oppslag)).Rader().FirstOrDefault();
                _fraServer = (svar.Felt("data") as JsonObject)?.DeepClone().AsObject() ?? _fraServer;
                Merk(svar.Tid("oppdatert") ?? v.ServerSist, stempel);
            }
            else Merk(v.ServerSist);
            _kontoer = kontoer;
            Feil = null;
        }
        catch (SupabaseFeil f)
        {
            Feil = f.UtenNett ? f.Message : f.Status is 401 or 403 ? "Innloggingen for synk har gått ut. Logg inn på nytt for å synke."
                : $"Synken feilet (feilkode {f.Status}). Den prøves igjen neste gang du endrer noe eller åpner appen.";
        }
        finally
        {
            Jobber = false;
            Endret?.Invoke();
        }
        await SendAvvisteAsync();
    }

    private string Kontonavn() => string.Join(",", _lager.Kontoer.Select(k => k.Epost.ToLowerInvariant()).Order(StringComparer.Ordinal));

    /// <param name="stempel">Endringen som ble sendt. Er noe endret etterpå, gjelder det fortsatt som usendt.</param>
    private void Merk(DateTimeOffset server, DateTimeOffset? stempel = null) => _inn.Endre(v =>
    {
        v.ServerSist = server;
        v.LokaltSendt = stempel is { } s && v.Endret > s ? s : Tid.Maks(_naa(), v.Endret);
    }, synkes: false);

    /// <summary>Etter utlogging vinner serveren neste gang.</summary>
    public void Nullstill()
    {
        _snart?.Cancel();
        (_fraServer, _kontoer, Feil) = (null, "", null);
        _inn.Endre(v => (v.Endret, v.ServerSist, v.LokaltSendt) = (default, default, default), synkes: false);
    }

    // ---- Avviste endringer i TPO ----

    /// <summary>Serveren lager gjøremålet om e-post til Tjenestekontoret. De ligger i køen på disken til det er gjort.</summary>
    public async Task SendAvvisteAsync()
    {
        if (_senderAvviste || !_server.ErInnlogget) return;
        _senderAvviste = true;
        try
        {
            while (_lager.TpoKlare.FirstOrDefault() is { } post)
            {
                await _server.SendAsync(HttpMethod.Post, "rest/v1/rpc/almanakk_tpo_avvist", new JsonObject { ["p_tekst"] = post.Tekst }.ToJsonString(Js.Valg));
                _lager.TpoSendt(post.Id);
            }
        }
        catch (SupabaseFeil f) { _logg?.Invoke("tpo-avvist", "Gjøremålet for avvist vakt ble ikke lagret", f); }
        finally { _senderAvviste = false; }
    }
}
