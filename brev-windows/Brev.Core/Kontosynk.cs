using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;
using Felles.Core;

namespace Brev.Core;

/// <summary>Hva som gikk galt i kontosynken.</summary>
public enum KontosynkFeilType
{
    /// <summary>Ikke logget inn, eller innloggingen har gått ut – må logge inn på nytt.</summary>
    MaLoggeInn,
    /// <summary>Feil e-post eller passord.</summary>
    FeilPassord,
    /// <summary>Passordet var riktig; koden fra kode-appen mangler (<see cref="Kontosynk.BekreftKodeAsync"/>).</summary>
    KreverKode,
    /// <summary>Koden var feil.</summary>
    FeilKode,
    /// <summary>Fikk ikke kontakt med serveren.</summary>
    Nett,
    /// <summary>Serveren svarte med en feil.</summary>
    Server,
}

/// <summary>Feil fra kontosynken. <see cref="Exception.Message"/> er norsk og kan vises.</summary>
public sealed class KontosynkException : Exception
{
    public KontosynkFeilType Type { get; }
    /// <summary>HTTP-koden fra serveren (0 når det ikke kom noe svar).</summary>
    public int Kode { get; }

    public KontosynkException(KontosynkFeilType type, string melding, int kode = 0, Exception? inner = null) : base(melding, inner)
    {
        Type = type;
        Kode = kode;
    }
}

/// <summary>En konto slik den ligger på serveren (tabellen brev_push_kontoer, fylt av Ekte push på iPhone).</summary>
public sealed record ServerKonto
{
    [JsonPropertyName("konto_id")] public Guid KontoId { get; init; }
    [JsonPropertyName("etikett")] public string? Etikett { get; init; }
    [JsonPropertyName("epost")] public string? Epost { get; init; }
    [JsonPropertyName("type")] public string? Type { get; init; }
    [JsonPropertyName("imap_host")] public string? ImapHost { get; init; }
    [JsonPropertyName("imap_port")] public int? ImapPort { get; init; }
    [JsonPropertyName("smtp_host")] public string? SmtpHost { get; init; }
    [JsonPropertyName("smtp_port")] public int? SmtpPort { get; init; }
    [JsonPropertyName("brukernavn")] public string? Brukernavn { get; init; }
    [JsonPropertyName("visningsnavn")] public string? Visningsnavn { get; init; }
    [JsonPropertyName("farge")] public int? Farge { get; init; }
    /// <summary>IMAP-passordet (aldri for Gmail – der ligger Google-nøkkelen bare på serveren).</summary>
    [JsonPropertyName("passord")] public string? Passord { get; init; }
    /// <summary>Skjul dubletter i innboksen (som hideInbox på iPhone/Mac).</summary>
    [JsonPropertyName("skjul_innboks")] public bool? SkjulInnboks { get; init; }

    [JsonIgnore] public bool ErGmail => string.Equals(Type, "gmail", StringComparison.OrdinalIgnoreCase);
}

/// <summary>Resultatet av å slå sammen kontolista her med lista på serveren.</summary>
public sealed record SynkResultat(
    IReadOnlyList<Account> Kontoer,
    IReadOnlyList<Guid> LagtTil,
    IReadOnlyList<Guid> Fjernet,
    IReadOnlyDictionary<Guid, string> Passord)
{
    /// <summary>Noe er lagt til eller fjernet (endringer i navn og servere teller ikke).</summary>
    public bool Endret => LagtTil.Count > 0 || Fjernet.Count > 0;
}

/// <summary>
/// Kontosynk (Tor 16.12.2026): Brev for Windows henter kontolista fra serveren, der Ekte push på iPhone allerede
/// har lagt kontoene og innloggingene (kryptert i Supabase Vault). Innloggingen er den samme som gjørelista
/// (Supabase, e-post og passord); bare den fornybare nøkkelen lagres her, i <see cref="ISecretStore"/>.
/// IMAP-passord hentes ned og lagres i Windows' egen passordlås; Google-nøkkelen forlater aldri serveren –
/// Gmail får en tilgangsnøkkel for én time om gangen fra Edge-funksjonen brev-google-tilgang.
/// </summary>
public sealed class Kontosynk
{
    public const string Adresse = "https://oqdjxiokzjepznvhbvkn.supabase.co";
    /// <summary>Den publiserbare nøkkelen (laget for å ligge i apper; samme som iPhone-appen).</summary>
    public const string Nokkel = "sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH";

    private const string RefreshNokkel = "brev.supabase.refresh";
    private const string EpostNokkel = "brev.supabase.epost";

    private readonly ISecretStore _secrets;
    private readonly HttpClient _http;
    private readonly Func<DateTimeOffset> _now;
    private readonly SemaphoreSlim _laas = new(1, 1);
    private AccessToken _tilgang;
    private readonly HttpClient _langHttp;
    /// <summary>Passordet er godtatt, koden mangler. Bare i minnet: lagres aldri, og brukes aldri til å hente noe.</summary>
    private Halv? _halv;

    private sealed record Halv(string Tilgang, IReadOnlyList<string> Faktorer, string? Epost);

    public Kontosynk(ISecretStore secrets, HttpClient? http = null, Func<DateTimeOffset>? clock = null)
    {
        _secrets = secrets ?? throw new ArgumentNullException(nameof(secrets));
        _http = http ?? new HttpClient { Timeout = TimeSpan.FromSeconds(20) };
        // Claude (Opus) bruker 10–40 sekunder på «Hva gjør vi med denne?» – egen klient med lengre ventetid
        _langHttp = http ?? new HttpClient { Timeout = TimeSpan.FromSeconds(120) };
        _now = clock ?? (() => DateTimeOffset.UtcNow);
    }

    /// <summary>Logget inn (har en lagret innlogging – den kan likevel ha gått ut).</summary>
    public bool ErInnlogget => !string.IsNullOrEmpty(_secrets.Get(RefreshNokkel));

    /// <summary>E-posten det er logget inn med, eller null.</summary>
    public string? InnloggetSom => ErInnlogget ? _secrets.Get(EpostNokkel) : null;

    // ---- Innlogging ----

    /// <summary>Passordet er godtatt (eller en lagret innlogging må bekreftes), og koden fra kode-appen mangler.</summary>
    public bool VenterPaaKode => _halv != null;

