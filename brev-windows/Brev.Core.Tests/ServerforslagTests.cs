using Xunit;

namespace Brev.Core.Tests;

public class ServerforslagTests
{
    [Theory]
    [InlineData("navn@eksempel.no", "mail.eksempel.no", 993, "mail.eksempel.no", 465)]
    [InlineData("Navn@Eksempel.NO", "mail.eksempel.no", 993, "mail.eksempel.no", 465)]
    [InlineData("eksempel.no", "mail.eksempel.no", 993, "mail.eksempel.no", 465)]
    [InlineData("a@gmail.com", "imap.gmail.com", 993, "smtp.gmail.com", 465)]
    [InlineData("a@hotmail.com", "outlook.office365.com", 993, "smtp-mail.outlook.com", 587)]
    [InlineData("a@outlook.com", "outlook.office365.com", 993, "smtp-mail.outlook.com", 587)]
    [InlineData("a@live.no", "outlook.office365.com", 993, "smtp-mail.outlook.com", 587)]
    [InlineData("a@icloud.com", "imap.mail.me.com", 993, "smtp.mail.me.com", 587)]
    [InlineData("a@yahoo.com", "imap.mail.yahoo.com", 993, "smtp.mail.yahoo.com", 465)]
    [InlineData("", "", 993, "", 465)]
    [InlineData("a@", "", 993, "", 465)]
    [InlineData("a@localhost", "", 993, "", 465)]
    public void Foreslar_servere(string adresse, string imap, int imapPort, string smtp, int smtpPort)
    {
        var f = Serverforslag.For(adresse);
        Assert.Equal(imap, f.Imap);
        Assert.Equal(imapPort, f.ImapPort);
        Assert.Equal(smtp, f.Smtp);
        Assert.Equal(smtpPort, f.SmtpPort);
    }

    [Fact]
    public void Proton_gir_forklaring_og_ingen_servere()
    {
        var f = Serverforslag.For("a@proton.me");
        Assert.Equal("", f.Imap);
        Assert.NotNull(f.Merknad);
        Assert.Null(Serverforslag.For("a@eksempel.no").Merknad);
    }
}
