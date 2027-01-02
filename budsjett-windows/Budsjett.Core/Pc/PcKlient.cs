using System.Net;
using System.Net.Http;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using Felles.Core;

namespace Budsjett.Core.Pc;

/// <summary>Det som huskes på disken. Ingenting av det åpner noe.</summary>
public sealed class PcValg
{
    public string Adresse { get; set; } = "";
    /// <summary>PC-programmet har svart at det har tallene. Settes aldri tilbake av seg selv.</summary>
    public bool IBruk { get; set; }
    /// <summary>Hvilken passkey som brukes (bare navnet på den, ikke noe hemmelig). Som på iPhone: samme hver gang.</summary>
    public string? Passkey { get; set; }
}

public sealed record PcStatus(bool Finnes, bool Klar, DateTimeOffset? SistHentet, bool Apen);

/// <summary>
/// Klienten til budsjettprogrammet på PC-en. Øktnøkkelen finnes bare i minnet. Uten kontakt, eller låst, går appen aldri
/// til skyen: kallene feiler som «ikke sendt», så køen virker som uten nett.
/// </summary>
public sealed partial class PcKlient : IDisposable
{
    private readonly Innstillingsfil<PcValg> _valg;
    private readonly HttpClient _http;
    private readonly IKlokke _klokke;
    private string? _okt;
    private (DateTimeOffset Tid, string Adresse)? _ikkeKlar;
    private DateTimeOffset _sistBrukt;

    public PcKlient(Innstillingsfil<PcValg> valg, HttpMessageHandler? nett = null, IKlokke? klokke = null)
    {
        _valg = valg;
        // Aldri videresending eller mellomtjener: hemmeligheten skal bare til maskinen Tor skrev inn
        _http = new HttpClient(nett ?? new SocketsHttpHandler { AllowAutoRedirect = false, UseProxy = false, UseCookies = false })
        { Timeout = Timeout.InfiniteTimeSpan };
        _klokke = klokke ?? new Systemklokke();
    }

    internal TimeSpan Frist { get; set; } = TimeSpan.FromSeconds(10);

    public PcValg Valg => _valg.Verdi;
    public void LagreValg() => _valg.Lagre();
    public string Adresse => _valg.Verdi.Adresse;
    public bool IBruk => _valg.Verdi.IBruk;
    public bool Apen => _okt != null;
    public int LaasEtterMin { get; private set; } = 60;
    public DateTimeOffset? SistHentet { get; private set; }

    /// <summary>Tallene ligger på PC-en: lageret på disken skal bort.</summary>
    public event Action? TattIBruk;
    /// <summary>Låst opp, eller låst.</summary>
    public event Action? ApenEndret;

    // Samme regel som Tailnett.godkjent på iPhone og Mac
    [GeneratedRegex(@"\Ahttps://[a-z0-9\-]{1,63}\.[a-z0-9\-]{1,63}\.ts\.net(:[0-9]{1,5})?\z")]
    private static partial Regex Tailnett();

    /// <summary>Usant når teksten ikke er en adresse til en av Tors egne maskiner. Tom tekst fjerner oppsettet.</summary>
    public bool SettAdresse(string tekst)
    {
        var t = tekst.Trim().ToLowerInvariant().TrimEnd('/');
        if (t.Length > 0)
        {
            if (!t.Contains("://")) t = "https://" + t;
            if (!Tailnett().IsMatch(t) || !Uri.TryCreate(t, UriKind.Absolute, out _)) return false;
        }
        if (t == Adresse) return true;
        _valg.Verdi.Adresse = t;
        if (t.Length == 0) _valg.Verdi.IBruk = false;
        _valg.Lagre();
        _ikkeKlar = null;
        Glem();
        return true;
    }

    /// <summary>Skal budsjettkallet til PC-en? Skyen brukes bare uten adresse, eller når PC-en selv sier at den ikke har tallene.</summary>
    public async Task<bool> ViaPcAsync(CancellationToken avbryt = default)
    {
        if (Adresse.Length == 0) return false;
        if (IBruk) return true;
        if (_ikkeKlar is { } i && i.Adresse == Adresse && _klokke.Naa - i.Tid < TimeSpan.FromSeconds(15)) return false;
        var s = await StatusAsync(avbryt).ConfigureAwait(false);
        if (!s.Klar) _ikkeKlar = (_klokke.Naa, Adresse);
        return s.Klar;
    }

