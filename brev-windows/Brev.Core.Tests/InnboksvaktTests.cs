using Brev.Core;
using Xunit;

namespace Brev.Core.Tests;

public class InnboksvaktTests
{
    [Theory]
    [InlineData("""{"topic":"realtime:brev-innboks","event":"postgres_changes","payload":{"data":{"type":"UPDATE"},"ids":[1]},"ref":null}""", VaktHendelse.Endret)]
    [InlineData("""{"topic":"realtime:brev-innboks","event":"system","payload":{"extension":"postgres_changes","status":"ok","message":"Subscribed to PostgreSQL"},"ref":null}""", VaktHendelse.Klar)]
    [InlineData("""{"topic":"realtime:brev-innboks","event":"system","payload":{"extension":"postgres_changes","status":"error"},"ref":null}""", VaktHendelse.Feil)]
    [InlineData("""{"topic":"realtime:brev-innboks","event":"phx_reply","payload":{"status":"ok","response":{}},"ref":"1"}""", VaktHendelse.Annet)]
    [InlineData("""{"topic":"realtime:brev-innboks","event":"phx_reply","payload":{"status":"error","response":{}},"ref":"1"}""", VaktHendelse.Feil)]
    [InlineData("""{"topic":"realtime:brev-innboks","event":"phx_close","payload":{},"ref":null}""", VaktHendelse.Feil)]
    [InlineData("""{"topic":"phoenix","event":"phx_reply","payload":{"status":"ok"},"ref":"1"}""", VaktHendelse.Annet)]
    [InlineData("ikke json", VaktHendelse.Annet)]
    public void Tolk(string melding, VaktHendelse forventet) => Assert.Equal(forventet, Innboksvakt.Tolk(melding));
}
