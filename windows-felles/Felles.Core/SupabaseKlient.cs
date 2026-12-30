using System;
using System.Collections.Generic;
using System.IO;
using System.Net.Http;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

namespace Felles.Core;

/// <summary>
/// Prosjektet «gjoreliste». Nøkkelen er den offentlige (publishable) nøkkelen, laget for å ligge i apper og den samme
/// som i iPhone-appene – dataene er beskyttet av innlogging og radtilgang (RLS).
/// </summary>
public static class Supabaseprosjekt
{
    public const string Adresse = "https://oqdjxiokzjepznvhbvkn.supabase.co";
    public const string Nokkel = "sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH";
}

/// <summary>
/// Den ekte <see cref="ISupabase"/>: innlogging med samme e-post og passord som Gjøreliste, og alle kall over HTTPS.
///  – Bare den fornybare nøkkelen og e-posten lagres (i <see cref="IHemmeligheter"/>); passordet lagres aldri.
///  – Samtidige kall deler én fornyelse. Fornyelsen kan ikke avbrytes av den som venter, for serveren bytter
///    fornyelsesnøkkel hver gang, og den nye må rekke å bli lagret.
///  – Har kontoen kode-app, lagres ingenting før koden er godtatt (<see cref="BekreftKodeAsync"/>).
///  – Logger bare ut når serveren faktisk avviser fornyelsen, aldri ved nettbrudd eller serverfeil.
/// Kan brukes fra alle tråder. <see cref="InnloggingEndret"/> kan komme på en bakgrunnstråd.
/// </summary>
public sealed class SupabaseKlient : ISupabase, IDisposable
{
    private const string FornyNokkel = "supabase.refresh";
    private const string EpostNokkel = "supabase.epost";

    private static readonly TimeSpan Margin = TimeSpan.FromSeconds(60);
    private static readonly TimeSpan Vanlig = TimeSpan.FromSeconds(20);
    /// <summary>Edge-funksjoner kan vente på Claude (10–40 sekunder) og får lengre tid.</summary>
    private static readonly TimeSpan Lang = TimeSpan.FromSeconds(120);

    private readonly IHemmeligheter _hemmeligheter;
    private readonly HttpClient _http;
    private readonly Func<DateTimeOffset> _naa;
    private readonly Action<string>? _logg;
    private readonly string _adresse;
    private readonly TimeSpan? _frist;

    private readonly object _laas = new();
    private string? _fornying;
    private string? _konto;
    private string? _tilgang;
    private DateTimeOffset _utloper;
    /// <summary>Øker ved hver inn- og utlogging, så en fornyelse som var på vei, ikke logger noen inn igjen.</summary>
    private int _utgave;
    private Task<string>? _fornyer;
    /// <summary>Passordet er godtatt, koden mangler. Bare i minnet: lagres aldri, og brukes aldri til andre kall.</summary>
    private Halv? _halv;

    /// <param name="hemmeligheter">Der innloggingen huskes, med appnavnet som prefiks (<see cref="WindowsHemmeligheter"/>).</param>
    /// <param name="handler">Falsk i tester. Null = ekte nett.</param>
    /// <param name="frist">Overstyrer ventetiden (tester).</param>
    public SupabaseKlient(IHemmeligheter hemmeligheter, HttpMessageHandler? handler = null, Func<DateTimeOffset>? klokke = null,
        Action<string>? logg = null, string? adresse = null, TimeSpan? frist = null)
    {
        _hemmeligheter = hemmeligheter ?? throw new ArgumentNullException(nameof(hemmeligheter));
        // Fristen settes per kall
        _http = handler == null ? new HttpClient() : new HttpClient(handler, disposeHandler: false);
        _http.Timeout = Timeout.InfiniteTimeSpan;
        _naa = klokke ?? (() => DateTimeOffset.UtcNow);
        _logg = logg;
        _adresse = (adresse ?? Supabaseprosjekt.Adresse).TrimEnd('/');
        _frist = frist;
        _fornying = Tom(hemmeligheter.Hent(FornyNokkel));
        _konto = _fornying == null ? null : Tom(hemmeligheter.Hent(EpostNokkel));
    }