    public async Task<PcStatus> StatusAsync(CancellationToken avbryt = default)
    {
        var (kode, tekst) = await SendAsync(HttpMethod.Get, "status", null, Frist, avbryt).ConfigureAwait(false);
        if (kode != 200) throw Svarfeil(kode);
        var d = Les(tekst);
        var s = new PcStatus(Sann(d, "finnes"), Sann(d, "klar"),
            DateTimeOffset.TryParse(d.Tekst("sist_hentet"), System.Globalization.CultureInfo.InvariantCulture, out var t) ? t : null, Sann(d, "apen"));
        SistHentet = s.SistHentet ?? SistHentet;
        if (s.Klar && !IBruk)
        {
            _valg.Verdi.IBruk = true;
            _valg.Lagre();
            TattIBruk?.Invoke();
        }
        return s;
    }

    private static bool Sann(JsonElement d, string navn) => d.Felt(navn) is { ValueKind: JsonValueKind.True };

    // ---- Låse opp og låse ----

    public async Task LaasOppAsync(IPcNokkel nokkel, CancellationToken avbryt = default)
    {
        Glem();
        var (kode, tekst) = await MedHemmelighetAsync("laas-opp", nokkel, avbryt).ConfigureAwait(false);
        if (kode == 401)
        {
            nokkel.Avvist();
            throw new PcFeil("Passkeyen passer ikke til budsjettet på PC-en.", "feil 401");
        }
        if (kode != 200) throw Svarfeil(kode);
        Inne(Les(tekst));
    }

    /// <summary>Reservekoden. Virker alltid, også når Windows ikke får nøkkelen ut av passkeyen. Passkeyen røres ikke.</summary>
    public async Task LaasOppMedKodeAsync(string reservekode, CancellationToken avbryt = default)
    {
        Glem();
        var (kode, tekst) = await SendAsync(HttpMethod.Post, "laas-opp-kode", new JsonObject { ["kode"] = reservekode.Trim() }.ToJsonString(),
            TimeSpan.FromSeconds(30), avbryt).ConfigureAwait(false);
        if (kode == 401) throw new PcFeil("Koden stemmer ikke.", "feil 401");
        if (kode != 200) throw Svarfeil(kode);
        Inne(Les(tekst));
    }

    /// <summary>
    /// Låser her når det har gått lengre enn «Lås etter» siden appen sist brukte PC-en. Uten nettkall: et spørsmål til PC-en
    /// ville utsatt låsingen der.
    /// </summary>
    public bool LaasHvisUbrukt()
    {
        if (_okt == null || _klokke.Naa - _sistBrukt < TimeSpan.FromMinutes(LaasEtterMin)) return false;
        Glem();
        return true;
    }

    /// <summary>Er økten fortsatt god? PC-en låser av seg selv.</summary>
    public async Task<bool> SjekkAsync(CancellationToken avbryt = default)
    {
        if (_okt == null) return false;
        var (kode, tekst) = await SendAsync(HttpMethod.Post, "sjekk", "{}", Frist, avbryt).ConfigureAwait(false);
        if (kode != 200) { Glem(); return false; }
        if (Les(tekst).Felt("laas_etter_min") is { ValueKind: JsonValueKind.Number } m) LaasEtterMin = m.GetInt32();
        return true;
    }

    public async Task LaasAsync(CancellationToken avbryt = default)
    {
        if (_okt == null) return;
        var (kode, _) = await SendAsync(HttpMethod.Post, "laas", "{}", Frist, avbryt).ConfigureAwait(false);
        if (kode is not (200 or 401)) throw Svarfeil(kode);
        Glem();
    }

    public async Task SettLaasetidAsync(int minutter, CancellationToken avbryt = default)
    {
        var (kode, _) = await SendAsync(HttpMethod.Post, "laasetid", new JsonObject { ["min"] = minutter }.ToJsonString(), Frist, avbryt).ConfigureAwait(false);
        if (kode == 401) { Glem(); throw Laast(); }
        if (kode != 200) throw Svarfeil(kode);
        LaasEtterMin = minutter;
    }

    /// <summary>Et budsjettkall. Samme svar og samme feil som fra skyen.</summary>
    public async Task<string> KallAsync(string handling, string? json, CancellationToken avbryt = default)
    {
        if (_okt == null) throw Laast();
        var body = json == null ? new JsonObject() : JsonNode.Parse(json)!.AsObject();
        body["handling"] = handling;
        var (kode, tekst) = await SendAsync(HttpMethod.Post, "budsjett", body.ToJsonString(), null, avbryt).ConfigureAwait(false);
        if (kode == 401) { Glem(); throw Laast(); }
        if (kode == 403) throw Svarfeil(kode);
        _sistBrukt = _klokke.Naa;
        if (kode is < 200 or >= 300) throw new SupabaseFeil("PC-en svarte med en feil", kode, false, tekst);
        return tekst;
    }

