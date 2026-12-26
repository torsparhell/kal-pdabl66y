using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net.WebSockets;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;

namespace Felles.Core;

/// <summary>En tabell å følge. <paramref name="Hendelse"/> er «*», «INSERT», «UPDATE» eller «DELETE».</summary>
/// <param name="Filter">For eksempel «id=eq.5». Null = alle radene innloggingen får se.</param>
public sealed record SanntidTabell(string Tabell, string Hendelse = "*", string? Filter = null, string Skjema = "public");

/// <summary>Hva en melding fra Realtime betyr.</summary>
public enum SanntidHendelse
{
    /// <summary>Livstegn og annet som ikke angår oss.</summary>
    Annet,
    /// <summary>Abonnementet er på plass: fra nå av kommer endringene.</summary>
    Klar,
    /// <summary>En rad er lagt til, endret eller slettet.</summary>
    Endret,
    /// <summary>Serveren avviste eller lukket abonnementet: koble til på nytt.</summary>
    Feil,
}

/// <summary>
/// Holder én åpen forbindelse til Supabase Realtime og sier fra når noe i tabellene endrer seg. Sier bare AT noe skjedde
/// og i hvilken tabell; appen henter selv. Kobler til igjen etter nettbrudd og dvale. Hver gang abonnementet er på plass,
/// sier den fra én gang (tabell = null: hent alt), siden noe kan ha skjedd før det sto.
/// </summary>
public sealed class Sanntid : IDisposable
{
    private readonly Func<CancellationToken, Task<string?>> _tilgang;
    private readonly Action<string>? _logg;
    private readonly string _emne;
    private readonly SanntidTabell[] _tabeller;
    private readonly string _adresse;
    private readonly TimeSpan _livstegn;
    private readonly TimeSpan _stille;
    private readonly CancellationTokenSource _slutt = new();
    private readonly SemaphoreSlim _vekk = new(0, 1);
    private int _startet;
    private volatile bool _tilkoblet;

    /// <param name="tilgang">Gyldig tilgangsnøkkel eller null, vanligvis <see cref="SupabaseKlient.TilgangEllerNullAsync"/>.</param>
    /// <param name="kanal">Navn på kanalen, for eksempel «gjoremal-windows».</param>
    public Sanntid(Func<CancellationToken, Task<string?>> tilgang, string kanal, IEnumerable<SanntidTabell> tabeller,
        Action<string>? logg = null, string? adresse = null, TimeSpan? livstegn = null)
    {
        _tilgang = tilgang ?? throw new ArgumentNullException(nameof(tilgang));
        if (string.IsNullOrWhiteSpace(kanal)) throw new ArgumentException("Kanalen må ha et navn.", nameof(kanal));
        _emne = "realtime:" + kanal.Trim();
        _tabeller = tabeller.ToArray();
        if (_tabeller.Length == 0) throw new ArgumentException("Minst én tabell må følges.", nameof(tabeller));
        _logg = logg;
        _adresse = (adresse ?? Supabaseprosjekt.Adresse).TrimEnd('/');
        _livstegn = livstegn ?? TimeSpan.FromSeconds(25);
        // Serveren svarer på hvert livstegn. Er det stille lenger enn dette, er forbindelsen død (for eksempel etter dvale)
        _stille = _livstegn * 2.4;
    }

    /// <summary>Noe er endret i tabellen, eller null når alt bør hentes. Kommer på en bakgrunnstråd.</summary>
    public event Action<string?>? Endret;

    /// <summary>Abonnementet står, så endringer meldes med en gang.</summary>
    public bool Tilkoblet => _tilkoblet;

    public void Start()
    {
        if (Interlocked.Exchange(ref _startet, 1) == 0) _ = Task.Run(() => KjorAsync(_slutt.Token));
    }

    /// <summary>Prøv å koble til med en gang i stedet for å vente ut pausen (etter innlogging, eller når vinduet hentes fram).</summary>
    public void Vekk()
    {
        try { _vekk.Release(); }
        catch (SemaphoreFullException) { /* alt vekket */ }
    }