    public event EventHandler? InnloggingEndret;

    public bool ErInnlogget { get { lock (_laas) return _fornying != null; } }

    public string? Konto { get { lock (_laas) return _fornying == null ? null : _konto; } }

    public bool VenterPaaKode { get { lock (_laas) return _halv != null; } }

    public void Dispose() => _http.Dispose();

    // ---- Innlogging ----

    public async Task LoggInnAsync(string epost, string passord, CancellationToken avbryt = default)
    {
        if (string.IsNullOrWhiteSpace(epost) || string.IsNullOrEmpty(passord))
            throw new SupabaseFeil("Skriv inn både e-post og passord.", null, utenNett: false);
        epost = epost.Trim();
        var (status, tekst) = await TokenAsync("password", new() { ["email"] = epost, ["password"] = passord }, avbryt).ConfigureAwait(false);
        if (status is 400 or 401 or 403)
            throw new SupabaseFeil("Feil e-post eller passord. Bruk det samme som i Gjøreliste.", status, utenNett: false, tekst);
        if (status is < 200 or >= 300) throw Serverfeil(status, tekst);

        var svar = LesToken(tekst, status);
        if (svar.Mangler.Count > 0)
        {
            lock (_laas) _halv = new Halv(svar, svar.Epost ?? epost);
            throw new SupabaseFeil(Tofaktor.SkrivKoden, null, utenNett: false) { KreverKode = true };
        }
        LoggetInn(svar, svar.Epost ?? epost);
    }

    private void LoggetInn(Token svar, string? konto)
    {
        lock (_laas)
        {
            _utgave++;
            _fornyer = null;
            _halv = null;
            Ta(svar, konto);
        }
        InnloggingEndret?.Invoke(this, EventArgs.Empty);
    }

    // ---- Koden (tofaktor) ----

    public async Task BekreftKodeAsync(string kode, CancellationToken avbryt = default)
    {
        Halv? halv;
        lock (_laas) halv = _halv;
        if (halv == null) throw new SupabaseFeil(Tofaktor.Utgatt, 401, utenNett: false);
        int status = 0;
        string tekst = "";
        foreach (string faktor in halv.Svar.Mangler)
        {
            (status, tekst) = await KallAsync(() => Forespor(HttpMethod.Post, Tofaktor.UtfordringSti(faktor), "{}", null, halv.Svar.Tilgang), Vanlig, avbryt).ConfigureAwait(false);
            if (status is < 200 or >= 300) break;
            string utfordring = Tofaktor.UtfordringId(tekst) ?? throw new SupabaseFeil("Serveren svarte ikke som forventet. Prøv igjen.", status, utenNett: false);
            (status, tekst) = await KallAsync(() => Forespor(HttpMethod.Post, Tofaktor.BekreftSti(faktor), Tofaktor.KodeInnhold(utfordring, kode), null, halv.Svar.Tilgang), Vanlig, avbryt).ConfigureAwait(false);
            if (status is not (400 or 422)) break; // 422: koden passet ikke. Den kan høre til en annen kode-app på kontoen.
        }
        if (status is >= 200 and < 300)
        {
            var svar = LesToken(tekst, status);
            lock (_laas)
            {
                if (_halv != halv) throw IkkeInnlogget(); // gått tilbake imens
            }
            LoggetInn(svar, svar.Epost ?? halv.Konto);
            return;
        }
        if (status is 401 or 403 or 404)
        {
            lock (_laas)
            {
                if (_halv == halv) _halv = null;
            }
            throw new SupabaseFeil(Tofaktor.Utgatt, status, utenNett: false, tekst);
        }
        if (status is 400 or 422) throw new SupabaseFeil(Tofaktor.FeilKode, status, utenNett: false, tekst);
        if (status == 429) throw new SupabaseFeil(Tofaktor.ForMange, status, utenNett: true, tekst);
        throw Serverfeil(status, tekst);
    }

