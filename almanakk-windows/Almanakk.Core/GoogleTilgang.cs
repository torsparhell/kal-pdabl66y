using System.Collections.Concurrent;
using System.Net.Http;
using System.Text.Json;
using Felles.Core;

namespace Almanakk.Core;

public enum GoogleFeiltype
{
    /// <summary>Kontoen må logges inn på nytt, eller serveren har ingen innlogging for den.</summary>
    MaaLoggeInn,
    /// <summary>Innloggingen virker, men mangler tilgangen (scope) til akkurat denne delen.</summary>
    ManglerTilgang,
    /// <summary>Google ber oss vente. Hentes igjen senere.</summary>
    Travel,
    UtenNett,
    Server,
    /// <summary>Google lagret endringen, men svaret kunne ikke leses. Køen henter på nytt i stedet for å vise feil.</summary>
    LagretUlest,
}

/// <summary>Feil fra Google med norsk melding som kan vises rett i banneret.</summary>
public sealed class GoogleFeil : Exception
{
    public GoogleFeil(GoogleFeiltype type, string melding, int? status = null, string? raa = null, Exception? indre = null) : base(melding, indre)
    {
        Type = type;
        Status = status;
        Raa = raa;
    }

    public GoogleFeiltype Type { get; }
    public int? Status { get; }
    /// <summary>Starten av svaret fra Google, til feilloggen.</summary>
    public string? Raa { get; }

    /// <summary>Kan prøves igjen uten at Tor gjør noe: uten nett, opptatt eller nede.</summary>
    public bool Forbigaaende => Type is GoogleFeiltype.UtenNett or GoogleFeiltype.Travel
        || (Type == GoogleFeiltype.Server && (Status == 408 || Status >= 500));

    /// <summary>Kallet kom helt sikkert ikke fram, eller ble avvist: et nytt forsøk kan ikke møte noe som alt er laget.</summary>
    public bool AldriSendt => Type is GoogleFeiltype.MaaLoggeInn or GoogleFeiltype.ManglerTilgang or GoogleFeiltype.Travel
        || InnerException is SupabaseFeil
        || InnerException is HttpRequestException { HttpRequestError: HttpRequestError.NameResolutionError or HttpRequestError.ConnectionError };

    /// <summary>Endringen blir liggende i køen: forbigående feil, eller kontoen må logges inn igjen først.</summary>
    public bool BliIKoen => Forbigaaende || InnerException is SupabaseFeil || Type is GoogleFeiltype.MaaLoggeInn or GoogleFeiltype.ManglerTilgang;

    /// <summary>Hendelsen finnes ikke (lenger).</summary>
    public bool FinnesIkke => Status is 404 or 410;

    /// <summary>Kort kode til banneret: «HTTP 403», «Uten nett».</summary>
    public string Kode => Status is { } s ? "HTTP " + s : Type switch
    {
        GoogleFeiltype.MaaLoggeInn => "Innlogging",
        GoogleFeiltype.ManglerTilgang => "Mangler tilgang",
        GoogleFeiltype.Travel => "Google er opptatt",
        GoogleFeiltype.UtenNett => "Uten nett",
        _ => "Ugyldig svar",
    };
}

/// <summary>Delene av appen som trenger hver sin Google-tilgang. Mangler én, virker de andre som før.</summary>
public enum Googledel
{
    /// <summary>Kalender og møterom (scope auth/calendar).</summary>
    Kalender,
    /// <summary>Møtenotater og opplasting av vedlegg (scope auth/drive.file). Brev ber bare om drive.readonly.</summary>
    DiskSkriv,
    /// <summary>Den opprinnelige e-posten (scope gmail.readonly, dekkes av mail.google.com).</summary>
    Epost,
}

public enum Tilgangsstatus { Ukjent, Ok, Mangler, MaaLoggeInn }

/// <summary>
/// Hva hver konto får til, funksjon for funksjon. Fylles ut av svarene fra Google etter hvert som de kommer, så skjermen kan
/// si «Gi tilgang» ved knappen det gjelder i stedet for å vise feil for hele kontoen.
/// </summary>
public sealed class Tilgangsoversikt
{
    private readonly ConcurrentDictionary<(Guid, Googledel), Tilgangsstatus> _status = new();
    public event Action? Endret;