    public void Dispose() => _slutt.Cancel();

    private async Task KjorAsync(CancellationToken ct)
    {
        var pause = TimeSpan.FromSeconds(2);
        while (!ct.IsCancellationRequested)
        {
            DateTime? sto = null;
            try
            {
                string? nokkel = await _tilgang(ct).ConfigureAwait(false);
                if (nokkel != null) await OktAsync(nokkel, () => sto = DateTime.UtcNow, ct).ConfigureAwait(false);
            }
            catch (Exception) when (ct.IsCancellationRequested)
            {
                return;
            }
            catch (Exception feil)
            {
                if (_tilkoblet) _logg?.Invoke("Sanntid: forbindelsen ble brutt (" + feil.Message + "). Kobler til på nytt.");
                else if (pause < TimeSpan.FromSeconds(4)) _logg?.Invoke("Sanntid: fikk ikke koblet til (" + feil.Message + "). Prøver igjen.");
            }
            _tilkoblet = false;
            // Bare etter en økt som varte: brytes den rett etter tilkobling gang på gang, skal pausene bli lengre
            if (sto is DateTime t && DateTime.UtcNow - t > TimeSpan.FromMinutes(1)) pause = TimeSpan.FromSeconds(2);

            bool vekket;
            try { vekket = await _vekk.WaitAsync(pause, ct).ConfigureAwait(false); }
            catch (OperationCanceledException) { return; }
            pause = vekket ? TimeSpan.FromSeconds(2) : TimeSpan.FromSeconds(Math.Min(pause.TotalSeconds * 2, 60));
        }
    }

    /// <summary>Én forbindelse, til den brytes (kaster alltid når den er over).</summary>
    private async Task OktAsync(string nokkel, Action klar, CancellationToken ct)
    {
        using var okt = CancellationTokenSource.CreateLinkedTokenSource(ct);
        using var ws = new ClientWebSocket();
        okt.CancelAfter(_stille);
        Task? livstegn = null;
        Task<WebSocketReceiveResult>? mottak = null;
        try
        {
            // http → ws og https → wss
            await ws.ConnectAsync(new Uri("ws" + _adresse[4..] + "/realtime/v1/websocket?apikey=" + Supabaseprosjekt.Nokkel + "&vsn=1.0.0"), okt.Token).ConfigureAwait(false);
            await SendAsync(ws, BliMed(nokkel), okt.Token).ConfigureAwait(false);
            livstegn = LivstegnAsync(ws, nokkel, okt.Token);

            var buffer = new byte[16 * 1024];
            using var melding = new MemoryStream();
            while (true)
            {
                mottak = ws.ReceiveAsync(new ArraySegment<byte>(buffer), okt.Token);
                if (await Task.WhenAny(mottak, livstegn).ConfigureAwait(false) == livstegn)
                    await livstegn.ConfigureAwait(false); // kaster grunnen til at den stoppet
                var del = await mottak.ConfigureAwait(false);
                if (del.MessageType == WebSocketMessageType.Close) throw new IOException("serveren lukket forbindelsen");
                melding.Write(buffer, 0, del.Count);
                if (!del.EndOfMessage) continue;
                string tekst = Encoding.UTF8.GetString(melding.GetBuffer(), 0, (int)melding.Length);
                melding.SetLength(0);
                okt.CancelAfter(_stille); // serveren lever

                var (hendelse, tabell) = Tolk(tekst, _emne);
                switch (hendelse)
                {
                    case SanntidHendelse.Klar:
                        if (!_tilkoblet) _logg?.Invoke("Sanntid: tilkoblet – endringer meldes med en gang");
                        _tilkoblet = true;
                        klar();
                        Meld(null);
                        break;
                    case SanntidHendelse.Endret:
                        Meld(tabell);
                        break;
                    case SanntidHendelse.Feil:
                        throw new IOException("abonnementet ble avvist eller lukket");
                }
            }
        }
        catch (OperationCanceledException) when (!ct.IsCancellationRequested)
        {
            throw new IOException("ingen kontakt på et minutt");
        }
        finally
        {
            okt.Cancel();
            try { if (livstegn != null) await livstegn.ConfigureAwait(false); } catch (Exception) { /* økta er over */ }
            try { if (mottak != null) await mottak.ConfigureAwait(false); } catch (Exception) { /* økta er over */ }
        }
    }