    public void AvbrytKode()
    {
        Halv? halv;
        lock (_laas) (halv, _halv) = (_halv, null);
        if (halv != null) _ = AvsluttAsync(halv.Svar.Tilgang);
    }

    /// <summary>
    /// Glemmer innloggingen på denne PC-en med en gang, og sier fra til serveren i bakgrunnen. Bare denne innloggingen
    /// avsluttes (scope=local) – iPhone, Mac og Brev er fortsatt logget inn.
    /// </summary>
    public async Task LoggUtAsync()
    {
        string? tilgang;
        lock (_laas)
        {
            if (_fornying == null) return;
            tilgang = _tilgang != null && _utloper > _naa() ? _tilgang : null;
            Glem();
        }
        InnloggingEndret?.Invoke(this, EventArgs.Empty);
        if (tilgang != null) await AvsluttAsync(tilgang).ConfigureAwait(false);
    }

    /// <summary>Sier fra til serveren at økta er ferdig. Bare denne innloggingen (scope=local).</summary>
    private async Task AvsluttAsync(string tilgang)
    {
        try
        {
            using var frist = new CancellationTokenSource(TimeSpan.FromSeconds(5));
            using var req = Forespor(HttpMethod.Post, "auth/v1/logout?scope=local", null, null, tilgang);
            using var svar = await _http.SendAsync(req, frist.Token).ConfigureAwait(false);
        }
        catch (Exception feil)
        {
            // Innloggingen er glemt her uansett
            _logg?.Invoke("Utlogging hos serveren: " + feil.GetType().Name);
        }
    }

    /// <summary>Gyldig tilgangsnøkkel til Realtime og feilloggen, eller null når ingen er innlogget eller nettet er borte.</summary>
    public async Task<string?> TilgangEllerNullAsync(CancellationToken avbryt = default)
    {
        try { return await TilgangAsync(null, avbryt).ConfigureAwait(false); }
        catch (SupabaseFeil) { return null; }
    }

    /// <summary>
    /// Som <see cref="TilgangAsync"/>, for et kall som venter på den. Går fristen ut mens innloggingen fornyes, følger det med
    /// at kallet aldri gikk ut.
    /// </summary>
    private async Task<string> TilgangForKallAsync(string? avvist, CancellationToken avbryt)
    {
        try { return await TilgangAsync(avvist, avbryt).ConfigureAwait(false); }
        catch (OperationCanceledException feil)
        {
            throw new OperationCanceledException(feil.Message,
                new SupabaseFeil("Innloggingen kunne ikke fornyes i tide. Prøv igjen om litt.", null, utenNett: true, indre: feil) { IkkeSendt = true }, avbryt);
        }
    }

    /// <summary>Gyldig nøkkel, fornyet ved behov. <paramref name="avvist"/>: nøkkelen serveren nettopp sa nei til.</summary>
    private Task<string> TilgangAsync(string? avvist, CancellationToken avbryt)
    {
        Task<string> jobb;
        lock (_laas)
        {
            if (_fornying == null) return Task.FromException<string>(IkkeInnlogget());
            if (_tilgang != null && _tilgang != avvist && _utloper - Margin > _naa()) return Task.FromResult(_tilgang);
            if (_fornyer == null)
            {
                string fornying = _fornying;
                int utgave = _utgave;
                _fornyer = Task.Run(() => FornyAsync(fornying, utgave));
            }
            jobb = _fornyer;
        }
        return jobb.WaitAsync(avbryt);
    }

