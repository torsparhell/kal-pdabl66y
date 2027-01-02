using System.Net.Http;
using System.Net.Sockets;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using Felles.Core;

namespace Budsjett.Core;

public enum Feiltype
{
    /// <summary>Uten nett, brudd eller tidsavbrudd.</summary>
    Nett,
    IkkeInnlogget,
    /// <summary>Serveren svarte med en feil.</summary>
    Server,
    /// <summary>Svaret kunne ikke leses.</summary>
    Format,
}

/// <summary>En feil fra budsjett-tjenesten, med norsk melding og kode til feilbanneret.</summary>
public sealed partial class BudsjettFeil : Exception
{
    private BudsjettFeil(Feiltype type, string melding, string kode, int? status, bool sikkertIkkeSendt, Exception? indre) : base(melding, indre)
    {
        Type = type;
        Kode = kode;
        Status = status;
        SikkertIkkeSendt = sikkertIkkeSendt;
    }

    public Feiltype Type { get; }
    /// <summary>Tjenesten og feilkoden, for eksempel «Budsjett-tjenesten · kode 503».</summary>
    public string Kode { get; }
    public int? Status { get; }
    /// <summary>
    /// Forespørselen nådde aldri serveren. Ellers kan endringen være lagret selv om svaret uteble, og en endring som legger
    /// til (flytt) må ikke sendes på nytt.
    /// </summary>
    public bool SikkertIkkeSendt { get; }
    /// <summary>Budsjett-tjenesten sa selv nei og forklarte hvorfor. Uten det kan svaret komme fra noe foran den.</summary>
    public bool Avvist => Type == Feiltype.Server && (Status is 400 or 409 or 422 || (_forklart && Status is >= 400 and < 500 and not (408 or 429)));
    private bool _forklart;
    /// <summary>Feil hos serveren som går over av seg selv.</summary>
    public bool Midlertidig => Type == Feiltype.Server && Status is >= 500 or 408 or 429;

    [GeneratedRegex(@"^Enable Banking \d{3}")]
    private static partial Regex Bankfeil();

    internal static BudsjettFeil IkkeInnlogget(Exception? indre = null) =>
        new(Feiltype.IkkeInnlogget, "Innloggingen har gått ut. Logg inn på nytt.", "Innloggingen (Supabase)", 401, true, indre);

    internal static BudsjettFeil UkjentSvar(Exception? indre = null) =>
        new(Feiltype.Format, "Uventet svar fra serveren. Prøv igjen.", "Budsjett-tjenesten · uventet svar", null, false, indre);

    internal static BudsjettFeil Tidsavbrudd(Exception? indre = null) =>
        new(Feiltype.Nett, "Serveren svarte ikke i tide. Prøv igjen.", "Nettet · tidsavbrudd", null, false, indre);

    /// <summary>Oversetter det som kastes fra nettlaget.</summary>
    internal static BudsjettFeil Fra(Exception e, bool erInnlogget)
    {
        if (e is BudsjettFeil b) return b;
        // PC-programmet er låst eller borte: ikke en utlogging, og endringene venter som uten nett
        if (e is Pc.PcFeil p) return new(Feiltype.Nett, p.Message, p.Kode, null, p.IkkeSendt, e);
        // Innloggingen måtte fornyes, og det gikk ikke akkurat da: endringen gikk aldri ut. UtenNett sier ikke det
        if (erInnlogget && Kjede(e).OfType<SupabaseFeil>().FirstOrDefault(x => x.IkkeSendt && x.Status != 401) is { } venter)
            return new(Feiltype.Nett, venter.Message, "Innloggingen (Supabase) · " + (venter.Status is { } nr ? $"kode {nr}" : "ingen kontakt"), venter.Status, true, e);
        if (e is SupabaseFeil { Status: { } status } s)
        {
            if (status == 401 || !erInnlogget) return IkkeInnlogget(e);
            var tekst = Feilfelt(s.Raa);
            if (tekst != null && Bankfeil().IsMatch(tekst))
                return new(Feiltype.Server, "Banken svarte med en feil. Prøv igjen senere, eller koble til banken på nytt.", $"Banken (Enable Banking) · kode {tekst.Substring(15, 3)}", status, false, e);
            var melding = status >= 500 ? "Feil på serveren. Prøv igjen litt senere." : tekst ?? $"Uventet svar fra serveren (kode {status}).";
            // 429 er sperra foran tjenesten: endringen er ikke gjort
            return new(Feiltype.Server, melding, $"Budsjett-tjenesten · kode {status}", status, status == 429, e) { _forklart = tekst != null };
        }
        if (e is SupabaseFeil { UtenNett: false } && !erInnlogget) return IkkeInnlogget(e);
        if (e is SupabaseFeil { UtenNett: false } annen) return new(Feiltype.Server, annen.Message, "Innloggingen (Supabase)", null, false, e);
        if (Kjede(e).Any(x => x is OperationCanceledException or TimeoutException)) return Tidsavbrudd(e);
        if (e is SupabaseFeil or HttpRequestException or IOException or SocketException)
        {
            var ikkeSendt = IkkeSendt(e);
            return new(Feiltype.Nett, ikkeSendt ? "Ingen nettforbindelse. Prøv igjen når du har nett." : "Fikk ikke kontakt med serveren. Prøv igjen litt senere.",
                "Nettet · " + (Kjede(e).OfType<SocketException>().FirstOrDefault()?.SocketErrorCode.ToString() ?? "ingen kontakt"), null, ikkeSendt, e);
        }
        return e is JsonException ? UkjentSvar(e) : new(Feiltype.Format, "Noe uventet gikk galt. Prøv igjen.", "Budsjett · " + e.GetType().Name, null, false, e);
    }