    /// <summary>En feil hos den som lytter, skal ikke ta ned forbindelsen.</summary>
    private void Meld(string? tabell)
    {
        try { Endret?.Invoke(tabell); }
        catch (Exception feil) { _logg?.Invoke("Sanntid: feil hos mottakeren: " + feil); }
    }

    /// <summary>Livstegn, og ny tilgangsnøkkel når den gamle er byttet ut (den varer en time).</summary>
    private async Task LivstegnAsync(ClientWebSocket ws, string nokkel, CancellationToken ct)
    {
        while (true)
        {
            await Task.Delay(_livstegn, ct).ConfigureAwait(false);
            string ny = await _tilgang(ct).ConfigureAwait(false) ?? throw new IOException("ikke innlogget, eller uten nett");
            if (ny != nokkel)
            {
                nokkel = ny;
                await SendAsync(ws, Melding(_emne, "access_token", new JsonObject { ["access_token"] = ny }), ct).ConfigureAwait(false);
            }
            await SendAsync(ws, Melding("phoenix", "heartbeat", new JsonObject()), ct).ConfigureAwait(false);
        }
    }

    private static Task SendAsync(ClientWebSocket ws, string tekst, CancellationToken ct) =>
        ws.SendAsync(new ArraySegment<byte>(Encoding.UTF8.GetBytes(tekst)), WebSocketMessageType.Text, endOfMessage: true, ct);

    private static string Melding(string emne, string hendelse, JsonObject innhold) =>
        new JsonObject { ["topic"] = emne, ["event"] = hendelse, ["payload"] = innhold, ["ref"] = "1", ["join_ref"] = "1" }.ToJsonString();

    internal string BliMed(string nokkel)
    {
        var endringer = new JsonArray();
        foreach (SanntidTabell t in _tabeller)
        {
            var rad = new JsonObject { ["event"] = t.Hendelse, ["schema"] = t.Skjema, ["table"] = t.Tabell };
            if (t.Filter != null) rad["filter"] = t.Filter;
            endringer.Add(rad);
        }
        return Melding(_emne, "phx_join", new JsonObject
        {
            ["config"] = new JsonObject { ["postgres_changes"] = endringer },
            ["access_token"] = nokkel,
        });
    }

    /// <summary>Hva en melding fra Realtime betyr, og hvilken tabell den gjelder.</summary>
    internal static (SanntidHendelse Hendelse, string? Tabell) Tolk(string json, string emne)
    {
        try
        {
            using var dok = JsonDocument.Parse(json);
            var rot = dok.RootElement;
            if (rot.ValueKind != JsonValueKind.Object || Tekst(rot, "topic") != emne) return (SanntidHendelse.Annet, null);
            string? status = rot.TryGetProperty("payload", out var innhold) ? Tekst(innhold, "status") : null;
            switch (Tekst(rot, "event"))
            {
                case "postgres_changes":
                    return (SanntidHendelse.Endret, innhold.ValueKind == JsonValueKind.Object && innhold.TryGetProperty("data", out var data) ? Tekst(data, "table") : null);
                case "system":
                    if (status != "ok") return (SanntidHendelse.Feil, null);
                    return (Tekst(innhold, "extension") == "postgres_changes" ? SanntidHendelse.Klar : SanntidHendelse.Annet, null);
                case "phx_reply":
                    return (status == "error" ? SanntidHendelse.Feil : SanntidHendelse.Annet, null);
                case "phx_error" or "phx_close":
                    return (SanntidHendelse.Feil, null);
                default:
                    return (SanntidHendelse.Annet, null);
            }
        }
        catch (JsonException)
        {
            return (SanntidHendelse.Annet, null);
        }
    }

    private static string? Tekst(JsonElement e, string navn) =>
        e.ValueKind == JsonValueKind.Object && e.TryGetProperty(navn, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;
}