    private async Task<string> FornyAsync(string fornying, int utgave)
    {
        bool loggetUt = false;
        try
        {
            var (status, tekst) = await FornyTokenAsync(fornying).ConfigureAwait(false);
            if (Avvist(status, tekst))
            {
                lock (_laas)
                {
                    if (_utgave == utgave)
                    {
                        Glem();
                        loggetUt = true;
                    }
                }
                _logg?.Invoke("Innloggingen ble avvist av serveren (" + status + ").");
                throw new SupabaseFeil("Innloggingen har gått ut. Logg inn på nytt.", 401, utenNett: false, tekst) { IkkeSendt = true };
            }
            // Kallet som ventet, er ikke sendt: det er alltid trygt å prøve igjen
            if (status is < 200 or >= 300)
                throw new SupabaseFeil("Innloggingen kunne ikke fornyes akkurat nå (feil " + status + "). Prøv igjen om litt.", status, utenNett: true, tekst) { IkkeSendt = true };

            var svar = LesToken(tekst, status, ikkeSendt: true);
            lock (_laas)
            {
                if (_utgave != utgave) throw IkkeInnlogget(); // logget ut eller inn på nytt imens
                if (svar.Mangler.Count > 0)
                {
                    // Lagret innlogging uten kode på en konto som har fått kode-app: appen spør etter koden
                    string? konto = svar.Epost ?? _konto;
                    Glem();
                    _halv = new Halv(svar, konto);
                    loggetUt = true;
                    throw new SupabaseFeil(Tofaktor.SkrivKoden, 401, utenNett: false) { IkkeSendt = true, KreverKode = true };
                }
                Ta(svar, svar.Epost ?? _konto);
            }
            return svar.Tilgang;
        }
        finally
        {
            lock (_laas)
            {
                if (_utgave == utgave) _fornyer = null;
            }
            if (loggetUt) InnloggingEndret?.Invoke(this, EventArgs.Empty);
        }
    }

    /// <summary>
    /// Sa serveren faktisk nei til innloggingen? 400 og 401 er svaret på en ugyldig fornyelsesnøkkel. 403 kan også komme
    /// fra en brannmur foran serveren, og teller bare når svaret er innloggingstjenestens eget.
    /// </summary>
    private static bool Avvist(int status, string tekst) =>
        status is 400 or 401 || (status == 403 && Felt(tekst, "error_code") is "session_not_found" or "session_expired" or "user_banned" or "refresh_token_not_found");

    /// <summary>Kalles med låsen.</summary>
    private void Glem()
    {
        _utgave++;
        _fornyer = null;
        _fornying = null;
        _konto = null;
        _tilgang = null;
        _halv = null;
        _hemmeligheter.Slett(FornyNokkel);
        _hemmeligheter.Slett(EpostNokkel);
    }

    /// <summary>Tar i bruk og lagrer svaret. Kalles med låsen.</summary>
    private void Ta(Token svar, string? konto)
    {
        _tilgang = svar.Tilgang;
        _utloper = _naa() + svar.Varer;
        _fornying = svar.Fornying;
        _konto = konto;
        try
        {
            // Serveren bytter fornyelsesnøkkel hver gang – den nye må lagres, ellers er innloggingen borte neste gang
            _hemmeligheter.Sett(FornyNokkel, svar.Fornying);
            if (!string.IsNullOrEmpty(konto)) _hemmeligheter.Sett(EpostNokkel, konto);
        }
        catch (Exception feil)
        {
            // Innloggingen gjelder til appen lukkes
            _logg?.Invoke("Kunne ikke lagre innloggingen: " + feil.Message);
        }
    }

    /// <summary>Mangler nettet mens innloggingen fornyes, er kallet som venter, ikke sendt.</summary>
    private async Task<(int Status, string Tekst)> FornyTokenAsync(string fornying)
    {
        try { return await TokenAsync("refresh_token", new() { ["refresh_token"] = fornying }, CancellationToken.None).ConfigureAwait(false); }
        catch (SupabaseFeil feil) { throw new SupabaseFeil(feil.Message, feil.Status, feil.UtenNett, feil.Raa, feil.InnerException) { IkkeSendt = true }; }
    }

