using System.Net.Sockets;
using MailKit.Net.Smtp;
using MimeKit;
using Xunit;

namespace Brev.Core.Tests;

/// <summary>
/// Sending som brøt: kan e-posten ha kommet fram (sjekk Sendt før nytt forsøk), eller er det trygt å prøve igjen?
/// Og den faste Message-ID-en som gjør at e-posten kan letes opp i Sendt.
/// </summary>
public class SendingTests
{
    private static SmtpCommandException Avvist() =>
        new(SmtpErrorCode.MessageNotAccepted, SmtpStatusCode.TransactionFailed, "Message rejected");

    public static IEnumerable<object[]> Brudd() => new[]
    {
        new object[] { new IOException("Forbindelsen ble brutt") },
        new object[] { new SocketException((int)SocketError.ConnectionReset) },
        new object[] { new TimeoutException("Tidsavbrudd") },
        new object[] { new OperationCanceledException() },
        new object[] { new SmtpProtocolException("Uventet svar") },
        new object[] { new InvalidOperationException("Ukjent") },
    };

    [Theory]
    [MemberData(nameof(Brudd))]
    public void Brudd_foer_innholdet_er_trygt_aa_proeve_igjen(Exception feil)
    {
        Assert.False(MailErrors.SendMayHaveReachedServer(feil, dataStarted: false));
    }

    [Theory]
    [MemberData(nameof(Brudd))]
    public void Brudd_etter_at_innholdet_er_startet_er_usikkert(Exception feil)
    {
        Assert.True(MailErrors.SendMayHaveReachedServer(feil, dataStarted: true));
    }

    [Fact]
    public void Feilkode_fra_serveren_betyr_ikke_sendt()
    {
        Assert.False(MailErrors.SendMayHaveReachedServer(Avvist(), dataStarted: false));
        Assert.False(MailErrors.SendMayHaveReachedServer(Avvist(), dataStarted: true));
    }

    [Fact]
    public void Ferdig_oversatte_feil_beholder_sin_type()
    {
        Assert.False(MailErrors.SendMayHaveReachedServer(new MailException(MailErrorKind.Network, "uten nett"), dataStarted: true));
        Assert.True(MailErrors.SendMayHaveReachedServer(new MailException(MailErrorKind.MaybeSent, "kanskje sendt"), dataStarted: false));
    }

    [Fact]
    public void Merket_settes_naar_serveren_tar_imot_innholdet()
    {
        var request = new TrackedSendRequest(new MimeMessage());
        Assert.False(request.DataStarted);
        request.OnStarted(null!);
        Assert.True(request.DataStarted);
    }

    private static OutgoingMessage Melding(string? messageId) => new()
    {
        From = new EmailAddress("Meg Selv", "meg@example.com"),
        To = new[] { new EmailAddress("Kari", "kari@example.org") },
        Subject = "Hei",
        TextBody = "Hei",
        MessageId = messageId,
    };

    [Fact]
    public void Samme_Message_ID_ved_hvert_forsoek()
    {
        var id = MessageComposer.NewMessageId("meg@example.com");
        Assert.EndsWith("@example.com", id);
        Assert.DoesNotContain("<", id);

        Assert.Equal(id, MessageComposer.Build(Melding(id)).MessageId);
        Assert.Equal(id, MessageComposer.Build(Melding(id)).MessageId);
        Assert.Equal(id, MessageComposer.Build(Melding("<" + id + ">")).MessageId);
    }

    [Fact]
    public void Uten_fast_Message_ID_lages_en_ny()
    {
        var a = MessageComposer.Build(Melding(null)).MessageId;
        var b = MessageComposer.Build(Melding(null)).MessageId;
        Assert.False(string.IsNullOrEmpty(a));
        Assert.NotEqual(a, b);
    }
}