    public Tilgangsstatus Status(Guid konto, Googledel del) => _status.GetValueOrDefault((konto, del));

    internal void Sett(Guid konto, Googledel del, Tilgangsstatus s)
    {
        if (Status(konto, del) == s) return;
        _status[(konto, del)] = s;
        Endret?.Invoke();
    }

    /// <summary>Glemmer alt, så neste kall prøver igjen (etter ny innlogging eller «Prøv igjen»).</summary>
    public void Nullstill()
    {
        _status.Clear();
        Endret?.Invoke();
    }

    /// <summary>Teksten ved funksjonen når den ikke kan brukes, ellers null.</summary>
    public string? Tekst(Guid konto, Googledel del) => Status(konto, del) switch
    {
        Tilgangsstatus.Mangler => del switch
        {
            Googledel.DiskSkriv => "Kontoen har ikke gitt tilgang til å lagre i Google Disk. Lenker fra Disk virker likevel.",
            Googledel.Epost => "Kontoen har ikke gitt tilgang til e-posten, så den opprinnelige e-posten kan ikke vises.",
            _ => "Kontoen har ikke gitt tilgang til Google Kalender.",
        },
        Tilgangsstatus.MaaLoggeInn => "Google-innloggingen har gått ut. Logg inn på nytt for kontoen i Brev på iPhone.",
        _ => null,
    };
}

/// <summary>En Google-konto med kalendere.</summary>
public sealed record Googlekonto(Guid Id, string Epost, string? Navn = null);

/// <summary>
/// Gir kontoene og korte tilgangsnøkler. Kan byttes ut (for eksempel med egen Google-innlogging på PC-en) uten at resten
/// av motoren endres.
/// </summary>
public interface INokkelleverandor
{
    Task<IReadOnlyList<Googlekonto>> KontoerAsync(CancellationToken avbryt = default);
    /// <summary>Gyldig nøkkel. Kaster <see cref="GoogleFeil"/> når den ikke kan gis.</summary>
    Task<string> NokkelAsync(Guid konto, CancellationToken avbryt = default);
    /// <summary>Google godtok ikke nøkkelen: hent en ny neste gang.</summary>
    void Forkast(Guid konto, string nokkel);
    /// <summary>Glem alt i minnet (utlogging, eller Tor trykket «Prøv igjen»).</summary>
    void Nullstill();
}

/// <summary>
/// Kontoene og nøklene fra serveren etter én innlogging med Gjøreliste-kontoen. RPC brev_kontoer_synk gir lista, og
/// Edge-funksjonen brev-google-tilgang gir en nøkkel som varer i en time. Den langvarige nøkkelen forlater aldri serveren,
/// og ingenting lagres på disken.
/// </summary>
public sealed class ServerNokler : INokkelleverandor
{
    private static readonly TimeSpan Margin = TimeSpan.FromSeconds(90), Pause = TimeSpan.FromMinutes(2);

    private readonly ISupabase _server;
    private readonly Func<DateTimeOffset> _naa;
    private readonly ConcurrentDictionary<Guid, (string Nokkel, DateTimeOffset Ut)> _nokler = new();
    private readonly ConcurrentDictionary<Guid, (GoogleFeil Feil, DateTimeOffset Til)> _avvist = new();
    private readonly ConcurrentDictionary<Guid, SemaphoreSlim> _laas = new();
    private int _runde;

    public ServerNokler(ISupabase server, Func<DateTimeOffset>? klokke = null)
    {
        _server = server;
        _naa = klokke ?? (() => DateTimeOffset.UtcNow);
        _server.InnloggingEndret += (_, _) => Nullstill();
    }