    private Task<(int Status, string Tekst)> TokenAsync(string type, Dictionary<string, string> innhold, CancellationToken avbryt) =>
        KallAsync(() => Forespor(HttpMethod.Post, "auth/v1/token?grant_type=" + type, JsonSerializer.Serialize(innhold), null, null), Vanlig, avbryt);

    // ---- Kall ----

    public async Task<string> SendAsync(HttpMethod metode, string sti, string? json = null,
        IReadOnlyDictionary<string, string>? hoder = null, CancellationToken avbryt = default)
    {
        ArgumentNullException.ThrowIfNull(metode);
        if (string.IsNullOrWhiteSpace(sti) || sti.Contains("://", StringComparison.Ordinal) || sti.StartsWith("//", StringComparison.Ordinal))
            throw new ArgumentException("Stien skal være relativ til prosjektet, for eksempel «rest/v1/tasks».", nameof(sti));
        sti = sti.TrimStart('/');
        TimeSpan frist = sti.StartsWith("functions/", StringComparison.Ordinal) ? Lang : Vanlig;

        string? avvist = null, konto = Konto;
        while (true)
        {
            // Logget noen andre inn mens kallet var på vei, skal det ikke prøves igjen på den kontoen
            if (avvist != null && Konto is { } ny && ny != konto) throw IkkeInnlogget();
            string tilgang = await TilgangForKallAsync(avvist, avbryt).ConfigureAwait(false);
            var (status, tekst) = await KallAsync(() => Forespor(metode, sti, json, hoder, tilgang), frist, avbryt).ConfigureAwait(false);
            if (status is >= 200 and < 300) return tekst;
            if (status == 401 && avvist == null)
            {
                // Nøkkelen kan være trukket tilbake før tiden: forny én gang. Har et annet kall alt fornyet, brukes den nye.
                avvist = tilgang;
                continue;
            }
            throw Serverfeil(status, tekst);
        }
    }

    private HttpRequestMessage Forespor(HttpMethod metode, string sti, string? json, IReadOnlyDictionary<string, string>? hoder, string? tilgang)
    {
        var req = new HttpRequestMessage(metode, _adresse + "/" + sti);
        if (json != null) req.Content = new StringContent(json, Encoding.UTF8, "application/json");
        if (hoder != null)
        {
            foreach (var (navn, verdi) in hoder)
            {
                if (navn.StartsWith("Content-", StringComparison.OrdinalIgnoreCase))
                {
                    if (req.Content == null) continue;
                    req.Content.Headers.Remove(navn);
                    req.Content.Headers.TryAddWithoutValidation(navn, verdi);
                }
                else
                {
                    req.Headers.TryAddWithoutValidation(navn, verdi);
                }
            }
        }
        // Nøkkel og innlogging legges alltid på her, også om noen sendte dem med
        req.Headers.Remove("apikey");
        req.Headers.TryAddWithoutValidation("apikey", Supabaseprosjekt.Nokkel);
        req.Headers.Remove("Authorization");
        if (tilgang != null) req.Headers.TryAddWithoutValidation("Authorization", "Bearer " + tilgang);
        return req;
    }