    /// <summary>
    /// Logger inn med samme e-post og passord som i Gjøreliste. Passordet lagres ikke. Har kontoen kode-app, kastes
    /// <see cref="KontosynkFeilType.KreverKode"/>, og ingenting er lagret før <see cref="BekreftKodeAsync"/>.
    /// </summary>
    public async Task LoggInnAsync(string epost, string passord, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(epost) || string.IsNullOrEmpty(passord))
            throw new KontosynkException(KontosynkFeilType.FeilPassord, "Skriv inn både e-post og passord.");
        var body = JsonSerializer.Serialize(new Dictionary<string, string> { ["email"] = epost.Trim(), ["password"] = passord });
        await TokenAsync("password", body, ct).ConfigureAwait(false);
    }

    /// <summary>Fullfører innloggingen med den sekssifrede koden.</summary>
    public async Task BekreftKodeAsync(string kode, CancellationToken ct = default)
    {
        var halv = _halv ?? throw new KontosynkException(KontosynkFeilType.MaLoggeInn, Tofaktor.Utgatt);
        int status = 0;
        string tekst = "";
        foreach (var faktor in halv.Faktorer)
        {
            (status, tekst) = await AuthAsync(Tofaktor.UtfordringSti(faktor), "{}", halv.Tilgang, ct).ConfigureAwait(false);
            if (status is < 200 or >= 300) break;
            var utfordring = Tofaktor.UtfordringId(tekst)
                ?? throw new KontosynkException(KontosynkFeilType.Server, "Serveren svarte ikke som forventet. Prøv igjen.", status);
            (status, tekst) = await AuthAsync(Tofaktor.BekreftSti(faktor), Tofaktor.KodeInnhold(utfordring, kode), halv.Tilgang, ct).ConfigureAwait(false);
            if (status is not (400 or 422)) break; // 422: koden passet ikke. Den kan høre til en annen kode-app på kontoen.
        }
        if (_halv != halv) throw new KontosynkException(KontosynkFeilType.MaLoggeInn, "Logg inn for å hente kontoene dine."); // gått tilbake imens
        if (status is >= 200 and < 300)
        {
            TaImot(tekst, status, halv.Epost);
            return;
        }
        if (status is 401 or 403 or 404)
        {
            _halv = null;
            throw new KontosynkException(KontosynkFeilType.MaLoggeInn, Tofaktor.Utgatt, status);
        }
        if (status is 400 or 422) throw new KontosynkException(KontosynkFeilType.FeilKode, Tofaktor.FeilKode, status);
        if (status == 429) throw new KontosynkException(KontosynkFeilType.FeilKode, Tofaktor.ForMange, status);
        throw new KontosynkException(KontosynkFeilType.Server, $"Serveren svarte med feil {status}. Prøv igjen litt senere.", status);
    }

    /// <summary>«Tilbake» fra koden: den halve innloggingen glemmes her, og serveren får beskjed i bakgrunnen.</summary>
    public void AvbrytKode()
    {
        if (_halv is not { } halv) return;
        _halv = null;
        _ = Avslutt();

        async Task Avslutt()
        {
            try { await AuthAsync("auth/v1/logout?scope=local", "{}", halv.Tilgang, CancellationToken.None).ConfigureAwait(false); }
            catch (Exception) { /* glemt her uansett */ }
        }
    }

    /// <summary>Glemmer innloggingen på denne maskinen (kontoene som er hentet, blir liggende).</summary>
    public void LoggUt()
    {
        _halv = null;
        _tilgang = default;
        _secrets.Delete(RefreshNokkel);
        _secrets.Delete(EpostNokkel);
    }

    /// <summary>Ett kall til innloggingstjenesten.</summary>
    private async Task<(int Status, string Tekst)> AuthAsync(string sti, string body, string? tilgang, CancellationToken ct)
    {
        try
        {
            using var req = new HttpRequestMessage(HttpMethod.Post, Adresse + "/" + sti)
            {
                Content = new StringContent(body, Encoding.UTF8, "application/json"),
            };
            req.Headers.Add("apikey", Nokkel);
            if (tilgang != null) req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", tilgang);
            using var svar = await _http.SendAsync(req, ct).ConfigureAwait(false);
            return ((int)svar.StatusCode, await svar.Content.ReadAsStringAsync(ct).ConfigureAwait(false));
        }
        catch (Exception ex) when (ex is HttpRequestException || (ex is TaskCanceledException && !ct.IsCancellationRequested))
        {
            throw new KontosynkException(KontosynkFeilType.Nett, "Fikk ikke kontakt med serveren. Sjekk nettforbindelsen og prøv igjen.", 0, ex);
        }
    }

    private async Task TokenAsync(string grantType, string body, CancellationToken ct)
    {
        var (status, tekst) = await AuthAsync("auth/v1/token?grant_type=" + grantType, body, null, ct).ConfigureAwait(false);
        if (status == 400 || status == 401 || status == 403)
        {
            if (grantType == "password")
                throw new KontosynkException(KontosynkFeilType.FeilPassord, "Feil e-post eller passord. Bruk det samme som i Gjøreliste.", status);
            LoggUt();
            throw new KontosynkException(KontosynkFeilType.MaLoggeInn, "Innloggingen har gått ut. Logg inn på nytt for å hente kontoene.", status);
        }
        if (status < 200 || status >= 300)
            throw new KontosynkException(KontosynkFeilType.Server, $"Serveren svarte med feil {status}. Prøv igjen litt senere.", status);
        TaImot(tekst, status, null);
    }

    /// <summary>Tar i bruk og lagrer et token-svar, men bare når innloggingen er ferdig (bekreftet, eller konto uten kode-app).</summary>
    private void TaImot(string tekst, int status, string? kjentEpost)
    {
        try
        {
            using var json = JsonDocument.Parse(tekst);
            var rot = json.RootElement;
            var tilgang = Les(rot, "access_token");
            var fornying = Les(rot, "refresh_token");
            if (string.IsNullOrEmpty(tilgang) || string.IsNullOrEmpty(fornying))
                throw new KontosynkException(KontosynkFeilType.Server, "Serveren svarte ikke som forventet. Prøv igjen.", status);
            var konto = (rot.TryGetProperty("user", out var bruker) ? Les(bruker, "email") : null) ?? kjentEpost;
            var mangler = Tofaktor.Mangler(rot);
            if (mangler.Count > 0)
            {
                // Også en lagret innlogging uten kode: den glemmes, og appen spør etter koden. Kontoene som er hentet, blir liggende.
                LoggUt();
                _halv = new Halv(tilgang, mangler, konto);
                throw new KontosynkException(KontosynkFeilType.KreverKode, Tofaktor.SkrivKoden);
            }
            _halv = null;
            var sekunder = rot.TryGetProperty("expires_in", out var e) && e.ValueKind == JsonValueKind.Number ? e.GetDouble() : 3600;
            _tilgang = new AccessToken(tilgang, _now().AddSeconds(sekunder));
            // Supabase bytter fornyingsnøkkel hver gang – den nye må lagres, ellers er innloggingen borte neste gang
            _secrets.Set(RefreshNokkel, fornying);
            if (konto != null) _secrets.Set(EpostNokkel, konto);
        }
        catch (JsonException ex)
        {
            throw new KontosynkException(KontosynkFeilType.Server, "Serveren svarte ikke som forventet. Prøv igjen.", status, ex);
        }
    }

    /// <summary>Tilgangsnøkkelen for feilloggen (app_feil.fra_eier, 21.12.2026): null når ikke innlogget eller uten nett.</summary>
    public async Task<string?> TilgangEllerNullAsync(CancellationToken ct = default)
    {
        if (!ErInnlogget) return null;
        try { return await TilgangAsync(ct).ConfigureAwait(false); }
        catch (Exception) { return null; }
    }

    /// <summary>Gyldig tilgangsnøkkel til serveren, fornyet ved behov.</summary>
    private async Task<string> TilgangAsync(CancellationToken ct)
    {
        if (_tilgang.IsUsable(_now())) return _tilgang.Token;
        await _laas.WaitAsync(ct).ConfigureAwait(false);
        try
        {
            if (_tilgang.IsUsable(_now())) return _tilgang.Token;
            var fornying = _secrets.Get(RefreshNokkel);
            if (string.IsNullOrEmpty(fornying))
                throw new KontosynkException(KontosynkFeilType.MaLoggeInn, "Logg inn for å hente kontoene dine.");
            var body = JsonSerializer.Serialize(new Dictionary<string, string> { ["refresh_token"] = fornying });
            await TokenAsync("refresh_token", body, ct).ConfigureAwait(false);
            return _tilgang.Token;
        }
        finally
        {
            _laas.Release();
        }
    }

    // ---- Henting ----

    /// <summary>Kontolista på serveren (med IMAP-passordene).</summary>
    public async Task<IReadOnlyList<ServerKonto>> HentKontoerAsync(CancellationToken ct = default)
    {
        var tekst = await PostAsync("/rest/v1/rpc/brev_kontoer_synk", "{}", ct).ConfigureAwait(false);
        try
        {
            return JsonSerializer.Deserialize<List<ServerKonto>>(tekst) ?? new List<ServerKonto>();
        }
        catch (JsonException ex)
        {
            throw new KontosynkException(KontosynkFeilType.Server, "Kontolista fra serveren kunne ikke leses.", 200, ex);
        }
    }

    /// <summary>Kort Google-tilgangsnøkkel for en Gmail-konto hentet fra serveren. Null når kontoen ikke har innlogging der.</summary>
    public async Task<AccessToken?> GoogleTilgangAsync(Guid kontoId, CancellationToken ct = default)
    {
        string tekst;
        try
        {
            tekst = await PostAsync("/functions/v1/brev-google-tilgang",
                JsonSerializer.Serialize(new Dictionary<string, string> { ["konto_id"] = kontoId.ToString("D") }), ct).ConfigureAwait(false);
        }
        catch (KontosynkException ex) when (ex.Kode == 404)
        {
            return null;
        }
        catch (KontosynkException ex) when (ex.Kode == 401 && ex.Type == KontosynkFeilType.Server && ex.Message.Contains("Google", StringComparison.Ordinal))
        {
            // Google har trukket tilbake innloggingen på iPhone
            throw new GoogleAuthException(GoogleAuthErrorKind.NeedsSignIn, ex.Message, ex);
        }
        catch (KontosynkException ex) when (ex.Type == KontosynkFeilType.Nett)
        {
            throw new GoogleAuthException(GoogleAuthErrorKind.Network, ex.Message, ex);
        }
        catch (KontosynkException ex) when (ex.Type is KontosynkFeilType.MaLoggeInn or KontosynkFeilType.KreverKode)
        {
            throw new GoogleAuthException(GoogleAuthErrorKind.NeedsSignIn,
                "Brev er ikke logget inn for å hente kontoene. Logg inn under Kontoer i Innstillinger.", ex);
        }
        catch (KontosynkException ex)
        {
            throw new GoogleAuthException(GoogleAuthErrorKind.Server, ex.Message, ex);
        }

        using var json = JsonDocument.Parse(tekst);
        var token = Les(json.RootElement, "access_token");
        if (string.IsNullOrEmpty(token)) return null;
        var sekunder = json.RootElement.TryGetProperty("expires_in", out var e) && e.ValueKind == JsonValueKind.Number ? e.GetDouble() : 3000;
        return new AccessToken(token, _now().AddSeconds(sekunder));
    }

    private Task<string> PostAsync(string sti, string body, CancellationToken ct) => KallAsync(HttpMethod.Post, sti, body, ct);

    // ---- Åpne kall for det appen trenger utover de ferdige metodene (22.12.2026: Send senere, Fiken, kalender, forslag) ----

    /// <summary>Kaller en databasefunksjon (rpc) med innloggingen til Tor. Gir svaret som JSON-tekst.</summary>
    public Task<string> RpcAsync(string navn, System.Text.Json.Nodes.JsonObject argumenter, CancellationToken ct = default) =>
        PostAsync("/rest/v1/rpc/" + navn, argumenter.ToJsonString(), ct);

    /// <summary>Kaller en Edge-funksjon (lang ventetid – flere av dem spør Claude). Gir svaret som JSON-tekst.</summary>
    public Task<string> FunksjonAsync(string navn, System.Text.Json.Nodes.JsonObject innhold, CancellationToken ct = default) =>
        KallAsync(HttpMethod.Post, "/functions/v1/" + navn, innhold.ToJsonString(), ct, lang: true);

    /// <summary>Leser rader (sti = «tabell?select=…» med PostgREST-filtre). Gir svaret som JSON-tekst.</summary>
    public Task<string> RestHentAsync(string sti, CancellationToken ct = default) =>
        KallAsync(HttpMethod.Get, "/rest/v1/" + sti, null, ct);

    /// <summary>Legger inn eller oppdaterer én rad (upsert på primærnøkkelen). Gir raden som JSON-tekst.</summary>
    public Task<string> RestLagreAsync(string tabell, System.Text.Json.Nodes.JsonObject rad, CancellationToken ct = default) =>
        KallAsync(HttpMethod.Post, "/rest/v1/" + tabell, rad.ToJsonString(), ct, prefer: "return=representation,resolution=merge-duplicates");

    // ---- «Send senere» (brev_planlagt, som iPhone/Mac): serveren sender e-posten når tiden kommer ----

    /// <summary>
    /// Laster opp e-posten til brev_planlagt. <paramref name="id"/> velges her på PC-en, så Brev kan slå opp raden
    /// etterpå når svaret ble borte på veien (ellers kunne e-posten bli sendt to ganger).
    /// </summary>
    public async Task<Guid> PlanleggAsync(Guid id, Guid konto, DateTimeOffset sendes, string smtpHost, int smtpPort, string fra,
        IEnumerable<string> mottakere, string raa, string? messageId, string emne, bool lagreSendt, CancellationToken ct = default)
    {
        var liste = new System.Text.Json.Nodes.JsonArray();
        foreach (var m in mottakere) liste.Add(m);
        var rad = new System.Text.Json.Nodes.JsonObject
        {
            ["id"] = id.ToString("D"),
            ["konto_id"] = konto.ToString("D"),
            ["send_at"] = sendes.ToUniversalTime().ToString("o"),
            ["smtp_host"] = smtpHost,
            ["smtp_port"] = smtpPort,
            ["fra"] = fra,
            ["mottakere"] = liste,
            ["raw"] = raa,
            ["emne"] = emne,
            ["lagre_sendt"] = lagreSendt,
        };
        if (!string.IsNullOrWhiteSpace(messageId)) rad["message_id"] = messageId;
        string tekst = await KallAsync(HttpMethod.Post, "/rest/v1/brev_planlagt?select=id", rad.ToJsonString(), ct, lang: true, prefer: "return=representation").ConfigureAwait(false);
        using var json = JsonDocument.Parse(tekst);
        if (json.RootElement.ValueKind == JsonValueKind.Array && json.RootElement.GetArrayLength() > 0
            && Guid.TryParse(Les(json.RootElement[0], "id"), out Guid lagret))
        {
            return lagret;
        }
        throw new KontosynkException(KontosynkFeilType.Server, "Serveren tok imot e-posten, men ga ikke noen id tilbake.", 200);
    }

    /// <summary>Status for planlagte e-poster: id → (status «venter»/«sender»/«sendt»/«feil», feil).</summary>
    public async Task<Dictionary<Guid, (string Status, string? Feil)>> PlanlagtStatusAsync(IEnumerable<Guid> ider, CancellationToken ct = default)
    {
        var liste = new System.Text.Json.Nodes.JsonArray();
        foreach (var id in ider) liste.Add(id.ToString("D"));
        string tekst = await PostAsync("/rest/v1/rpc/brev_planlagt_status", new System.Text.Json.Nodes.JsonObject { ["p_ids"] = liste }.ToJsonString(), ct).ConfigureAwait(false);
        var ut = new Dictionary<Guid, (string Status, string? Feil)>();
        using var json = JsonDocument.Parse(tekst);
        if (json.RootElement.ValueKind != JsonValueKind.Array) return ut;
        foreach (var e in json.RootElement.EnumerateArray())
        {
            if (Guid.TryParse(Les(e, "id"), out Guid id)) ut[id] = (Les(e, "status") ?? "", Les(e, "feil"));
        }
        return ut;
    }

    /// <summary>Tar den planlagte e-posten tilbake fra serveren. False = den er alt sendt (eller sendes akkurat nå).</summary>
    public async Task<bool> PlanlagtAvbrytAsync(Guid id, CancellationToken ct = default)
    {
        string tekst = await PostAsync("/rest/v1/rpc/brev_planlagt_avbryt", new System.Text.Json.Nodes.JsonObject { ["p_id"] = id.ToString("D") }.ToJsonString(), ct).ConfigureAwait(false);
        return tekst.Trim().Equals("true", StringComparison.OrdinalIgnoreCase);
    }

    private async Task<string> KallAsync(HttpMethod metode, string sti, string? body, CancellationToken ct, bool forsoktPaNytt = false, bool lang = false, string? prefer = null)
    {
        var tilgang = await TilgangAsync(ct).ConfigureAwait(false);
        int status;
        string tekst;
        try
        {
            using var req = new HttpRequestMessage(metode, Adresse + sti);
            if (body != null) req.Content = new StringContent(body, Encoding.UTF8, "application/json");
            req.Headers.Add("apikey", Nokkel);
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", tilgang);
            if (prefer != null) req.Headers.TryAddWithoutValidation("Prefer", prefer);
            using var svar = await (lang ? _langHttp : _http).SendAsync(req, ct).ConfigureAwait(false);
            status = (int)svar.StatusCode;
            tekst = await svar.Content.ReadAsStringAsync(ct).ConfigureAwait(false);
        }
        catch (Exception ex) when (ex is HttpRequestException || (ex is TaskCanceledException && !ct.IsCancellationRequested))
        {
            throw new KontosynkException(KontosynkFeilType.Nett, "Fikk ikke kontakt med serveren. Sjekk nettforbindelsen og prøv igjen.", 0, ex);
        }

        if (status == (int)HttpStatusCode.Unauthorized && !forsoktPaNytt && !tekst.Contains("google_utgatt", StringComparison.Ordinal))
        {
            // Tilgangsnøkkelen kan være utgått før tiden: forny én gang
            _tilgang = default;
            return await KallAsync(metode, sti, body, ct, forsoktPaNytt: true, lang: lang, prefer: prefer).ConfigureAwait(false);
        }
        if (status >= 200 && status < 300) return tekst;

        string melding = $"Serveren svarte med feil {status}.";
        try
        {
            using var json = JsonDocument.Parse(tekst);
            melding = Les(json.RootElement, "melding") ?? Les(json.RootElement, "message") ?? Les(json.RootElement, "feil") ?? melding;
        }
        catch (JsonException) { /* ikke JSON */ }
        if (status == 403 && melding.Contains("ikke tilgang", StringComparison.OrdinalIgnoreCase))
            melding = "Innloggingen har ikke tilgang til kontoene. Logg inn med samme konto som i Gjøreliste.";
        throw new KontosynkException(KontosynkFeilType.Server, melding, status);
    }

    // ---- Stemme (brev-stemme) og gjøremål ----

    /// <summary>
    /// Stemmeknappen: Claude skriver e-postteksten ut fra det Tor sa (talen er gjenkjent på PC-en).
    /// <paramref name="modus"/> «svar» = nytt svar på <paramref name="epost"/>, «endre» = endre <paramref name="utkast"/>.
    /// </summary>
    public async Task<string> StemmeAsync(string modus, string tale, System.Text.Json.Nodes.JsonObject? epost, string? utkast, string? konto, CancellationToken ct = default)
    {
        var body = StemmeForesporsel(modus, tale, epost, utkast, konto);
        var tekst = await PostAsync("/functions/v1/brev-stemme", body.ToJsonString(), ct).ConfigureAwait(false);
        using var json = JsonDocument.Parse(tekst);
        return Les(json.RootElement, "tekst")
            ?? throw new KontosynkException(KontosynkFeilType.Server, "Claude skrev ikke noe. Prøv igjen.", 200);
    }

    /// <summary>Forespørselen til brev-stemme, felles for leseren og skrivevinduet.</summary>
    private static System.Text.Json.Nodes.JsonObject StemmeForesporsel(string modus, string tale, System.Text.Json.Nodes.JsonObject? epost, string? utkast, string? konto) =>
        new()
        {
            ["modus"] = modus,
            ["tale"] = tale,
            ["epost"] = epost,
            ["utkast"] = utkast,
            ["konto"] = konto,
        };

    /// <summary>Svaret fra stemmeknappen i skrivevinduet: tekst, mottakere og emne (null = ikke endre).</summary>
    public sealed record StemmeFelter(string? Tekst, IReadOnlyList<string>? Til, IReadOnlyList<string>? Kopi, string? Emne);

    /// <summary>
    /// Stemmeknappen i skrivevinduet (Tor 16.12.2026: «fyll ut emne og til-adresse»): som <see cref="StemmeAsync"/>,
    /// men Claude kan også sette Til, Kopi og Emne. Mottakere kommer som navn eller adresser Tor sa.
    /// </summary>
    public async Task<StemmeFelter> StemmeFelterAsync(string modus, string tale, System.Text.Json.Nodes.JsonObject? epost, string? utkast, string? konto,
        string til, string kopi, string emne, IReadOnlyList<string>? kontakter = null, CancellationToken ct = default)
    {
        var body = StemmeForesporsel(modus, tale, epost, utkast, konto);
        body["felter"] = new System.Text.Json.Nodes.JsonObject { ["til"] = til, ["kopi"] = kopi, ["emne"] = emne };
        body["kontakter"] = kontakter == null ? null : new System.Text.Json.Nodes.JsonArray(kontakter.Select(k => (System.Text.Json.Nodes.JsonNode?)k).ToArray());
        var tekst = await PostAsync("/functions/v1/brev-stemme", body.ToJsonString(), ct).ConfigureAwait(false);
        using var json = JsonDocument.Parse(tekst);
        JsonElement rot = json.RootElement;
        static IReadOnlyList<string>? Liste(JsonElement r, string navn) =>
            r.TryGetProperty(navn, out JsonElement v) && v.ValueKind == JsonValueKind.Array
                ? v.EnumerateArray().Where(x => x.ValueKind == JsonValueKind.String).Select(x => x.GetString()!).ToList()
                : null;
        var svar = new StemmeFelter(Les(rot, "tekst"), Liste(rot, "til"), Liste(rot, "kopi"), Les(rot, "emne"));
        if (string.IsNullOrWhiteSpace(svar.Tekst) && svar.Til == null && svar.Kopi == null && svar.Emne == null)
        {
            throw new KontosynkException(KontosynkFeilType.Server, "Claude skrev ikke noe. Prøv igjen.", 200);
        }
        return svar;
    }

    // ---- Claude-knappen (app-claude, Tor 16.12.2026): tilbakemeldinger om appen, lagres og bygges senere ----

    public sealed record AppTolkning(string Type, string Tittel, string Tekst);

    public sealed record AppTilbakemelding(string Id, DateTimeOffset Opprettet, string App, string Plattform, string Type, string Tittel);

    /// <summary>Claude gjør det Tor sa om appen om til type, tittel og en tydelig beskrivelse.</summary>
    public async Task<AppTolkning> AppTolkAsync(System.Text.Json.Nodes.JsonObject inn, CancellationToken ct = default)
    {
        inn["handling"] = "tolk";
        var tekst = await PostAsync("/functions/v1/app-claude", inn.ToJsonString(), ct).ConfigureAwait(false);
        using var json = JsonDocument.Parse(tekst);
        var r = json.RootElement;
        return new AppTolkning(Les(r, "type") ?? "annet", Les(r, "tittel") ?? "", Les(r, "tekst") ?? "");
    }

    /// <summary>Lagrer tilbakemeldingen (med skjermbilde som base64 JPEG) i app_tilbakemelding. Gir ID-en.</summary>
    public async Task<string> AppLagreAsync(System.Text.Json.Nodes.JsonObject inn, CancellationToken ct = default)
    {
        inn["handling"] = "lagre";
        var tekst = await PostAsync("/functions/v1/app-claude", inn.ToJsonString(), ct).ConfigureAwait(false);
        using var json = JsonDocument.Parse(tekst);
        return Les(json.RootElement, "id") ?? "";
    }

    /// <summary>Tilbakemeldingene som venter på bygging, nyeste først.</summary>
    public async Task<IReadOnlyList<AppTilbakemelding>> AppListeAsync(string? app, CancellationToken ct = default)
    {
        var body = new System.Text.Json.Nodes.JsonObject { ["handling"] = "liste", ["app"] = app };
        var tekst = await PostAsync("/functions/v1/app-claude", body.ToJsonString(), ct).ConfigureAwait(false);
        using var json = JsonDocument.Parse(tekst);
        var liste = new List<AppTilbakemelding>();
        if (json.RootElement.TryGetProperty("rader", out var rader) && rader.ValueKind == JsonValueKind.Array)
        {
            foreach (var r in rader.EnumerateArray())
            {
                DateTimeOffset.TryParse(Les(r, "opprettet"), out var dato);
                liste.Add(new AppTilbakemelding(Les(r, "id") ?? "", dato, Les(r, "app") ?? "", Les(r, "plattform") ?? "",
                    Les(r, "type") ?? "", Les(r, "tittel") ?? ""));
            }
        }
        return liste;
    }

    /// <summary>Tar en tilbakemelding ut av køen (status droppet).</summary>
    public async Task AppDroppAsync(string id, CancellationToken ct = default)
    {
        var body = new System.Text.Json.Nodes.JsonObject { ["handling"] = "dropp", ["id"] = id };
        await PostAsync("/functions/v1/app-claude", body.ToJsonString(), ct).ConfigureAwait(false);
    }

    /// <summary>Angre på «Ta ut av køen»: setter en droppet tilbakemelding tilbake til venter.</summary>
    public async Task AppGjenopprettAsync(string id, CancellationToken ct = default)
    {
        var body = new System.Text.Json.Nodes.JsonObject { ["handling"] = "gjenopprett", ["id"] = id };
        await PostAsync("/functions/v1/app-claude", body.ToJsonString(), ct).ConfigureAwait(false);
    }

    /// <summary>Lager et gjøremål i Gjøreliste (tabellen tasks). Gir ID-en.</summary>
    public async Task<string> LagGjoremalAsync(string tittel, string? beskrivelse, CancellationToken ct = default) =>
        await LagGjoremalAsync(tittel, beskrivelse, null, ct).ConfigureAwait(false);

    /// <summary>
    /// Lager et gjøremål med e-posten som kilde (src), som Brev på iPhone/Mac: da finner knappen i leseren det igjen,
    /// og databasen huker det av når e-posten arkiveres.
    /// </summary>
    public async Task<string> LagGjoremalAsync(string tittel, string? beskrivelse, System.Text.Json.Nodes.JsonObject? kilde, CancellationToken ct = default)
    {
        // Samme gjøremål gir samme ID, og serveren lar en ny innsending av den være (gjennomgang 21.12.2026:
        // tidsavbrudd og nytt trykk ga to gjøremål)
        var grunnlag = tittel + "|" + (beskrivelse ?? "") + "|" + (kilde?["mid"]?.ToString() ?? "");
        var hash = System.Security.Cryptography.SHA256.HashData(Encoding.UTF8.GetBytes(grunnlag));
        var id = "brev-win-" + Convert.ToHexString(hash)[..12].ToLowerInvariant();
        var body = new System.Text.Json.Nodes.JsonObject
        {
            ["id"] = id,
            ["t"] = tittel,
            ["w"] = beskrivelse,
            ["p"] = "inn",
            ["c"] = "PC",
            ["m"] = 10,
            ["i"] = 1,
            ["origin"] = "brev",
        };
        if (kilde != null) body["src"] = new System.Text.Json.Nodes.JsonArray { kilde };
        await KallAsync(HttpMethod.Post, "/rest/v1/tasks", body.ToJsonString(), ct,
            prefer: "resolution=ignore-duplicates,return=minimal").ConfigureAwait(false);
        return id;
    }

    /// <summary>Sletter gjøremålet igjen (Angre).</summary>
    public Task SlettGjoremalAsync(string id, CancellationToken ct = default) =>
        KallAsync(HttpMethod.Delete, "/rest/v1/tasks?id=eq." + Uri.EscapeDataString(id), null, ct);

    // ---- Gjøremål fra e-post (som Brev iPhone/Mac 18.12.2026) ----

    /// <summary>Gjøremålene i Gjøreliste som har en av disse e-postene (Message-ID) som kilde.</summary>
    public async Task<IReadOnlyList<EpostGjoremal>> GjoremalForEpostAsync(IEnumerable<string> messageIder, CancellationToken ct = default)
    {
        var mids = new System.Text.Json.Nodes.JsonArray();
        foreach (var m in messageIder.Where(m => !string.IsNullOrWhiteSpace(m)).Distinct())
        {
            string t = m.Trim();
            mids.Add(t.StartsWith('<') ? t : "<" + t + ">");
        }
        if (mids.Count == 0) return Array.Empty<EpostGjoremal>();
        var body = new System.Text.Json.Nodes.JsonObject { ["p_token"] = null, ["p_mids"] = mids };
        string tekst = await PostAsync("/rest/v1/rpc/brev_oppgaver_for_epost", body.ToJsonString(), ct).ConfigureAwait(false);
        var ut = new List<EpostGjoremal>();
        try
        {
            using var json = JsonDocument.Parse(tekst);
            if (json.RootElement.ValueKind != JsonValueKind.Array) return ut;
            foreach (var e in json.RootElement.EnumerateArray())
            {
                string? S(string n) => e.TryGetProperty(n, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;
                bool B(string n) => e.TryGetProperty(n, out var v) && v.ValueKind == JsonValueKind.True;
                int? I(string n) => e.TryGetProperty(n, out var v) && v.ValueKind == JsonValueKind.Number ? v.GetInt32() : null;
                string? id = S("id");
                if (string.IsNullOrEmpty(id) || ut.Any(g => g.Id == id)) continue;
                ut.Add(new EpostGjoremal(id, S("t") ?? "", B("done"), B("dropped"), S("note"), S("d"), I("pts")));
            }
        }
        catch (JsonException) { /* tomt svar */ }
        return ut;
    }

    /// <summary>Huker av (eller tar tilbake) et gjøremål – samme RPC som Brev på iPhone, med poeng.</summary>
    public Task FullforGjoremalAsync(string id, bool ferdig, CancellationToken ct = default)
    {
        var body = new System.Text.Json.Nodes.JsonObject { ["p_token"] = null, ["p_id"] = id, ["p_done"] = ferdig };
        return PostAsync("/rest/v1/rpc/brev_fullfor_oppgave", body.ToJsonString(), ct);
    }

    /// <summary>«Arkiver, behold gjøremålet»: databasen huker ikke av gjøremålet når disse e-postene arkiveres.</summary>
    public Task BeholdGjoremalAsync(IEnumerable<string> messageIder, CancellationToken ct = default)
    {
        var mids = new System.Text.Json.Nodes.JsonArray();
        foreach (var m in messageIder.Where(m => !string.IsNullOrWhiteSpace(m)).Distinct()) mids.Add(m);
        var body = new System.Text.Json.Nodes.JsonObject { ["p_token"] = null, ["p_mids"] = mids };
        return PostAsync("/rest/v1/rpc/brev_behold_gjoremal", body.ToJsonString(), ct);
    }

    // ---- «Spør Claude om et mønster» (brev-regelforslag, som iPhone/Mac) ----

    /// <summary>Claudes forslag til en regel for e-posten (navn, forklaring, match, betingelser, handlinger, mappe).</summary>
    public async Task<System.Text.Json.Nodes.JsonObject> RegelforslagAsync(System.Text.Json.Nodes.JsonObject epost, CancellationToken ct = default)
    {
        string tekst = await KallAsync(HttpMethod.Post, "/functions/v1/brev-regelforslag", epost.ToJsonString(), ct, lang: true).ConfigureAwait(false);
        try
        {
            return System.Text.Json.Nodes.JsonNode.Parse(tekst) as System.Text.Json.Nodes.JsonObject
                ?? throw new KontosynkException(KontosynkFeilType.Server, "Claude svarte uten forslag.", 200);
        }
        catch (JsonException ex)
        {
            throw new KontosynkException(KontosynkFeilType.Server, "Svaret fra Claude kunne ikke leses.", 200, ex);
        }
    }

    // ---- «Fra Claude» (brev_claude_utkast, som iPhone/Mac 15.12.2026) ----

    /// <summary>Utkastene Claude har lagt i Kladd og som ikke er sendt eller forkastet ennå.</summary>
    public async Task<IReadOnlyList<ClaudeUtkastRad>> ClaudeUtkastAsync(CancellationToken ct = default)
    {
        var body = new System.Text.Json.Nodes.JsonObject { ["p_token"] = null };
        string tekst = await PostAsync("/rest/v1/rpc/brev_claude_utkast_liste", body.ToJsonString(), ct).ConfigureAwait(false);
        var ut = new List<ClaudeUtkastRad>();
        try
        {
            using var json = JsonDocument.Parse(tekst);
            if (json.RootElement.ValueKind != JsonValueKind.Array) return ut;
            foreach (var e in json.RootElement.EnumerateArray())
            {
                string S(string n) => e.TryGetProperty(n, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() ?? "" : "";
                if (Guid.TryParse(S("id"), out var id))
                    ut.Add(new ClaudeUtkastRad(id, S("konto"), S("til"), S("emne"), S("grunn")));
            }
        }
        catch (JsonException) { /* tomt svar */ }
        return ut;
    }

    /// <summary>Utkastet er sendt eller forkastet: ut av lista på alle enhetene.</summary>
    public Task ClaudeUtkastFerdigAsync(Guid id, CancellationToken ct = default)
    {
        var body = new System.Text.Json.Nodes.JsonObject { ["p_token"] = null, ["p_id"] = id.ToString("D") };
        return PostAsync("/rest/v1/rpc/brev_claude_utkast_ferdig", body.ToJsonString(), ct);
    }

    /// <summary>
    /// Linja under et vedlegg (brev_vedlegg_info, som iPhone/Mac 18.12.2026): hva som alt er lest i fila og hvor
    /// langt den har kommet i Fiken. Slås opp på sha256 av fila; filer uten linje er ikke med i svaret.
    /// </summary>
    public async Task<Dictionary<string, string>> VedleggInfoAsync(IEnumerable<string> sha256, CancellationToken ct = default)
    {
        var liste = new System.Text.Json.Nodes.JsonArray();
        foreach (var s in sha256.Distinct()) liste.Add(s);
        var body = new System.Text.Json.Nodes.JsonObject { ["p_sha256"] = liste };
        string tekst = await PostAsync("/rest/v1/rpc/brev_vedlegg_info", body.ToJsonString(), ct).ConfigureAwait(false);
        var ut = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        try
        {
            using var json = JsonDocument.Parse(tekst);
            if (json.RootElement.ValueKind != JsonValueKind.Array) return ut;
            foreach (var e in json.RootElement.EnumerateArray())
            {
                string? sha = Les(e, "sha256");
                string? linje = Les(e, "linje");
                if (!string.IsNullOrEmpty(sha) && !string.IsNullOrWhiteSpace(linje)) ut[sha] = linje.Trim();
            }
        }
        catch (JsonException) { /* tomt svar */ }
        return ut;
    }

    /// <summary>Poeng i Gjøreliste (brev_poeng): «svar» gir 10 poeng og én «ut» i dagsmålet, som på iPhone/Mac.</summary>
    public Task PoengAsync(string hendelse, string? id, string? tekst, CancellationToken ct = default)
    {
        var body = new System.Text.Json.Nodes.JsonObject { ["p_hendelse"] = hendelse, ["p_id"] = id, ["p_tekst"] = tekst };
        return PostAsync("/rest/v1/rpc/brev_poeng", body.ToJsonString(), ct);
    }

    // ---- «Påminn meg hvis ingen svarer» (brev_oppfolging, som iPhone/Mac) ----

    public Task LagreOppfolgingAsync(Guid id, string messageId, Guid konto, string emne, string til, string tilAdresse,
        DateTimeOffset sendt, DateTimeOffset frist, CancellationToken ct = default)
    {
        var body = new System.Text.Json.Nodes.JsonObject
        {
            ["p_token"] = null,
            ["p_id"] = id.ToString("D"),
            ["p_message_id"] = messageId,
            ["p_konto"] = konto.ToString("D"),
            ["p_emne"] = emne,
            ["p_til"] = til,
            ["p_til_adresse"] = tilAdresse,
            ["p_sendt"] = sendt.ToUniversalTime().ToString("o"),
            ["p_frist"] = frist.ToUniversalTime().ToString("o"),
        };
        return PostAsync("/rest/v1/rpc/brev_oppfolging_lagre", body.ToJsonString(), ct);
    }

    // ---- «Ikke spam» (brev_ikke_spam, som iPhone/Mac) ----

    /// <summary>Lagrer avsenderen (eller det offentlige domenet) som «ikke spam».</summary>
    public async Task IkkeSpamLagreAsync(string adresse, string? navn, CancellationToken ct = default)
    {
        var (nokkel, type) = IkkeSpam.Regel(adresse);
        var rad = new System.Text.Json.Nodes.JsonObject
        {
            ["adresse"] = nokkel,
            ["navn"] = type == "domene" ? null : navn,
            ["type"] = type,
        };
        var body = new System.Text.Json.Nodes.JsonArray { rad };
        await KallAsync(HttpMethod.Post, "/rest/v1/brev_ikke_spam?on_conflict=adresse", body.ToJsonString(), ct,
            prefer: "resolution=merge-duplicates,return=minimal").ConfigureAwait(false);
    }

    /// <summary>Angre: adressen tas av lista igjen. Offentlige domener blir stående (trygge uansett).</summary>
    public async Task IkkeSpamFjernAsync(string adresse, CancellationToken ct = default)
    {
        var (nokkel, type) = IkkeSpam.Regel(adresse);
        if (type != "adresse") return;
        await KallAsync(HttpMethod.Delete, "/rest/v1/brev_ikke_spam?adresse=eq." + Uri.EscapeDataString(nokkel), null, ct).ConfigureAwait(false);
    }

    // ---- Regler (brev_push_oppsett.regler – de samme som iPhone, Mac og serveren bruker) ----

    /// <summary>Reglene på serveren, i rekkefølge.</summary>
    public async Task<List<Regel>> HentReglerAsync(CancellationToken ct = default)
    {
        var tekst = await KallAsync(HttpMethod.Get, "/rest/v1/brev_push_oppsett?select=regler&limit=1", null, ct).ConfigureAwait(false);
        try
        {
            var rader = System.Text.Json.Nodes.JsonNode.Parse(tekst) as System.Text.Json.Nodes.JsonArray;
            var rad = rader?.FirstOrDefault() as System.Text.Json.Nodes.JsonObject;
            return Regel.LesListe(rad?["regler"]);
        }
        catch (JsonException ex)
        {
            throw new KontosynkException(KontosynkFeilType.Server, "Reglene fra serveren kunne ikke leses.", 200, ex);
        }
    }

    /// <summary>Filtrene på serveren (brev_push_oppsett.filtre), i rekkefølge.</summary>
    public async Task<List<Regel>> HentFiltreAsync(CancellationToken ct = default)
    {
        var tekst = await KallAsync(HttpMethod.Get, "/rest/v1/brev_push_oppsett?select=filtre&limit=1", null, ct).ConfigureAwait(false);
        try
        {
            var rader = System.Text.Json.Nodes.JsonNode.Parse(tekst) as System.Text.Json.Nodes.JsonArray;
            var rad = rader?.FirstOrDefault() as System.Text.Json.Nodes.JsonObject;
            return Regel.LesListe(rad?["filtre"]);
        }
        catch (JsonException ex)
        {
            throw new KontosynkException(KontosynkFeilType.Server, "Filtrene fra serveren kunne ikke leses.", 200, ex);
        }
    }

    /// <summary>Lagrer hele filterlista på serveren (iPhone og Mac henter den derfra).</summary>
    public async Task LagreFiltreAsync(IEnumerable<Regel> filtre, CancellationToken ct = default)
    {
        var body = new System.Text.Json.Nodes.JsonObject { ["p_filtre"] = Regel.TilJson(filtre) };
        await PostAsync("/rest/v1/rpc/brev_push_filtre", body.ToJsonString(), ct).ConfigureAwait(false);
    }

    /// <summary>Lagrer hele regellista på serveren (iPhone og Mac henter den derfra; serveren kjører den).</summary>
    public async Task LagreReglerAsync(IEnumerable<Regel> regler, CancellationToken ct = default)
    {
        var body = new System.Text.Json.Nodes.JsonObject { ["p_regler"] = Regel.TilJson(regler) };
        await PostAsync("/rest/v1/rpc/brev_push_regler", body.ToJsonString(), ct).ConfigureAwait(false);
    }

    /// <summary>Bryteren «Vis alt fra innboksen» på en konto (skjul_innboks på serveren, følger til de andre PC-ene).</summary>
    public Task SettSkjulInnboksAsync(Guid kontoId, bool skjul, CancellationToken ct = default)
    {
        var body = new System.Text.Json.Nodes.JsonObject { ["p_konto"] = kontoId.ToString("D"), ["p_skjul"] = skjul };
        return PostAsync("/rest/v1/rpc/brev_konto_skjul", body.ToJsonString(), ct);
    }

    // ---- «✦ Hva gjør vi med denne?» (brev-si, Tor 18.12.2026) ----

    /// <summary>
    /// Sender e-posten til Claude (Opus, Edge-funksjonen brev-si) og får valg Tor klikker seg gjennom. Ingenting
    /// sendes eller endres på serveren – appen gjør valget han trykker på. <paramref name="tale"/> er det han sa med
    /// mikrofonen; <paramref name="unnta"/> er titlene på valg han alt har sett («Andre valg»).
    /// </summary>
    public async Task<ClaudeSvar> HvaGjorViAsync(System.Text.Json.Nodes.JsonObject epost, string? tale, IEnumerable<string>? unnta, string modell = "opus", CancellationToken ct = default)
    {
        var body = new System.Text.Json.Nodes.JsonObject
        {
            ["modell"] = modell,
            ["epost"] = epost,
            ["tale"] = tale,
            ["unnta"] = new System.Text.Json.Nodes.JsonArray((unnta ?? Array.Empty<string>()).Select(u => (System.Text.Json.Nodes.JsonNode?)u).ToArray()),
        };
        var tekst = await KallAsync(HttpMethod.Post, "/functions/v1/brev-si", body.ToJsonString(), ct, lang: true).ConfigureAwait(false);
        return ClaudeSvar.FraJson(tekst);
    }

    /// <summary>Hva Tor valgte (stien av titler) og hintene han lagret til i morgen. Claude lærer av det.</summary>
    public Task HvaGjorViValgtAsync(string id, IEnumerable<string>? sti, IEnumerable<string>? hint, CancellationToken ct = default)
    {
        var rad = new System.Text.Json.Nodes.JsonObject();
        if (sti != null) rad["valgt"] = new System.Text.Json.Nodes.JsonArray(sti.Select(x => (System.Text.Json.Nodes.JsonNode?)x).ToArray());
        if (hint != null) rad["hint"] = new System.Text.Json.Nodes.JsonArray(hint.Select(x => (System.Text.Json.Nodes.JsonNode?)x).ToArray());
        return KallAsync(new HttpMethod("PATCH"), "/rest/v1/brev_si?id=eq." + Uri.EscapeDataString(id), rad.ToJsonString(), ct);
    }

    private static string? Les(JsonElement rot, string navn) =>
        rot.ValueKind == JsonValueKind.Object && rot.TryGetProperty(navn, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;

    // ---- Sammenslåing (ren funksjon, testes i Brev.Core.Tests) ----

    /// <summary>
    /// Slår sammen kontolista her med lista på serveren:
    /// <list type="bullet">
    /// <item>Kontoer på serveren legges til eller oppdateres (navn, servere, farge). Signaturen her beholdes.</item>
    /// <item>En konto lagt til for hånd her med samme e-post og type som en på serveren, byttes ut med den fra serveren
    ///   (ellers står den dobbelt).</item>
    /// <item>Kontoer som er hentet fra serveren før, men ikke finnes der lenger (fjernet på iPhone), fjernes.</item>
    /// <item>Kontoer lagt til for hånd her, som ikke finnes på serveren, blir liggende.</item>
    /// </list>
    /// </summary>
    public static SynkResultat SlaSammen(IReadOnlyList<Account> lokale, IReadOnlyList<ServerKonto> server)
    {
        var resultat = new List<Account>();
        var lagtTil = new List<Guid>();
        var fjernet = new List<Guid>();
        var passord = new Dictionary<Guid, string>();
        var serverIder = new HashSet<Guid>(server.Select(s => s.KontoId));
        var brukteFarger = new HashSet<int>();

        // Lokale kontoer som byttes ut med en fra serveren (samme e-post og type, annen ID)
        var erstattet = new HashSet<Guid>();
        foreach (var s in server)
        {
            if (lokale.Any(l => l.Id == s.KontoId)) continue;
            foreach (var l in lokale)
            {
                if (!l.FraServer && !serverIder.Contains(l.Id)
                    && string.Equals(l.Email, s.Epost ?? "", StringComparison.OrdinalIgnoreCase)
                    && (l.Kind == AccountKind.Gmail) == s.ErGmail)
                    erstattet.Add(l.Id);
            }
        }

        // Rekkefølgen her beholdes; nye kontoer kommer bakerst
        foreach (var l in lokale)
        {
            var s = server.FirstOrDefault(x => x.KontoId == l.Id);
            if (s != null)
            {
                var ny = FraServer(s, l);
                resultat.Add(ny);
                brukteFarger.Add(ny.ColorIndex);
                if (!s.ErGmail && !string.IsNullOrEmpty(s.Passord)) passord[s.KontoId] = s.Passord;
            }
            else if (l.FraServer || erstattet.Contains(l.Id))
            {
                fjernet.Add(l.Id);
            }
            else
            {
                resultat.Add(l);
                brukteFarger.Add(l.ColorIndex);
            }
        }

        foreach (var s in server)
        {
            if (resultat.Any(r => r.Id == s.KontoId)) continue;
            if (string.IsNullOrWhiteSpace(s.Epost) || string.IsNullOrWhiteSpace(s.ImapHost)) continue;
            // Signaturen fra kontoen som byttes ut, følger med
            var gammel = lokale.FirstOrDefault(l => erstattet.Contains(l.Id)
                && string.Equals(l.Email, s.Epost, StringComparison.OrdinalIgnoreCase));
            var ny = FraServer(s, gammel);
            if (s.Farge == null && gammel == null)
            {
                var farge = 0;
                while (brukteFarger.Contains(farge)) farge++;
                ny = ny with { ColorIndex = farge };
            }
            resultat.Add(ny);
            brukteFarger.Add(ny.ColorIndex);
            lagtTil.Add(s.KontoId);
            if (!s.ErGmail && !string.IsNullOrEmpty(s.Passord)) passord[s.KontoId] = s.Passord;
        }

        return new SynkResultat(resultat, lagtTil, fjernet, passord);
    }

    private static Account FraServer(ServerKonto s, Account? lokal)
    {
        var epost = s.Epost ?? lokal?.Email ?? "";
        var gmail = s.ErGmail;
        var smtpHost = !string.IsNullOrWhiteSpace(s.SmtpHost) ? s.SmtpHost!
            : !string.IsNullOrWhiteSpace(lokal?.SmtpHost) ? lokal!.SmtpHost
            : gmail ? "smtp.gmail.com" : (s.ImapHost ?? "");   // webhotellene har IMAP og SMTP på samme maskin
        return new Account
        {
            Id = s.KontoId,
            DisplayName = !string.IsNullOrWhiteSpace(s.Visningsnavn) ? s.Visningsnavn! : lokal?.DisplayName ?? "",
            Label = !string.IsNullOrWhiteSpace(s.Etikett) ? s.Etikett! : lokal?.Label ?? epost,
            Email = epost,
            Username = !string.IsNullOrWhiteSpace(s.Brukernavn) ? s.Brukernavn! : epost,
            ImapHost = s.ImapHost ?? lokal?.ImapHost ?? "",
            ImapPort = s.ImapPort ?? lokal?.ImapPort ?? 993,
            SmtpHost = smtpHost,
            SmtpPort = s.SmtpPort ?? (string.IsNullOrWhiteSpace(s.SmtpHost) && lokal != null ? lokal.SmtpPort : 465),
            Kind = gmail ? AccountKind.Gmail : AccountKind.Imap,
            Signature = lokal?.Signature,
            ColorIndex = s.Farge ?? lokal?.ColorIndex ?? 0,
            HideInbox = s.SkjulInnboks ?? lokal?.HideInbox,
            FraServer = true,
        };
    }
}
