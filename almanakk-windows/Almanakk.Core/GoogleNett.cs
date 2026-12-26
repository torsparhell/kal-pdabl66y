using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json.Nodes;

namespace Almanakk.Core;

/// <summary>
/// Alle kall til Google går her: nøkkelen, høyst fire samtidig, og nytt forsøk etter 1, 2, 4 og 8 sekunder når Google sier
/// «for mange spørringer». Oppdaterer <see cref="Tilgang"/> ut fra svarene.
/// </summary>
public sealed class GoogleNett
{
    private readonly INokkelleverandor _nokler;
    private readonly HttpClient _http;
    private readonly SemaphoreSlim _port = new(4, 4);
    private readonly Func<TimeSpan, CancellationToken, Task> _vent;
    private readonly TimeSpan _frist;

    /// <param name="handler">Falsk nettforbindelse i testene.</param>
    /// <param name="vent">Pausen mellom forsøkene (testene venter ikke).</param>
    public GoogleNett(INokkelleverandor nokler, HttpMessageHandler? handler = null, Func<TimeSpan, CancellationToken, Task>? vent = null, TimeSpan? frist = null)
    {
        _nokler = nokler;
        _http = handler == null ? new HttpClient() : new HttpClient(handler, disposeHandler: false);
        _http.Timeout = Timeout.InfiniteTimeSpan;
        _vent = vent ?? Task.Delay;
        _frist = frist ?? TimeSpan.FromSeconds(20);
    }

    public Tilgangsoversikt Tilgang { get; } = new();

    public Task<string> SendAsync(Guid konto, Googledel? del, HttpMethod metode, string url, JsonNode? kropp = null, CancellationToken avbryt = default) =>
        SendAsync(konto, del, () =>
        {
            var r = new HttpRequestMessage(metode, url);
            if (kropp != null) r.Content = new StringContent(kropp.ToJsonString(Js.Valg), Encoding.UTF8, "application/json");
            return r;
        }, avbryt);

    public async Task<string> SendAsync(Guid konto, Googledel? del, Func<HttpRequestMessage> lag, CancellationToken avbryt, TimeSpan? frist = null)
    {
        using var svar = await RaaAsync(konto, del, lag, frist, avbryt).ConfigureAwait(false);
        return svar.Tekst;
    }

    /// <summary>Svaret med hodene (opplasting til Disk trenger Location).</summary>
    internal sealed record Svar(string Tekst, HttpResponseMessage Melding) : IDisposable
    {
        public void Dispose() => Melding.Dispose();
    }

    internal async Task<Svar> RaaAsync(Guid konto, Googledel? del, Func<HttpRequestMessage> lag, TimeSpan? frist, CancellationToken avbryt)
    {
        bool nyNokkel = false;
        for (int pause = 1; ;)
        {
            await _port.WaitAsync(avbryt).ConfigureAwait(false);
            GoogleFeil feil;
            string? nokkel = null;
            try
            {
                nokkel = await _nokler.NokkelAsync(konto, avbryt).ConfigureAwait(false);
                var svar = await EnAsync(lag, nokkel, frist ?? _frist, avbryt).ConfigureAwait(false);
                if (del is { } d) Tilgang.Sett(konto, d, Tilgangsstatus.Ok);
                return svar;
            }
            catch (GoogleFeil f) { feil = f; }
            finally { _port.Release(); }

            // Nøkkelen kan være trukket tilbake før tiden: hent en ny én gang
            if (feil is { Type: GoogleFeiltype.MaaLoggeInn, Status: 401 } && nokkel != null && !nyNokkel)
            {
                nyNokkel = true;
                _nokler.Forkast(konto, nokkel);
                continue;
            }
            if (feil.Type == GoogleFeiltype.Travel && pause <= 8)
            {
                await _vent(TimeSpan.FromSeconds(pause) + TimeSpan.FromMilliseconds(Random.Shared.Next(0, 500)), avbryt).ConfigureAwait(false);
                pause *= 2;
                continue;
            }
            if (del is { } dd)
            {
                if (feil.Type == GoogleFeiltype.ManglerTilgang) Tilgang.Sett(konto, dd, Tilgangsstatus.Mangler);
                else if (feil.Type == GoogleFeiltype.MaaLoggeInn) Tilgang.Sett(konto, dd, Tilgangsstatus.MaaLoggeInn);
            }
            throw feil;
        }
    }

    private async Task<Svar> EnAsync(Func<HttpRequestMessage> lag, string nokkel, TimeSpan frist, CancellationToken avbryt)
    {
        using var stopp = CancellationTokenSource.CreateLinkedTokenSource(avbryt);
        stopp.CancelAfter(frist);
        HttpResponseMessage svar;
        string tekst;
        try
        {
            using var r = lag();
            r.Headers.Authorization = new AuthenticationHeaderValue("Bearer", nokkel);
            svar = await _http.SendAsync(r, stopp.Token).ConfigureAwait(false);
            tekst = await svar.Content.ReadAsStringAsync(stopp.Token).ConfigureAwait(false);
        }
        catch (OperationCanceledException e) when (!avbryt.IsCancellationRequested)
        {
            throw new GoogleFeil(GoogleFeiltype.UtenNett, "Google svarte ikke i tide. Sjekk nettforbindelsen og prøv igjen.", indre: e);
        }
        catch (Exception e) when (e is HttpRequestException or IOException)
        {
            throw new GoogleFeil(GoogleFeiltype.UtenNett, "Fikk ikke kontakt med Google. Sjekk nettforbindelsen og prøv igjen.", indre: e);
        }
        if (svar.IsSuccessStatusCode) return new Svar(tekst, svar);
        int status = (int)svar.StatusCode;
        svar.Dispose();
        throw Feil(status, tekst);
    }

    private static GoogleFeil Feil(int status, string tekst)
    {
        string raa = tekst.Length > 300 ? tekst[..300] : tekst;
        bool Har(params string[] ord) => ord.Any(o => tekst.Contains(o, StringComparison.OrdinalIgnoreCase));
        if (status == 401) return new(GoogleFeiltype.MaaLoggeInn, "Google-innloggingen har gått ut. Logg inn på nytt for kontoen i Brev på iPhone.", status, raa);
        if (status == 429 || (status == 403 && Har("rateLimitExceeded", "Quota exceeded", "RATE_LIMIT")))
            return new(GoogleFeiltype.Travel, "Google har mye å gjøre akkurat nå. Prøver igjen om litt.", status, raa);
        if (status == 403 && Har("insufficientPermissions", "insufficient authentication scopes", "ACCESS_TOKEN_SCOPE_INSUFFICIENT", "insufficient_scope"))
            return new(GoogleFeiltype.ManglerTilgang, "Kontoen har ikke gitt tilgang til dette hos Google.", status, raa);
        return new(GoogleFeiltype.Server, status switch
        {
            403 => "Google: du har ikke lov til å gjøre dette.",
            404 or 410 => "Google: det finnes ikke lenger.",
            >= 500 => "Google svarer ikke akkurat nå. Prøv igjen om litt.",
            _ => $"Google avviste endringen (HTTP {status}).",
        }, status, raa);
    }
}
