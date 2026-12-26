using System.Net.WebSockets;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Felles.Core;

namespace Budsjett.Core;

/// <summary>Sier fra når noe er endret i budsjettet et annet sted.</summary>
public interface ILivesignal
{
    bool Tilkoblet { get; }
    /// <summary>Noe er endret siden sist. Settes også når forbindelsen er ny, for da kan et signal ha gått tapt.</summary>
    bool Endret { get; set; }
    /// <summary>Gjør ingenting når forbindelsen står, eller når det er for tidlig å prøve igjen.</summary>
    void KobleTil();
    void Steng();
}

/// <summary>En tekstkanal til Realtime, så testene slipper nettet.</summary>
internal interface ILivekanal : IDisposable
{
    Task SendAsync(string tekst, CancellationToken avbryt);
    /// <summary>Neste melding, eller null når den andre siden har lukket.</summary>
    Task<string?> MottaAsync(CancellationToken avbryt);
}

/// <summary>
/// Hører etter det tomme signalet databasen sender på emnet «budsjett» når en transaksjon endres (bare for eieren, se
/// supabase/migrasjoner/2026-12-25-budsjett_live_signal.sql). Ingen tall går denne veien. Felles.Core.Sanntid følger
/// tabeller og kan ikke brukes: budsjettets tabeller er ikke åpne for Realtime.
/// </summary>
public sealed class BudsjettLive : ILivesignal, IDisposable
{
    private const string Emne = "realtime:budsjett";
    private static readonly TimeSpan Hjerteslag = TimeSpan.FromSeconds(25);
    private static readonly TimeSpan Stille = TimeSpan.FromSeconds(70);

    private readonly Func<CancellationToken, Task<string?>> _tilgang;
    private readonly Func<CancellationToken, Task<ILivekanal>> _apne;
    private readonly IKlokke _klokke;
    private readonly object _laas = new();
    private CancellationTokenSource? _okt;
    private int _feilet;
    private DateTimeOffset _nesteForsok = DateTimeOffset.MinValue;
    private volatile bool _tilkoblet, _endret;

    /// <param name="tilgang">Gyldig innloggingsnøkkel eller null: <c>SupabaseKlient.TilgangEllerNullAsync</c>.</param>
    public BudsjettLive(Func<CancellationToken, Task<string?>> tilgang, IKlokke? klokke = null) : this(tilgang, Sokkel.ApneAsync, klokke) { }

    internal BudsjettLive(Func<CancellationToken, Task<string?>> tilgang, Func<CancellationToken, Task<ILivekanal>> apne, IKlokke? klokke)
    {
        _tilgang = tilgang;
        _apne = apne;
        _klokke = klokke ?? new Systemklokke();
    }

    public bool Tilkoblet => _tilkoblet;
    public bool Endret { get => _endret; set => _endret = value; }

    /// <summary>Etter brudd ventes det 2, 4, 8 sekunder og så videre, høyst 60.</summary>
    public void KobleTil()
    {
        lock (_laas)
        {
            if (_okt != null || _klokke.Naa < _nesteForsok) return;
            var okt = _okt = new CancellationTokenSource();
            Jobb = Task.Run(() => OktAsync(okt));
        }
    }

    internal Task Jobb { get; private set; } = Task.CompletedTask;

    public void Steng()
    {
        lock (_laas)
        {
            _okt?.Cancel();
            _okt = null;
            _tilkoblet = false;
            _nesteForsok = DateTimeOffset.MinValue;
        }
    }

    public void Dispose() => Steng();

    private async Task OktAsync(CancellationTokenSource okt)
    {
        try { await KjorAsync(okt.Token).ConfigureAwait(false); }
        catch (Exception e) when (e is not OutOfMemoryException) { /* bruddet gir et nytt forsøk */ }
        lock (_laas)
        {
            if (_okt != okt) return;   // stengt eller åpnet på nytt imens
            okt.Cancel();
            _okt = null;
            _tilkoblet = false;
            _feilet++;
            _nesteForsok = _klokke.Naa + TimeSpan.FromSeconds(Math.Min(60, 1 << Math.Min(_feilet, 6)));
        }
    }

