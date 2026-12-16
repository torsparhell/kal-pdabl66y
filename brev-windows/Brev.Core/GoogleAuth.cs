using System.Collections.Concurrent;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace Brev.Core;

/// <summary>
/// OAuth-klienten fra Google Cloud (type «Desktop app»). Ligger IKKE i koden – appen sender den inn
/// (bygges inn fra hemmeligheter på byggeserveren). Google krever «client secret» i nøkkelforespørselen
/// også for skrivebordsklienter.
/// </summary>
public sealed record GoogleClientConfig(string ClientId, string ClientSecret);

/// <summary>Hva som gikk galt i Google-innloggingen.</summary>
public enum GoogleAuthErrorKind
{
    /// <summary>Brukeren avbrøt eller rakk ikke innloggingen.</summary>
    Cancelled,
    /// <summary>Innloggingen har gått ut eller mangler – brukeren må logge inn med Google på nytt.</summary>
    NeedsSignIn,
    /// <summary>Appen er bygget uten Google-klient.</summary>
    NotConfigured,
    /// <summary>Fikk ikke kontakt med Google.</summary>
    Network,
    /// <summary>Google svarte med en feil.</summary>
    Server,
}

/// <summary>Feil fra Google-innloggingen. <see cref="Exception.Message"/> er norsk og kan vises til brukeren.</summary>
public sealed class GoogleAuthException : Exception
{
    public GoogleAuthErrorKind Kind { get; }

    public GoogleAuthException(GoogleAuthErrorKind kind, string message, Exception? inner = null) : base(message, inner)
    {
        Kind = kind;
    }
}

/// <summary>Resultatet av «Logg inn med Google».</summary>
public sealed record GoogleSignInResult(string Email, string RefreshToken, string AccessToken, DateTimeOffset ExpiresAt);

/// <summary>En tilgangsnøkkel og når den går ut.</summary>
public readonly record struct AccessToken(string Token, DateTimeOffset ExpiresAt)
{
    /// <summary>Nøkkelen regnes som utgått ett minutt før tiden, så den ikke går ut midt i en henting.</summary>
    public static readonly TimeSpan Margin = TimeSpan.FromSeconds(60);

    public bool IsUsable(DateTimeOffset now) => !string.IsNullOrEmpty(Token) && ExpiresAt - now > Margin;
}

/// <summary>PKCE (RFC 7636): en tilfeldig «verifier» og SHA-256-avtrykket som sendes til Google.</summary>
public static class Pkce
{
    private const string Tegn = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~";

    /// <summary>Tilfeldig tekst på 43–128 tegn fra tegnene RFC 7636 tillater.</summary>
    public static string CreateVerifier(int length = 64)
    {
        if (length < 43 || length > 128) throw new ArgumentOutOfRangeException(nameof(length));
        return RandomNumberGenerator.GetString(Tegn, length);
    }

    /// <summary>«code_challenge» for metoden S256: base64url(SHA-256(verifier)) uten utfylling.</summary>
    public static string ChallengeFor(string verifier) =>
        Base64Url(SHA256.HashData(Encoding.ASCII.GetBytes(verifier)));

    public static string Base64Url(byte[] data) =>
        Convert.ToBase64String(data).Replace('+', '-').Replace('/', '_').TrimEnd('=');
}

/// <summary>
/// «Logg inn med Google» for skrivebordsapper: OAuth 2.0 med PKCE, og svaret tilbake til en
/// midlertidig adresse på denne maskinen (http://127.0.0.1:port). Appen lagrer bare en
/// «refresh token» i <see cref="ISecretStore"/> – aldri passordet.
/// </summary>
public sealed class GoogleAuth
{
    /// <summary>Full e-posttilgang (IMAP/SMTP) pluss e-postadressen til den som logger inn.</summary>
    public const string Scopes = "https://mail.google.com/ openid email";

