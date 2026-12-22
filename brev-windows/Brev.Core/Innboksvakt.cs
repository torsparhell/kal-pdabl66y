using System.Net.WebSockets;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Brev.Core;

/// <summary>Hva en melding fra Realtime betyr for Brev.</summary>
public enum VaktHendelse
{
    /// <summary>Livstegn og annet som ikke angår innboksen.</summary>
    Annet,
    /// <summary>Abonnementet er på plass: fra nå av kommer endringene.</summary>
    Klar,
    /// <summary>E-post er kommet i innboksen eller borte fra den.</summary>
    Endret,
    /// <summary>Serveren avviste eller lukket abonnementet: koble til på nytt.</summary>
    Feil,
}

/// <summary>
/// «Innboksen endret» (bv 34): holder én åpen forbindelse til Supabase Realtime og sier fra når Brev-lytteren
/// har sett ny e-post, eller e-post som er borte (arkivert på iPhone, i Gmail på nett e.l.). Raden
/// brev_innboks_signal sier bare NÅR noe skjedde, aldri noe om e-posten. Kobler seg til igjen selv etter
/// nettbrudd og dvale. Hver gang abonnementet er på plass, sier den fra én gang, siden noe kan ha skjedd før det sto.
/// </summary>
public sealed class Innboksvakt : IDisposable
{
    private const string Emne = "realtime:brev-innboks";
    private static readonly TimeSpan Livstegn = TimeSpan.FromSeconds(25);
    /// <summary>Serveren svarer på hvert livstegn. Er det stille lenger enn dette, er forbindelsen død (for eksempel etter dvale).</summary>
    private static readonly TimeSpan Stille = TimeSpan.FromSeconds(60);

    private readonly Func<CancellationToken, Task<string?>> _tilgang;
    private readonly Action<string>? _logg;
    private readonly CancellationTokenSource _slutt = new();
    private int _startet;
    private volatile bool _tilkoblet;

    /// <param name="tilgang">Gyldig tilgangsnøkkel, eller null når ingen er innlogget eller nettet er borte.</param>
    public Innboksvakt(Func<CancellationToken, Task<string?>> tilgang, Action<string>? logg = null)
    {
        _tilgang = tilgang ?? throw new ArgumentNullException(nameof(tilgang));
        _logg = logg;
    }

    /// <summary>Innboksen bør hentes. Kommer på en bakgrunnstråd.</summary>
    public event Action? Endret;

    /// <summary>Abonnementet står, så endringer meldes med en gang.</summary>
    public bool Tilkoblet => _tilkoblet;

    public void Start()
    {
        if (Interlocked.Exchange(ref _startet, 1) == 0) _ = Task.Run(() => KjorAsync(_slutt.Token));
    }

    public void Dispose() => _slutt.Cancel();

    private async Task KjorAsync(CancellationToken ct)
    {
        var pause = TimeSpan.FromSeconds(2);
        while (!ct.IsCancellationRequested)
        {
            var start = DateTime.UtcNow;
            try
            {
                var nokkel = await _tilgang(ct).ConfigureAwait(false);
                if (nokkel != null) await OktAsync(nokkel, ct).ConfigureAwait(false);
            }
            catch (Exception) when (ct.IsCancellationRequested)
            {
                return;
            }
            catch (Exception feil)
            {
                if (_tilkoblet) _logg?.Invoke("Innboksvakt: forbindelsen ble brutt (" + feil.Message + "). Kobler til på nytt.");
                else if (pause < TimeSpan.FromSeconds(4)) _logg?.Invoke("Innboksvakt: fikk ikke koblet til (" + feil.Message + "). Prøver igjen.");
            }
            if (_tilkoblet)
            {
                _tilkoblet = false;
                // Bare etter en økt som varte: brytes den rett etter tilkobling gang på gang, skal pausene bli lengre
                if (DateTime.UtcNow - start > TimeSpan.FromMinutes(1)) pause = TimeSpan.FromSeconds(2);
            }
            try { await Task.Delay(pause, ct).ConfigureAwait(false); }
            catch (OperationCanceledException) { return; }
            pause = TimeSpan.FromSeconds(Math.Min(pause.TotalSeconds * 2, 60));
        }
    }