    private async Task KjorAsync(CancellationToken avbryt)
    {
        if (await _tilgang(avbryt).ConfigureAwait(false) is not { } nokkel) return;
        using var kanal = await _apne(avbryt).ConfigureAwait(false);
        await kanal.SendAsync(Melding(Emne, "phx_join", new JsonObject
        {
            ["config"] = new JsonObject { ["private"] = true, ["broadcast"] = new JsonObject { ["self"] = false }, ["presence"] = new JsonObject { ["key"] = "" } },
            ["access_token"] = nokkel,
        }, "1"), avbryt).ConfigureAwait(false);

        using var slutt = CancellationTokenSource.CreateLinkedTokenSource(avbryt);
        var sistHort = _klokke.Naa;
        async Task HjerteAsync()
        {
            for (var runde = 1; ; runde++)
            {
                await _klokke.Vent(Hjerteslag, slutt.Token).ConfigureAwait(false);
                // To hjerteslag uten svar: forbindelsen er død
                if (_klokke.Naa - sistHort > Stille) return;
                await kanal.SendAsync(Melding("phoenix", "heartbeat", new JsonObject(), "h" + runde), slutt.Token).ConfigureAwait(false);
                // Innloggingen varer en time. Forbindelsen må få den nye før den gamle går ut
                if (await _tilgang(slutt.Token).ConfigureAwait(false) is { } ny && ny != nokkel)
                {
                    nokkel = ny;
                    await kanal.SendAsync(Melding(Emne, "access_token", new JsonObject { ["access_token"] = ny }, "t" + runde), slutt.Token).ConfigureAwait(false);
                }
            }
        }
        var hjerte = HjerteAsync();
        try
        {
            while (true)
            {
                var mottak = kanal.MottaAsync(slutt.Token);
                if (await Task.WhenAny(mottak, hjerte).ConfigureAwait(false) == hjerte) return;
                if (await mottak.ConfigureAwait(false) is not { } tekst || avbryt.IsCancellationRequested) return;
                sistHort = _klokke.Naa;
                switch (Forsta(tekst))
                {
                    case Livemelding.Koblet:
                        lock (_laas)
                        {
                            if (avbryt.IsCancellationRequested) return;
                            _feilet = 0;
                            _tilkoblet = true;
                        }
                        _endret = true;
                        break;
                    case Livemelding.Endret: _endret = true; break;
                    case Livemelding.Brudd: return;
                }
            }
        }
        finally
        {
            slutt.Cancel();
            try { await hjerte.ConfigureAwait(false); } catch (Exception e) when (e is not OutOfMemoryException) { }
        }
    }

    internal enum Livemelding { Annet, Koblet, Endret, Brudd }

    internal static Livemelding Forsta(string tekst)
    {
        try
        {
            using var dok = JsonDocument.Parse(tekst);
            var o = dok.RootElement;
            if (o.Tekst("topic") != Emne) return Livemelding.Annet;
            var status = o.Felt("payload")?.Tekst("status");
            return o.Tekst("event") switch
            {
                "phx_reply" => status != "ok" ? Livemelding.Brudd : o.Tekst("ref") == "1" ? Livemelding.Koblet : Livemelding.Annet,
                "broadcast" => Livemelding.Endret,
                "phx_error" or "phx_close" => Livemelding.Brudd,
                "system" => status == "error" ? Livemelding.Brudd : Livemelding.Annet,
                _ => Livemelding.Annet,
            };
        }
        catch (JsonException) { return Livemelding.Annet; }
    }

    private static string Melding(string emne, string hendelse, JsonObject innhold, string nr) =>
        new JsonObject { ["topic"] = emne, ["event"] = hendelse, ["ref"] = nr, ["join_ref"] = "1", ["payload"] = innhold }.ToJsonString();

    private sealed class Sokkel : ILivekanal
    {
        private readonly ClientWebSocket _ws = new();

        public static async Task<ILivekanal> ApneAsync(CancellationToken avbryt)
        {
            var s = new Sokkel();
            try
            {
                using var frist = CancellationTokenSource.CreateLinkedTokenSource(avbryt);
                frist.CancelAfter(TimeSpan.FromSeconds(20));
                await s._ws.ConnectAsync(new Uri("wss" + Supabaseprosjekt.Adresse["https".Length..] + "/realtime/v1/websocket?apikey=" + Supabaseprosjekt.Nokkel + "&vsn=1.0.0"), frist.Token).ConfigureAwait(false);
                return s;
            }
            catch
            {
                s.Dispose();
                throw;
            }
        }

        public Task SendAsync(string tekst, CancellationToken avbryt) =>
            _ws.SendAsync(Encoding.UTF8.GetBytes(tekst), WebSocketMessageType.Text, true, avbryt);

        public async Task<string?> MottaAsync(CancellationToken avbryt)
        {
            var buffer = new byte[8192];
            using var melding = new MemoryStream();
            while (true)
            {
                var del = await _ws.ReceiveAsync(buffer, avbryt).ConfigureAwait(false);
                if (del.MessageType == WebSocketMessageType.Close) return null;
                melding.Write(buffer, 0, del.Count);
                if (del.EndOfMessage) return Encoding.UTF8.GetString(melding.GetBuffer(), 0, (int)melding.Length);
            }
        }

        public void Dispose() => _ws.Dispose();
    }
}
