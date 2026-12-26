using System.Globalization;
using System.Net;
using System.Net.Http;

namespace Almanakk.Core;

/// <summary>Været en dag. Symbol er Yrs egen kode, for eksempel «partlycloudy_day».</summary>
public sealed record Dagsvaer(string Symbol, double Hoey, double Lav)
{
    private static string Grader(double t)
    {
        int n = (int)Math.Round(t, MidpointRounding.AwayFromZero);
        return (n < 0 ? "–" : "") + Math.Abs(n) + "°";
    }
    /// <summary>«5° / 1°».</summary>
    public string Temperatur => $"{Grader(Hoey)} / {Grader(Lav)}";
    /// <summary>«5°, regnbyger».</summary>
    public string Tekst => Grader(Hoey) + ", " + Ord;

    public string Ord
    {
        get
        {
            bool natt = Symbol.EndsWith("_night");
            bool Har(string s) => Symbol.Contains(s, StringComparison.Ordinal);
            if (Har("thunder")) return "torden";
            if (Har("snow")) return "snø";
            if (Har("sleet")) return "sludd";
            if (Har("heavyrain")) return "mye regn";
            if (Har("rainshowers")) return "regnbyger";
            if (Har("lightrain")) return "lett regn";
            if (Har("rain")) return "regn";
            if (Har("fog")) return "tåke";
            if (Symbol.StartsWith("cloudy")) return "skyet";
            if (Symbol.StartsWith("partlycloudy")) return "delvis skyet";
            return Symbol.StartsWith("fair") || Symbol.StartsWith("clearsky") ? natt ? "klart" : "sol" : "skyet";
        }
    }
}

/// <summary>Posisjonen til PC-en. Skallet gir den (Windows spør om lov), eller null.</summary>
public interface IPosisjon
{
    Task<(double Bredde, double Lengde)?> HentAsync(CancellationToken avbryt = default);
}

/// <summary>Været fra Yr og stedsøk hos Kartverket. Ingen nøkler trengs.</summary>
public sealed class Vaertjeneste(HttpMessageHandler? handler = null, Func<DateTimeOffset>? klokke = null)
{
    // MET krever at appen sier hvem den er
    private const string Agent = "Almanakk/1.0 (privat kalenderapp; kontakt via github.com/torsparhell)";
    private readonly HttpClient _http = new(handler ?? new HttpClientHandler(), handler == null) { Timeout = TimeSpan.FromSeconds(20) };
    private readonly Func<DateTimeOffset> _naa = klokke ?? (() => DateTimeOffset.Now);
    private readonly Dictionary<string, (string Svar, DateTimeOffset Ut, DateTimeOffset? Endret)> _lager = [];

    /// <summary>Kaster HttpRequestException når Yr ikke svarer.</summary>
    public async Task<IReadOnlyDictionary<DateTime, Dagsvaer>> VarselAsync(double bredde, double lengde, CancellationToken avbryt = default)
    {
        string url = FormattableString.Invariant($"https://api.met.no/weatherapi/locationforecast/2.0/compact?lat={bredde:0.0000}&lon={lengde:0.0000}");
        bool har;
        (string Svar, DateTimeOffset Ut, DateTimeOffset? Endret) rad;
        lock (_lager) har = _lager.TryGetValue(url, out rad);
        if (har && rad.Ut > _naa()) return Tolk(rad.Svar);
        using var r = new HttpRequestMessage(HttpMethod.Get, url);
        r.Headers.TryAddWithoutValidation("User-Agent", Agent);
        if (har) r.Headers.IfModifiedSince = rad.Endret;
        using var svar = await _http.SendAsync(r, avbryt).ConfigureAwait(false);
        var ut = svar.Content.Headers.Expires ?? _naa().AddMinutes(30);
        if (svar.StatusCode == HttpStatusCode.NotModified && har) rad = rad with { Ut = ut };
        else
        {
            svar.EnsureSuccessStatusCode();
            rad = (await svar.Content.ReadAsStringAsync(avbryt).ConfigureAwait(false), ut, svar.Content.Headers.LastModified);
        }
        lock (_lager) _lager[url] = rad;
        return Tolk(rad.Svar);
    }