    private async Task<(int Status, string Tekst)> KallAsync(Func<HttpRequestMessage> lag, TimeSpan frist, CancellationToken avbryt)
    {
        using var stopp = CancellationTokenSource.CreateLinkedTokenSource(avbryt);
        stopp.CancelAfter(_frist ?? frist);
        try
        {
            using var req = lag();
            using var svar = await _http.SendAsync(req, stopp.Token).ConfigureAwait(false);
            return ((int)svar.StatusCode, await svar.Content.ReadAsStringAsync(stopp.Token).ConfigureAwait(false));
        }
        catch (OperationCanceledException feil) when (!avbryt.IsCancellationRequested)
        {
            throw new SupabaseFeil("Serveren svarte ikke i tide. Sjekk nettforbindelsen og prøv igjen.", null, utenNett: true, indre: feil);
        }
        catch (Exception feil) when (feil is HttpRequestException or IOException)
        {
            throw new SupabaseFeil("Fikk ikke kontakt med serveren. Sjekk nettforbindelsen og prøv igjen.", null, utenNett: true, indre: feil);
        }
    }

    // ---- Svar ----

    private static SupabaseFeil IkkeInnlogget() => new("Logg inn for å fortsette.", 401, utenNett: false) { IkkeSendt = true };

    /// <summary>
    /// Norsk melding ut fra koden. Opptatt eller nede (408, 429, 502–504, 520–527) er forbigående og gir UtenNett = true,
    /// så endringen kan ligge i kø. Andre feil hjelper det ikke å sende om igjen.
    /// </summary>
    private static SupabaseFeil Serverfeil(int status, string tekst)
    {
        bool forbigaaende = status is 408 or 429 or 502 or 503 or 504 or (>= 520 and <= 527);
        // Edge-funksjonene våre svarer med «melding» på norsk. Databasens egen «message» er engelsk og vises ikke.
        string melding = Felt(tekst, "melding") ?? status switch
        {
            401 => "Innloggingen ble ikke godtatt. Logg inn på nytt.",
            403 => "Innloggingen har ikke tilgang til dette.",
            404 => "Serveren fant ikke det som skulle hentes eller endres.",
            409 => "Endringen kolliderer med noe som alt er lagret.",
            429 => "Serveren har fått for mange forespørsler. Prøv igjen om et minutt.",
            >= 500 => "Serveren har en feil hos seg selv akkurat nå (feil " + status + "). Prøv igjen om litt.",
            _ => "Serveren sa nei (feil " + status + ").",
        };
        return new SupabaseFeil(melding, status, forbigaaende, tekst);
    }

    private readonly record struct Token(string Tilgang, string Fornying, TimeSpan Varer, string? Epost, IReadOnlyList<string> Mangler);

    private sealed record Halv(Token Svar, string? Konto);

    private static Token LesToken(string tekst, int status, bool ikkeSendt = false)
    {
        try
        {
            using var json = JsonDocument.Parse(tekst);
            var rot = json.RootElement;
            string? tilgang = Felt(rot, "access_token"), fornying = Felt(rot, "refresh_token");
            if (tilgang != null && fornying != null)
            {
                double sekunder = rot.TryGetProperty("expires_in", out var e) && e.ValueKind == JsonValueKind.Number ? e.GetDouble() : 3600;
                string? epost = rot.TryGetProperty("user", out var bruker) ? Felt(bruker, "email") : null;
                return new Token(tilgang, fornying, TimeSpan.FromSeconds(sekunder), epost, Tofaktor.Mangler(rot));
            }
        }
        catch (JsonException)
        {
            // Meldingen under
        }
        // Svaret kan inneholde nøkler: det legges ikke ved feilen
        throw new SupabaseFeil("Serveren svarte ikke som forventet. Prøv igjen.", status, utenNett: false) { IkkeSendt = ikkeSendt };
    }

    private static string? Felt(string tekst, string navn)
    {
        try
        {
            using var json = JsonDocument.Parse(tekst);
            return Felt(json.RootElement, navn);
        }
        catch (JsonException)
        {
            return null;
        }
    }

    private static string? Felt(JsonElement e, string navn) =>
        e.ValueKind == JsonValueKind.Object && e.TryGetProperty(navn, out var v) && v.ValueKind == JsonValueKind.String ? Tom(v.GetString()) : null;

    private static string? Tom(string? s) => string.IsNullOrEmpty(s) ? null : s;
}