    private const string AuthEndpoint = "https://accounts.google.com/o/oauth2/v2/auth";
    private const string TokenEndpoint = "https://oauth2.googleapis.com/token";
    private const string UserInfoEndpoint = "https://openidconnect.googleapis.com/v1/userinfo";

    private const string UtgåttTekst = "Google-innloggingen har gått ut. Logg inn med Google på nytt for denne kontoen.";

    private readonly GoogleClientConfig _config;
    private readonly ISecretStore _secrets;
    private readonly HttpClient _http;
    private readonly Func<DateTimeOffset> _now;
    private readonly ConcurrentDictionary<Guid, AccessToken> _cache = new();
    private readonly ConcurrentDictionary<Guid, SemaphoreSlim> _refreshLocks = new();

    /// <summary>Hvor lenge appen venter på at brukeren fullfører innloggingen i nettleseren.</summary>
    public TimeSpan SignInTimeout { get; set; } = TimeSpan.FromMinutes(5);

    /// <param name="http">Valgfri HttpClient (tester sender inn en som ikke bruker nettet).</param>
    /// <param name="clock">Valgfri klokke (til tester).</param>
    public GoogleAuth(GoogleClientConfig config, ISecretStore secrets, HttpClient? http = null, Func<DateTimeOffset>? clock = null)
    {
        _config = config ?? throw new ArgumentNullException(nameof(config));
        _secrets = secrets ?? throw new ArgumentNullException(nameof(secrets));
        _http = http ?? new HttpClient { Timeout = TimeSpan.FromSeconds(20) };
        _now = clock ?? (() => DateTimeOffset.UtcNow);
    }

    /// <summary>
    /// Kontosynk (16.12.2026): gir en kort tilgangsnøkkel fra serveren for kontoer som ikke har egen Google-innlogging
    /// på denne maskinen (hentet fra iPhone). Null = kontoen har ingen innlogging på serveren heller.
    /// </summary>
    public Func<Guid, CancellationToken, Task<AccessToken?>>? ServerTilgang { get; set; }

    /// <summary>Kontoen logger inn via serveren (settes av appen for kontoer hentet med kontosynk).</summary>
    public Func<Guid, bool>? BrukerServer { get; set; }

    /// <summary>Appen er bygget med Google-klient, så «Logg inn med Google» kan brukes.</summary>
    public bool IsConfigured => !string.IsNullOrWhiteSpace(_config.ClientId);

    // ---- Innlogging ----

    /// <summary>Adressen nettleseren åpnes med.</summary>
    public static Uri BuildAuthorizationUri(string clientId, string redirectUri, string codeChallenge, string state, string? loginHint)
    {
        var fields = new List<KeyValuePair<string, string>>
        {
            new("client_id", clientId),
            new("redirect_uri", redirectUri),
            new("response_type", "code"),
            new("scope", Scopes),
            new("code_challenge", codeChallenge),
            new("code_challenge_method", "S256"),
            new("state", state),
            new("access_type", "offline"),
            new("include_granted_scopes", "true"),
            new("prompt", "consent"),
        };
        if (!string.IsNullOrWhiteSpace(loginHint)) fields.Add(new("login_hint", loginHint));
        return new Uri(AuthEndpoint + "?" + FormEncode(fields));
    }