    // ---- Nettet ----

    private static PcFeil Laast() => new("Budsjettet er låst. Lås opp for å hente og lagre.", "låst");

    private static PcFeil Svarfeil(int kode) => new(kode == 403 ? "PC-en slapp ikke til denne maskinen." : "PC-en svarte med en feil.", $"feil {kode}");

    private void Inne(JsonElement d)
    {
        _okt = d.Tekst("okt") ?? throw new PcFeil("PC-en svarte med noe uventet.", "uventet svar");
        if (d.Felt("laas_etter_min") is { ValueKind: JsonValueKind.Number } m) LaasEtterMin = m.GetInt32();
        _sistBrukt = _klokke.Naa;
        ApenEndret?.Invoke();
    }

    private void Glem()
    {
        if (_okt == null) return;
        _okt = null;
        ApenEndret?.Invoke();
    }

    private async Task<(int, string)> MedHemmelighetAsync(string sti, IPcNokkel nokkel, CancellationToken avbryt)
    {
        var hemmelighet = await nokkel.HentAsync(avbryt).ConfigureAwait(false);
        var kropp = new byte[64];
        try
        {
            // Bygges som byte, så den kan nulles etterpå (en tekst kan ikke det)
            using var ut = new MemoryStream();
            using (var w = new Utf8JsonWriter(ut))
            {
                w.WriteStartObject();
                w.WriteBase64String("hemmelighet", hemmelighet);
                w.WriteEndObject();
            }
            kropp = ut.ToArray();
            CryptographicOperations.ZeroMemory(ut.GetBuffer());
            return await SendBytesAsync(HttpMethod.Post, sti, kropp, TimeSpan.FromSeconds(30), avbryt).ConfigureAwait(false);
        }
        finally
        {
            CryptographicOperations.ZeroMemory(hemmelighet);
            CryptographicOperations.ZeroMemory(kropp);
        }
    }

    private Task<(int, string)> SendAsync(HttpMethod metode, string sti, string? json, TimeSpan? frist, CancellationToken avbryt) =>
        SendBytesAsync(metode, sti, json == null ? null : Encoding.UTF8.GetBytes(json), frist, avbryt);

    /// <param name="frist">Null når den som kaller, har sin egen frist.</param>
    private async Task<(int, string)> SendBytesAsync(HttpMethod metode, string sti, byte[]? kropp, TimeSpan? frist, CancellationToken avbryt)
    {
        if (Adresse.Length == 0 || !Tailnett().IsMatch(Adresse)) throw new PcFeil("Adressen til PC-en mangler.", "adresse");
        using var melding = new HttpRequestMessage(metode, Adresse + "/" + sti);
        if (kropp != null)
        {
            melding.Content = new ByteArrayContent(kropp);
            melding.Content.Headers.ContentType = new("application/json");
        }
        if (_okt != null) melding.Headers.Authorization = new("Bearer", _okt);
        using var stopp = CancellationTokenSource.CreateLinkedTokenSource(avbryt);
        if (frist is { } f) stopp.CancelAfter(f);
        try
        {
            using var svar = await _http.SendAsync(melding, stopp.Token).ConfigureAwait(false);
            return ((int)svar.StatusCode, await svar.Content.ReadAsStringAsync(stopp.Token).ConfigureAwait(false));
        }
        catch (HttpRequestException e)
        {
            var ikkeSendt = e.HttpRequestError is HttpRequestError.ConnectionError or HttpRequestError.NameResolutionError or HttpRequestError.SecureConnectionError;
            throw new PcFeil("Får ikke kontakt med PC-en.", "ingen kontakt", ikkeSendt, e);
        }
        // Egen frist gikk ut. Bare et budsjettkall kan ha endret noe, og de har fristen til den som kaller
        catch (OperationCanceledException e) when (frist != null && !avbryt.IsCancellationRequested)
        {
            throw new PcFeil("PC-en svarte ikke i tide.", "tidsavbrudd", true, e);
        }
    }

    private static JsonElement Les(string tekst)
    {
        try
        {
            using var dok = JsonDocument.Parse(tekst);
            if (dok.RootElement.ValueKind == JsonValueKind.Object) return dok.RootElement.Clone();
        }
        catch (JsonException) { }
        throw new PcFeil("PC-en svarte med noe uventet.", "uventet svar");
    }

    public void Dispose() => _http.Dispose();
}