    public async Task<IReadOnlyList<Googlekonto>> KontoerAsync(CancellationToken avbryt = default)
    {
        string svar;
        try { svar = await _server.SendAsync(HttpMethod.Post, "rest/v1/rpc/brev_kontoer_synk", "{}", avbryt: avbryt).ConfigureAwait(false); }
        catch (SupabaseFeil f) { throw Oversett(f); }
        if (Js.Les(svar) is not System.Text.Json.Nodes.JsonArray rader)
            throw new GoogleFeil(GoogleFeiltype.Server, "Kontolista fra serveren kunne ikke leses.");
        // Svaret har også IMAP-passordene til kontoene som ikke er Gmail. De leses aldri ut her.
        return rader.Where(r => string.Equals(r.Str("type"), "gmail", StringComparison.OrdinalIgnoreCase))
            .Select(r => Guid.TryParse(r.Str("konto_id"), out var id) && r.Str("epost") is { Length: > 0 } e
                ? new Googlekonto(id, e, r.Str("etikett")) : null)
            .OfType<Googlekonto>().DistinctBy(k => k.Id).ToList();
    }

    public async Task<string> NokkelAsync(Guid konto, CancellationToken avbryt = default)
    {
        if (Gyldig(konto) is { } rask) return rask;
        // Én om gangen per konto: mange kalendere hentes samtidig, og de skal dele samme nøkkel
        var laas = _laas.GetOrAdd(konto, _ => new SemaphoreSlim(1, 1));
        await laas.WaitAsync(avbryt).ConfigureAwait(false);
        try
        {
            if (Gyldig(konto) is { } ny) return ny;
            if (_avvist.TryGetValue(konto, out var a) && a.Til > _naa()) throw a.Feil;
            int runde = Volatile.Read(ref _runde);
            try
            {
                string svar = await _server.SendAsync(HttpMethod.Post, "functions/v1/brev-google-tilgang",
                    JsonSerializer.Serialize(new Dictionary<string, string> { ["konto_id"] = konto.ToString("D") }), avbryt: avbryt).ConfigureAwait(false);
                var j = Js.Les(svar);
                if (j.Str("access_token") is not { Length: > 0 } nokkel)
                    throw new GoogleFeil(GoogleFeiltype.Server, "Serveren ga ingen Google-nøkkel. Prøv igjen om litt.");
                // Logget Tor ut mens vi ventet, huskes ikke nøkkelen
                if (runde == Volatile.Read(ref _runde)) _nokler[konto] = (nokkel, _naa().AddSeconds(j.Tall("expires_in") ?? 3000));
                _avvist.TryRemove(konto, out _);
                return nokkel;
            }
            catch (SupabaseFeil f)
            {
                var feil = Oversett(f);
                // Uten dette spurte hver eneste kalender på nytt når innloggingen er borte
                if (feil.Type == GoogleFeiltype.MaaLoggeInn) _avvist[konto] = (feil, _naa() + Pause);
                throw feil;
            }
        }
        finally { laas.Release(); }
    }

    private string? Gyldig(Guid konto) => _nokler.TryGetValue(konto, out var n) && n.Ut - Margin > _naa() ? n.Nokkel : null;

    public void Forkast(Guid konto, string nokkel)
    {
        if (_nokler.TryGetValue(konto, out var n) && n.Nokkel == nokkel)
            _nokler.TryRemove(new KeyValuePair<Guid, (string, DateTimeOffset)>(konto, n));
    }

    public void Nullstill()
    {
        Interlocked.Increment(ref _runde);
        _nokler.Clear();
        _avvist.Clear();
    }

    private static GoogleFeil Oversett(SupabaseFeil f)
    {
        if (f.UtenNett) return new(GoogleFeiltype.UtenNett, f.Message, f.Status, f.Raa, f);
        if (f.Raa?.Contains("google_utgatt") == true)
            return new(GoogleFeiltype.MaaLoggeInn, "Google-innloggingen har gått ut. Logg inn på nytt for kontoen i Brev på iPhone.", f.Status, f.Raa, f);
        if (f.Raa?.Contains("ingen_innlogging") == true)
            return new(GoogleFeiltype.MaaLoggeInn, "Kontoen har ingen Google-innlogging på serveren. Åpne Brev på iPhone med Ekte push på, så hentes den.", f.Status, f.Raa, f);
        if (f.Status is 401 or 403)
            return new(GoogleFeiltype.MaaLoggeInn, "Logg inn med Gjøreliste-kontoen for å hente kalenderne.", f.Status, f.Raa, f);
        return new(GoogleFeiltype.Server, f.Message, f.Status, f.Raa, f);
    }
}