    /// <summary>
    /// Åpner Googles innloggingsside i nettleseren og venter på svaret. Lagrer ingenting – kall
    /// <see cref="Remember"/> når kontoen er opprettet.
    /// </summary>
    /// <param name="openBrowser">Åpner adressen i systemets nettleser (appen leverer denne).</param>
    /// <param name="loginHint">E-postadressen som foreslås i innloggingen, hvis kjent.</param>
    public async Task<GoogleSignInResult> SignInAsync(Func<Uri, Task> openBrowser, string? loginHint = null, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(openBrowser);
        RequireConfigured();

        var verifier = Pkce.CreateVerifier();
        var challenge = Pkce.ChallengeFor(verifier);
        var state = Pkce.Base64Url(RandomNumberGenerator.GetBytes(24));

        var (listener, redirectUri) = StartLoopbackListener();
        string code;
        try
        {
            await openBrowser(BuildAuthorizationUri(_config.ClientId, redirectUri, challenge, state, loginHint)).ConfigureAwait(false);
            code = await WaitForCodeAsync(listener, state, cancellationToken).ConfigureAwait(false);
        }
        finally
        {
            try { listener.Close(); } catch (Exception) { /* allerede lukket */ }
        }

        var tokens = await TokenRequestAsync(new List<KeyValuePair<string, string>>
        {
            new("client_id", _config.ClientId),
            new("client_secret", _config.ClientSecret),
            new("code", code),
            new("code_verifier", verifier),
            new("grant_type", "authorization_code"),
            new("redirect_uri", redirectUri),
        }, cancellationToken).ConfigureAwait(false);

        if (string.IsNullOrEmpty(tokens.RefreshToken) || string.IsNullOrEmpty(tokens.AccessToken))
            throw new GoogleAuthException(GoogleAuthErrorKind.Server, "Google svarte ikke som forventet. Prøv å logge inn på nytt.");

        var email = await FetchEmailAsync(tokens.AccessToken, cancellationToken).ConfigureAwait(false);
        return new GoogleSignInResult(email, tokens.RefreshToken, tokens.AccessToken, _now().AddSeconds(tokens.ExpiresIn));
    }

    /// <summary>
    /// Lagrer innloggingen for kontoen: «refresh token» i det trygge lageret, og den ferske
    /// tilgangsnøkkelen i minnet så første henting går rett på.
    /// </summary>
    public void Remember(Guid accountId, GoogleSignInResult result)
    {
        ArgumentNullException.ThrowIfNull(result);
        _secrets.Set(SecretKeys.GoogleRefreshToken(accountId), result.RefreshToken);
        _cache[accountId] = new AccessToken(result.AccessToken, result.ExpiresAt);
    }

    /// <summary>Glemmer innloggingen for kontoen (når kontoen fjernes).</summary>
    public void Forget(Guid accountId)
    {
        _cache.TryRemove(accountId, out _);
        _secrets.Delete(SecretKeys.GoogleRefreshToken(accountId));
    }

    /// <summary>Kaster tilgangsnøkkelen i minnet, så neste kall henter en ny (brukes når serveren avviser den).</summary>
    public void InvalidateAccessToken(Guid accountId) => _cache.TryRemove(accountId, out _);

    /// <summary>Kontoen har en lagret Google-innlogging.</summary>
    public bool HasSignIn(Guid accountId) =>
        !string.IsNullOrEmpty(_secrets.Get(SecretKeys.GoogleRefreshToken(accountId)))
        || (ServerTilgang != null && BrukerServer?.Invoke(accountId) == true);

    // ---- Tilgangsnøkkel (fornyes automatisk) ----

    /// <summary>En gyldig tilgangsnøkkel for kontoen. Fornyes med «refresh token» når den er utgått.</summary>
    public async Task<string> GetAccessTokenAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        if (_cache.TryGetValue(accountId, out var cached) && cached.IsUsable(_now())) return cached.Token;