    /// <summary>Forbindelsen ble aldri opprettet. Er grunnen ukjent, regnes den som usikker.</summary>
    private static bool IkkeSendt(Exception e) => Kjede(e).Any(x =>
        x is HttpRequestException { HttpRequestError: HttpRequestError.NameResolutionError or HttpRequestError.ConnectionError
            or HttpRequestError.SecureConnectionError or HttpRequestError.ProxyTunnelError }
        or SocketException { SocketErrorCode: SocketError.HostNotFound or SocketError.TryAgain or SocketError.NoData or SocketError.NetworkUnreachable
            or SocketError.NetworkDown or SocketError.HostUnreachable or SocketError.HostDown or SocketError.ConnectionRefused });

    private static IEnumerable<Exception> Kjede(Exception? e)
    {
        for (; e != null; e = e.InnerException) yield return e;
    }

    /// <summary>Teksten i feltet <c>feil</c> i svaret fra Edge-funksjonen.</summary>
    private static string? Feilfelt(string? raa)
    {
        if (string.IsNullOrWhiteSpace(raa)) return null;
        try
        {
            using var dok = JsonDocument.Parse(raa);
            return dok.RootElement.Tekst("feil") is { Length: > 0 } t ? t : null;
        }
        catch (JsonException) { return null; }
    }
}

/// <summary>Et svar, og når det ble hentet hvis det kom fra PC-en (<see cref="DateTimeOffset.MinValue"/> = satt sammen av lagrede rader).</summary>
public sealed record Svar(JsonElement Data, DateTimeOffset? Frakoblet = null);

/// <summary>
/// Handlingene i Edge-funksjonen «budsjett». Svar på det som bare leser, lagres, og det lagrede brukes når nettet er borte.
/// </summary>
public sealed class BudsjettApi
{
    /// <summary>Handlinger som venter på banken eller Claude.</summary>
    private static readonly HashSet<string> Langsomme = new() { "fordel_smart", "fordel_ki", "flytt_forslag", "faktura_les", "synk", "koble" };

    private readonly ISupabase _supabase;

    public BudsjettApi(ISupabase supabase, Mellomlager lager)
    {
        _supabase = supabase;
        Lager = lager;
    }

    public Mellomlager Lager { get; }

    /// <summary>Hvor lenge et vanlig kall og et langsomt kall får vente.</summary>
    internal TimeSpan Frist { get; set; } = TimeSpan.FromSeconds(20);
    internal TimeSpan LangFrist { get; set; } = TimeSpan.FromSeconds(90);

    /// <summary>Kaster <see cref="BudsjettFeil"/>, eller <see cref="OperationCanceledException"/> når <paramref name="avbryt"/> er utløst.</summary>
    public async Task<Svar> KallAsync(string handling, JsonObject? body = null, CancellationToken avbryt = default)
    {
        body ??= new JsonObject();
        var leser = Mellomlager.Lese.Contains(handling);
        string tekst;
        JsonElement data;
        using var stopp = CancellationTokenSource.CreateLinkedTokenSource(avbryt);
        stopp.CancelAfter(Langsomme.Contains(handling) ? LangFrist : Frist);
        try
        {
            tekst = await _supabase.SendAsync(HttpMethod.Post, "functions/v1/budsjett/" + handling, body.ToJsonString(Json.Valg), null, stopp.Token).ConfigureAwait(false);
            data = LesSvar(tekst, leser);
        }
        catch (Exception e)
        {
            avbryt.ThrowIfCancellationRequested();
            var feil = BudsjettFeil.Fra(e, _supabase.ErInnlogget);
            if (leser && feil.Type == Feiltype.Nett && Lagret(handling, body) is { } lagret) return lagret;
            throw feil;
        }
        if (leser) Lager.Lagre(tekst, handling, body);
        return new Svar(data);
    }

    /// <summary>Det som sist ble hentet, lest rett fra PC-en. Vises mens ferske tall hentes.</summary>
    public Svar? Lagret(string handling, JsonObject body)
    {
        if (Lager.Hent(handling, body) is { } l) return new Svar(l.Data, l.Tid);
        if (handling != "transaksjoner" || Lager.Filtrer(body) is not { } liste) return null;
        var json = new JsonObject { ["transaksjoner"] = new JsonArray(liste.Select(t => (JsonNode?)t.Json()).ToArray()) };
        return new Svar(JsonSerializer.SerializeToElement(json), DateTimeOffset.MinValue);
    }

    private static JsonElement LesSvar(string tekst, bool leser)
    {
        try
        {
            using var dok = JsonDocument.Parse(tekst);
            return dok.RootElement.Clone();
        }
        // En endring er lagret når serveren sa ja, uansett hva svaret inneholder
        catch (JsonException) when (!leser) { return JsonSerializer.SerializeToElement(new JsonObject()); }
        catch (JsonException e) { throw BudsjettFeil.UkjentSvar(e); }
    }
}