    /// <summary>Én forbindelse, til den brytes (kaster alltid når den er over).</summary>
    private async Task OktAsync(string nokkel, CancellationToken ct)
    {
        using var okt = CancellationTokenSource.CreateLinkedTokenSource(ct);
        using var ws = new ClientWebSocket();
        okt.CancelAfter(Stille);
        await ws.ConnectAsync(new Uri(Kontosynk.Adresse.Replace("https://", "wss://", StringComparison.Ordinal)
            + "/realtime/v1/websocket?apikey=" + Kontosynk.Nokkel + "&vsn=1.0.0"), okt.Token).ConfigureAwait(false);
        await SendAsync(ws, BliMed(nokkel), okt.Token).ConfigureAwait(false);

        var livstegn = LivstegnAsync(ws, nokkel, okt.Token);
        Task<WebSocketReceiveResult>? mottak = null;
        try
        {
            var buffer = new byte[16 * 1024];
            using var melding = new MemoryStream();
            while (true)
            {
                mottak = ws.ReceiveAsync(buffer, okt.Token);
                if (await Task.WhenAny(mottak, livstegn).ConfigureAwait(false) == livstegn)
                    await livstegn.ConfigureAwait(false); // kaster grunnen til at den stoppet
                var del = await mottak.ConfigureAwait(false);
                if (del.MessageType == WebSocketMessageType.Close) throw new IOException("serveren lukket forbindelsen");
                melding.Write(buffer, 0, del.Count);
                if (!del.EndOfMessage) continue;
                var tekst = Encoding.UTF8.GetString(melding.GetBuffer(), 0, (int)melding.Length);
                melding.SetLength(0);
                okt.CancelAfter(Stille); // serveren lever

                switch (Tolk(tekst))
                {
                    case VaktHendelse.Klar:
                        if (!_tilkoblet) _logg?.Invoke("Innboksvakt: tilkoblet – ny og flyttet e-post meldes med en gang");
                        _tilkoblet = true;
                        Endret?.Invoke(); // noe kan ha skjedd før abonnementet sto (eller mens forbindelsen var borte)
                        break;
                    case VaktHendelse.Endret:
                        _logg?.Invoke("Innboksvakt: innboksen er endret");
                        Endret?.Invoke();
                        break;
                    case VaktHendelse.Feil:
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
            try { await livstegn.ConfigureAwait(false); } catch (Exception) { /* økta er over */ }
            try { if (mottak != null) await mottak.ConfigureAwait(false); } catch (Exception) { /* økta er over */ }
        }
    }

    /// <summary>Livstegn, og ny tilgangsnøkkel når den gamle er byttet ut (den varer en time).</summary>
    private async Task LivstegnAsync(ClientWebSocket ws, string nokkel, CancellationToken ct)
    {
        while (true)
        {
            await Task.Delay(Livstegn, ct).ConfigureAwait(false);
            // Uten avbrudd: serveren bytter fornyingsnøkkel, og den nye må rekke å bli lagret
            var ny = await _tilgang(CancellationToken.None).ConfigureAwait(false) ?? throw new IOException("ikke innlogget, eller uten nett");
            if (ny != nokkel)
            {
                nokkel = ny;
                await SendAsync(ws, Melding(Emne, "access_token", new JsonObject { ["access_token"] = ny }), ct).ConfigureAwait(false);
            }
            await SendAsync(ws, Melding("phoenix", "heartbeat", new JsonObject()), ct).ConfigureAwait(false);
        }
    }

    private static Task SendAsync(ClientWebSocket ws, string tekst, CancellationToken ct) =>
        ws.SendAsync(Encoding.UTF8.GetBytes(tekst), WebSocketMessageType.Text, endOfMessage: true, ct);

    private static string Melding(string emne, string hendelse, JsonObject innhold) =>
        new JsonObject { ["topic"] = emne, ["event"] = hendelse, ["payload"] = innhold, ["ref"] = "1", ["join_ref"] = "1" }.ToJsonString();

    private static string BliMed(string nokkel) => Melding(Emne, "phx_join", new JsonObject
    {
        ["config"] = new JsonObject
        {
            ["postgres_changes"] = new JsonArray(new JsonObject
            {
                ["event"] = "UPDATE",
                ["schema"] = "public",
                ["table"] = "brev_innboks_signal",
            }),
        },
        ["access_token"] = nokkel,
    });

    /// <summary>Hva en melding fra Realtime betyr.</summary>
    public static VaktHendelse Tolk(string json)
    {
        try
        {
            using var dok = JsonDocument.Parse(json);
            var rot = dok.RootElement;
            if (rot.ValueKind != JsonValueKind.Object || Tekst(rot, "topic") != Emne) return VaktHendelse.Annet;
            var status = rot.TryGetProperty("payload", out var innhold) ? Tekst(innhold, "status") : null;
            return Tekst(rot, "event") switch
            {
                "postgres_changes" => VaktHendelse.Endret,
                "system" => status == "ok"
                    ? (Tekst(innhold, "extension") == "postgres_changes" ? VaktHendelse.Klar : VaktHendelse.Annet)
                    : VaktHendelse.Feil,
                "phx_reply" => status == "error" ? VaktHendelse.Feil : VaktHendelse.Annet,
                "phx_error" or "phx_close" => VaktHendelse.Feil,
                _ => VaktHendelse.Annet,
            };
        }
        catch (JsonException)
        {
            return VaktHendelse.Annet;
        }
    }

    private static string? Tekst(JsonElement e, string navn) =>
        e.ValueKind == JsonValueKind.Object && e.TryGetProperty(navn, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;
}