        var gate = _refreshLocks.GetOrAdd(accountId, _ => new SemaphoreSlim(1, 1));
        await gate.WaitAsync(cancellationToken).ConfigureAwait(false);
        try
        {
            // En annen henting kan ha fornyet nøkkelen mens vi ventet
            if (_cache.TryGetValue(accountId, out cached) && cached.IsUsable(_now())) return cached.Token;

            var refresh = _secrets.Get(SecretKeys.GoogleRefreshToken(accountId));
            if (string.IsNullOrEmpty(refresh) && ServerTilgang != null && BrukerServer?.Invoke(accountId) == true)
            {
                // Hentet fra iPhone: Google-nøkkelen ligger bare på serveren, som gir en nøkkel for én time om gangen
                var fraServer = await ServerTilgang(accountId, cancellationToken).ConfigureAwait(false);
                if (fraServer is not AccessToken nokkel || string.IsNullOrEmpty(nokkel.Token))
                    throw new GoogleAuthException(GoogleAuthErrorKind.NeedsSignIn,
                        "Kontoen har ingen Google-innlogging på serveren. Åpne Brev på iPhone med Ekte push slått på, så hentes den.");
                _cache[accountId] = nokkel;
                return nokkel.Token;
            }

            RequireConfigured();
            if (string.IsNullOrEmpty(refresh)) throw new GoogleAuthException(GoogleAuthErrorKind.NeedsSignIn, UtgåttTekst);

            var tokens = await TokenRequestAsync(new List<KeyValuePair<string, string>>
            {
                new("client_id", _config.ClientId),
                new("client_secret", _config.ClientSecret),
                new("refresh_token", refresh),
                new("grant_type", "refresh_token"),
            }, cancellationToken).ConfigureAwait(false);

            if (string.IsNullOrEmpty(tokens.AccessToken)) throw new GoogleAuthException(GoogleAuthErrorKind.NeedsSignIn, UtgåttTekst);
            _cache[accountId] = new AccessToken(tokens.AccessToken, _now().AddSeconds(tokens.ExpiresIn));
            return tokens.AccessToken;
        }
        finally
        {
            gate.Release();
        }
    }

    // ---- Svaret fra nettleseren ----

    /// <summary>Starter en lytter på en ledig port på 127.0.0.1 og gir tilbake adressen Google skal svare til.</summary>
    private static (HttpListener Listener, string RedirectUri) StartLoopbackListener()
    {
        Exception? last = null;
        // Porten kan i sjeldne tilfeller bli tatt mellom vi fant den og vi lytter – prøv noen ganger
        for (var attempt = 0; attempt < 5; attempt++)
        {
            var port = FindFreePort();
            var redirect = $"http://127.0.0.1:{port}";
            var listener = new HttpListener();
            listener.Prefixes.Add(redirect + "/");
            try
            {
                listener.Start();
                return (listener, redirect);
            }
            catch (Exception ex) when (ex is HttpListenerException or SocketException or InvalidOperationException)
            {
                last = ex;
                try { listener.Close(); } catch (Exception) { /* ikke startet */ }
            }
        }
        throw new GoogleAuthException(GoogleAuthErrorKind.Network,
            "Brev fikk ikke åpnet en lokal port for å ta imot svaret fra Google. Prøv igjen, og sjekk at en brannmur eller et sikkerhetsprogram ikke blokkerer Brev.", last);
    }

    private static int FindFreePort()
    {
        var probe = new TcpListener(IPAddress.Loopback, 0);
        probe.Start();
        try { return ((IPEndPoint)probe.LocalEndpoint).Port; }
        finally { probe.Stop(); }
    }

    private async Task<string> WaitForCodeAsync(HttpListener listener, string expectedState, CancellationToken cancellationToken)
    {
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeout.CancelAfter(SignInTimeout);
        var cancelled = new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);
        using var registration = timeout.Token.Register(() => cancelled.TrySetResult(true));

        while (true)
        {
            var next = listener.GetContextAsync();
            var done = await Task.WhenAny(next, cancelled.Task).ConfigureAwait(false);
            if (done != next)
            {
                // Lytteren lukkes av den som kalte oss; sørg for at den ventende oppgaven ikke gir en ubehandlet feil
                _ = next.ContinueWith(t => _ = t.Exception, TaskScheduler.Default);
                cancellationToken.ThrowIfCancellationRequested();
                throw new GoogleAuthException(GoogleAuthErrorKind.Cancelled,
                    "Innloggingen ble ikke fullført i tide. Trykk «Logg inn med Google» for å prøve igjen.");
            }

            HttpListenerContext context;
            try
            {
                context = await next.ConfigureAwait(false);
            }
            catch (Exception ex) when (ex is HttpListenerException or ObjectDisposedException or InvalidOperationException)
            {
                throw new GoogleAuthException(GoogleAuthErrorKind.Cancelled, "Innloggingen ble avbrutt. Prøv å logge inn på nytt.", ex);
            }

            var query = ParseQuery(context.Request.Url?.Query);
            query.TryGetValue("state", out var state);
            query.TryGetValue("code", out var code);
            query.TryGetValue("error", out var error);

            // Nettlesere spør ofte etter /favicon.ico o.l. – det er ikke svaret vi venter på
            if (string.IsNullOrEmpty(code) && string.IsNullOrEmpty(error))
            {
                await RespondAsync(context, 404, "Ikke funnet", "Denne adressen brukes bare til innlogging i Brev.").ConfigureAwait(false);
                continue;
            }

            if (!string.Equals(state, expectedState, StringComparison.Ordinal))
            {
                await RespondAsync(context, 400, "Innloggingen kunne ikke bekreftes",
                    "Svaret hørte ikke til denne innloggingen. Gå tilbake til Brev og prøv på nytt.").ConfigureAwait(false);
                continue;
            }

            if (!string.IsNullOrEmpty(error))
            {
                await RespondAsync(context, 200, "Innloggingen ble avbrutt", "Du kan lukke denne fanen og gå tilbake til Brev.").ConfigureAwait(false);
                if (error == "access_denied")
                    throw new GoogleAuthException(GoogleAuthErrorKind.Cancelled, "Innloggingen ble avbrutt.");
                throw new GoogleAuthException(GoogleAuthErrorKind.Server, $"Google avviste innloggingen ({error}). Prøv å logge inn på nytt.");
            }

            await RespondAsync(context, 200, "Du er logget inn", "Du kan lukke denne fanen og gå tilbake til Brev.").ConfigureAwait(false);
            return code!;
        }
    }

    private static async Task RespondAsync(HttpListenerContext context, int status, string title, string text)
    {
        try
        {
            var html = "<!doctype html><html lang=\"nb\"><head><meta charset=\"utf-8\"><title>Brev</title></head>"
                + "<body style=\"font-family: 'Segoe UI', sans-serif; margin: 15vh auto; max-width: 28em; text-align: center\">"
                + "<h2>" + WebUtility.HtmlEncode(title) + "</h2><p>" + WebUtility.HtmlEncode(text) + "</p></body></html>";
            var bytes = Encoding.UTF8.GetBytes(html);
            context.Response.StatusCode = status;
            context.Response.ContentType = "text/html; charset=utf-8";
            context.Response.ContentLength64 = bytes.Length;
            await context.Response.OutputStream.WriteAsync(bytes).ConfigureAwait(false);
            context.Response.Close();
        }
        catch (Exception)
        {
            // Nettleseren lukket forbindelsen – svaret til brukeren er ikke viktig for innloggingen
        }
    }

    /// <summary>Leser «?a=b&amp;c=d» til en ordbok.</summary>
    internal static Dictionary<string, string> ParseQuery(string? query)
    {
        var result = new Dictionary<string, string>(StringComparer.Ordinal);
        if (string.IsNullOrEmpty(query)) return result;
        foreach (var pair in query.TrimStart('?').Split('&', StringSplitOptions.RemoveEmptyEntries))
        {
            var index = pair.IndexOf('=');
            var name = index < 0 ? pair : pair[..index];
            var value = index < 0 ? "" : pair[(index + 1)..];
            result[WebUtility.UrlDecode(name)] = WebUtility.UrlDecode(value);
        }
        return result;
    }

    // ---- Nettverk ----

    private sealed record TokenResponse(string? AccessToken, string? RefreshToken, double ExpiresIn);

    private async Task<TokenResponse> TokenRequestAsync(List<KeyValuePair<string, string>> fields, CancellationToken cancellationToken)
    {
        string body;
        try
        {
            using var request = new HttpRequestMessage(HttpMethod.Post, TokenEndpoint)
            {
                Content = new StringContent(FormEncode(fields), Encoding.UTF8, "application/x-www-form-urlencoded"),
            };
            using var response = await _http.SendAsync(request, cancellationToken).ConfigureAwait(false);
            body = await response.Content.ReadAsStringAsync(cancellationToken).ConfigureAwait(false);
        }
        catch (Exception ex) when (ex is HttpRequestException || (ex is TaskCanceledException && !cancellationToken.IsCancellationRequested))
        {
            throw new GoogleAuthException(GoogleAuthErrorKind.Network,
                "Fikk ikke kontakt med Google. Sjekk nettforbindelsen og prøv igjen.", ex);
        }

        try
        {
            using var json = JsonDocument.Parse(body);
            var root = json.RootElement;
            var error = ReadString(root, "error");
            if (error != null)
            {
                // invalid_grant = innloggingen er trukket tilbake eller utløpt
                if (error == "invalid_grant") throw new GoogleAuthException(GoogleAuthErrorKind.NeedsSignIn, UtgåttTekst);
                var description = ReadString(root, "error_description") ?? error;
                throw new GoogleAuthException(GoogleAuthErrorKind.Server,
                    $"Google avviste innloggingen: {description}. Prøv å logge inn med Google på nytt.");
            }
            var expires = root.TryGetProperty("expires_in", out var e) && e.ValueKind == JsonValueKind.Number ? e.GetDouble() : 3000;
            return new TokenResponse(ReadString(root, "access_token"), ReadString(root, "refresh_token"), expires);
        }
        catch (JsonException ex)
        {
            throw new GoogleAuthException(GoogleAuthErrorKind.Server, "Google svarte ikke som forventet. Prøv å logge inn på nytt.", ex);
        }
    }

    private async Task<string> FetchEmailAsync(string accessToken, CancellationToken cancellationToken)
    {
        try
        {
            using var request = new HttpRequestMessage(HttpMethod.Get, UserInfoEndpoint);
            request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
            using var response = await _http.SendAsync(request, cancellationToken).ConfigureAwait(false);
            var body = await response.Content.ReadAsStringAsync(cancellationToken).ConfigureAwait(false);
            using var json = JsonDocument.Parse(body);
            var email = ReadString(json.RootElement, "email");
            if (!string.IsNullOrWhiteSpace(email)) return email;
        }
        catch (Exception ex) when (ex is HttpRequestException || (ex is TaskCanceledException && !cancellationToken.IsCancellationRequested))
        {
            throw new GoogleAuthException(GoogleAuthErrorKind.Network,
                "Fikk ikke kontakt med Google. Sjekk nettforbindelsen og prøv igjen.", ex);
        }
        catch (JsonException)
        {
            // faller ned til feilen under
        }
        throw new GoogleAuthException(GoogleAuthErrorKind.Server,
            "Google oppga ikke e-postadressen for kontoen. Prøv å logge inn på nytt.");
    }

    private static string? ReadString(JsonElement root, string name) =>
        root.ValueKind == JsonValueKind.Object && root.TryGetProperty(name, out var value) && value.ValueKind == JsonValueKind.String
            ? value.GetString()
            : null;

    private static string FormEncode(IEnumerable<KeyValuePair<string, string>> fields) =>
        string.Join("&", fields.Select(f => Uri.EscapeDataString(f.Key) + "=" + Uri.EscapeDataString(f.Value)));

    private void RequireConfigured()
    {
        if (!IsConfigured)
            throw new GoogleAuthException(GoogleAuthErrorKind.NotConfigured,
                "Denne utgaven av Brev er bygget uten Google-innlogging, så Gmail-kontoer kan ikke brukes. Installer en nyere utgave av Brev.");
    }
}