    internal static Dictionary<DateTime, Dagsvaer> Tolk(string json)
    {
        var temperaturer = new Dictionary<DateTime, List<double>>();
        var symboler = new Dictionary<DateTime, (double Avstand, string Symbol)>();
        foreach (var e in Js.Les(json).Felt("properties").Rader("timeseries"))
        {
            if (e.Tid("time") is not { } tid) continue;
            var dag = Tid.Lokal(tid).Date;
            var data = e.Felt("data");
            if (data.Felt("instant").Felt("details").Tall("air_temperature") is { } t)
            {
                if (!temperaturer.TryGetValue(dag, out var l)) temperaturer[dag] = l = [];
                l.Add(t);
            }
            if ((data.Felt("next_6_hours").Felt("summary").Str("symbol_code") ?? data.Felt("next_1_hours").Felt("summary").Str("symbol_code")) is { } s)
            {
                // Perioden nærmest midt på dagen gir symbolet
                double avstand = Math.Abs((tid.AddHours(3) - Tid.Kl(tid, 12)).TotalSeconds);
                if (!symboler.TryGetValue(dag, out var gammel) || avstand < gammel.Avstand) symboler[dag] = (avstand, s);
            }
        }
        return temperaturer.Where(p => symboler.ContainsKey(p.Key)).ToDictionary(p => p.Key, p => new Dagsvaer(symboler[p.Key].Symbol, p.Value.Max(), p.Value.Min()));
    }

    /// <summary>Steder i Norge som passer til teksten, uten dubletter.</summary>
    public async Task<IReadOnlyList<Vaersted>> SokAsync(string tekst, CancellationToken avbryt = default)
    {
        if (tekst.Trim().Length < 2) return [];
        string svar = await _http.GetStringAsync("https://ws.geonorge.no/stedsnavn/v1/navn?utkoordsys=4258&treffPerSide=10&sok=" + Uri.EscapeDataString(tekst.Trim()), avbryt).ConfigureAwait(false);
        return Js.Les(svar).Rader("navn").Select(n =>
        {
            var punkt = n.Felt("representasjonspunkt");
            if (n.Str("skrivemåte") is not { } navn || punkt.Tall("nord") is not { } nord || punkt.Tall("øst") is not { } oest) return null;
            string? kommune = n.Rader("kommuner").FirstOrDefault().Str("kommunenavn");
            return new Vaersted(kommune == null || kommune == navn ? navn : navn + ", " + kommune, nord, oest);
        }).OfType<Vaersted>().DistinctBy(v => v.Navn).ToList();
    }

    /// <summary>Kommunen på dette punktet, eller null.</summary>
    public async Task<string?> StedsnavnAsync(double bredde, double lengde, CancellationToken avbryt = default)
    {
        try
        {
            string svar = await _http.GetStringAsync(FormattableString.Invariant($"https://ws.geonorge.no/kommuneinfo/v1/punkt?nord={bredde:0.00}&ost={lengde:0.00}&koordsys=4258"), avbryt).ConfigureAwait(false);
            return Js.Les(svar).Str("kommunenavn");
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException && !avbryt.IsCancellationRequested) { return null; }
    }
}

/// <summary>Været slik kalenderen viser det.</summary>
public sealed class Vaer(Innstillingslager inn, Vaertjeneste tjeneste, IPosisjon? posisjon = null, Func<DateTimeOffset>? klokke = null)
{
    private readonly Func<DateTimeOffset> _naa = klokke ?? (() => DateTimeOffset.Now);
    private IReadOnlyDictionary<DateTime, Dagsvaer> _dager = new Dictionary<DateTime, Dagsvaer>();
    private DateTimeOffset _sist;
    private (double B, double L)? _punkt;

    public event Action? Endret;
    public string? Sted { get; private set; }
    /// <summary>Vises i innstillingene, ikke som banner.</summary>
    public string? Feil { get; private set; }

    public Dagsvaer? Paa(DateTimeOffset dag) => inn.Verdi.VisVaer ? _dager.GetValueOrDefault(Tid.Lokal(dag).Date) : null;

    public async Task OppdaterAsync(bool alltid = false)
    {
        if (!inn.Verdi.VisVaer) return;
        (double B, double L) p;
        if (inn.Verdi.Vaersted is { } valgt) (Sted, p) = (valgt.Navn, (valgt.Bredde, valgt.Lengde));
        else if (posisjon != null && await posisjon.HentAsync() is { } her)
        {
            p = her;
            if (Sted == null || _punkt is not { } q || Langt(p, q)) Sted = await tjeneste.StedsnavnAsync(p.B, p.L);
        }
        else
        {
            Feil = "Gi Almanakk tilgang til posisjon, eller velg et sted under Innstillinger → Generelt.";
            Endret?.Invoke();
            return;
        }
        if (!alltid && _punkt is { } sist && !Langt(p, sist) && _naa() - _sist < TimeSpan.FromHours(1)) return;
        try
        {
            _dager = await tjeneste.VarselAsync(p.B, p.L);
            (_sist, _punkt, Feil) = (_naa(), p, null);
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException) { Feil = "Fikk ikke hentet været fra Yr."; }
        Endret?.Invoke();
    }

    private static bool Langt((double B, double L) a, (double B, double L) b) => Math.Abs(a.B - b.B) >= 0.01 || Math.Abs(a.L - b.L) >= 0.01;
}
