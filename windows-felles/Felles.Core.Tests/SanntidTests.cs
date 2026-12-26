using System.Net;
using System.Net.Sockets;
using System.Net.WebSockets;
using System.Text;
using System.Threading.Channels;
using Xunit;

namespace Felles.Core.Tests;

public class SanntidTests
{
    [Theory]
    [InlineData("""{"topic":"realtime:x","event":"postgres_changes","payload":{"data":{"type":"UPDATE","table":"tasks"},"ids":[1]}}""", SanntidHendelse.Endret, "tasks")]
    [InlineData("""{"topic":"realtime:x","event":"system","payload":{"extension":"postgres_changes","status":"ok"}}""", SanntidHendelse.Klar, null)]
    [InlineData("""{"topic":"realtime:x","event":"system","payload":{"extension":"postgres_changes","status":"error"}}""", SanntidHendelse.Feil, null)]
    [InlineData("""{"topic":"realtime:x","event":"phx_reply","payload":{"status":"ok","response":{}},"ref":"1"}""", SanntidHendelse.Annet, null)]
    [InlineData("""{"topic":"realtime:x","event":"phx_reply","payload":{"status":"error"},"ref":"1"}""", SanntidHendelse.Feil, null)]
    [InlineData("""{"topic":"realtime:x","event":"phx_close","payload":{}}""", SanntidHendelse.Feil, null)]
    [InlineData("""{"topic":"realtime:y","event":"phx_close","payload":{}}""", SanntidHendelse.Annet, null)]
    [InlineData("""{"topic":"phoenix","event":"phx_reply","payload":{"status":"ok"}}""", SanntidHendelse.Annet, null)]
    [InlineData("ikke json", SanntidHendelse.Annet, null)]
    public void Tolk(string melding, SanntidHendelse hendelse, string? tabell) =>
        Assert.Equal((hendelse, tabell), Sanntid.Tolk(melding, "realtime:x"));

    [Fact]
    public async Task Kobler_til_melder_endringer_og_kobler_til_igjen()
    {
        int port;
        using (var l = new TcpListener(IPAddress.Loopback, 0)) { l.Start(); port = ((IPEndPoint)l.LocalEndpoint).Port; }
        using var server = new HttpListener();
        server.Prefixes.Add($"http://localhost:{port}/");
        server.Start();

        string? nokkel = null;
        using var sanntid = new Sanntid(_ => Task.FromResult(nokkel), "gjoremal", new[] { new SanntidTabell("tasks"), new SanntidTabell("lister", "INSERT", "id=eq.5") },
            adresse: $"http://localhost:{port}", livstegn: TimeSpan.FromMilliseconds(200));
        var meldt = Channel.CreateUnbounded<string?>();
        sanntid.Endret += t => { meldt.Writer.TryWrite(t); throw new InvalidOperationException("feil hos mottakeren skal ikke bryte"); };
        sanntid.Start();
        await Task.Delay(100);
        nokkel = "n1";
        sanntid.Vekk(); // ellers ventes pausen ut

        using var frist = new CancellationTokenSource(TimeSpan.FromSeconds(15));
        var ws = await TaImot(server).WaitAsync(frist.Token);
        string bliMed = await Les(ws, frist.Token);
        Assert.Contains("\"topic\":\"realtime:gjoremal\"", bliMed);
        Assert.Contains("\"access_token\":\"n1\"", bliMed);
        Assert.Contains("\"table\":\"tasks\"", bliMed);
        Assert.Contains("\"filter\":\"id=eq.5\"", bliMed);

        await Send(ws, """{"topic":"realtime:gjoremal","event":"system","payload":{"extension":"postgres_changes","status":"ok"}}""");
        Assert.Null(await meldt.Reader.ReadAsync(frist.Token));
        Assert.True(sanntid.Tilkoblet);
        await Send(ws, """{"topic":"realtime:gjoremal","event":"postgres_changes","payload":{"data":{"table":"tasks","type":"DELETE"}}}""");
        Assert.Equal("tasks", await meldt.Reader.ReadAsync(frist.Token));

        nokkel = "n2";
        string melding;
        do melding = await Les(ws, frist.Token); while (melding.Contains("heartbeat"));
        Assert.Contains("\"event\":\"access_token\"", melding);
        Assert.Contains("n2", melding);

        ws.Abort();
        var ny = await TaImot(server).WaitAsync(frist.Token);
        Assert.Contains("phx_join", await Les(ny, frist.Token));
        ny.Abort();
    }

    private static async Task<WebSocket> TaImot(HttpListener server)
    {
        var ctx = await server.GetContextAsync();
        Assert.StartsWith("/realtime/v1/websocket?apikey=", ctx.Request.RawUrl);
        return (await ctx.AcceptWebSocketAsync(null)).WebSocket;
    }

    private static async Task<string> Les(WebSocket ws, CancellationToken ct)
    {
        var b = new byte[8192];
        var r = await ws.ReceiveAsync(b.AsMemory(), ct);
        return Encoding.UTF8.GetString(b, 0, r.Count);
    }

    private static Task Send(WebSocket ws, string tekst) =>
        ws.SendAsync(Encoding.UTF8.GetBytes(tekst).AsMemory(), WebSocketMessageType.Text, true, default).AsTask();
}
