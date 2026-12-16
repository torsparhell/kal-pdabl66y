using MimeKit;
using Xunit;

namespace Brev.Core.Tests;

public class KalenderTests
{
    // Slik Outlook svarer på en invitasjon: METHOD:REPLY og én deltaker med PARTSTAT
    private const string OutlookSvar =
        "BEGIN:VCALENDAR\r\nMETHOD:REPLY\r\nPRODID:Microsoft Exchange Server 2010\r\nVERSION:2.0\r\n" +
        "BEGIN:VEVENT\r\n" +
        "ATTENDEE;PARTSTAT=ACCEPTED;CN=\"Kari Nordmann\":mailto:kari@eksempel.no\r\n" +
        "SUMMARY;LANGUAGE=nb-NO:Accepted: Orientering om budsjett til styre\r\n møtet\r\n" +
        "DTSTART:20270203T080000Z\r\nDTEND:20270203T090000Z\r\n" +
        "END:VEVENT\r\nEND:VCALENDAR\r\n";

    [Fact]
    public void Leser_svar_fra_Outlook()
    {
        var info = Kalender.Les(OutlookSvar);
        Assert.NotNull(info);
        Assert.Equal("REPLY", info!.Metode);
        Assert.Equal(Motesvar.Godtatt, info.Svar);
        Assert.Equal("Kari Nordmann", info.SvarFra);
        // Brettede linjer limes sammen
        Assert.Equal("Accepted: Orientering om budsjett til styremøtet", info.Tittel);
        Assert.Equal(new DateTimeOffset(2027, 2, 3, 8, 0, 0, TimeSpan.Zero), info.Start);
    }

    [Fact]
    public void Linja_sier_hvem_som_svarte_og_hva()
    {
        var linje = Kalender.Linje(Kalender.Les(OutlookSvar));
        Assert.StartsWith("Kari Nordmann har godtatt: Orientering om budsjett til styremøtet · ", linje);
        Assert.Contains("2027", linje);
    }

    [Theory]
    [InlineData("DECLINED", "har avslått")]
    [InlineData("TENTATIVE", "har svart kanskje på")]
    public void Avslag_og_kanskje(string status, string ventet)
    {
        var ics = OutlookSvar.Replace("PARTSTAT=ACCEPTED", "PARTSTAT=" + status);
        Assert.Contains(ventet, Kalender.Linje(Kalender.Les(ics)));
    }

    [Fact]
    public void Avsenderen_brukes_naar_kalenderen_ikke_har_navn()
    {
        var ics = OutlookSvar.Replace(";CN=\"Kari Nordmann\"", "").Replace("mailto:kari@eksempel.no", "");
        Assert.StartsWith("Ola har godtatt", Kalender.Linje(Kalender.Les(ics), "Ola"));
    }

    [Fact]
    public void Heldag_og_tidssone()
    {
        var heldag = Kalender.Les("BEGIN:VCALENDAR\nMETHOD:REQUEST\nBEGIN:VEVENT\nSUMMARY:Dugnad\nDTSTART;VALUE=DATE:20270203\nEND:VEVENT\nEND:VCALENDAR");
        Assert.True(heldag!.Heldag);
        Assert.Equal("ons. 3. feb. 2027", Kalender.Naar(heldag));
        Assert.StartsWith("Invitasjon: Dugnad", Kalender.Linje(heldag));

        var utc = Kalender.Les(OutlookSvar)!;
        Assert.Equal("ons. 3. feb. 2027 kl. 08:00", Kalender.Naar(utc, TimeZoneInfo.Utc));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("Hei, dette er ikke en kalender")]
    [InlineData("BEGIN:VCALENDAR\nEND:VCALENDAR")]
    public void Ikke_kalender_gir_null(string? tekst)
    {
        Assert.Null(Kalender.Les(tekst));
        Assert.Equal("", Kalender.Linje(Kalender.Les(tekst)));
    }

    [Fact]
    public void Kalenderdelen_leses_fra_hele_eposten()
    {
        var alternativ = new MultipartAlternative
        {
            new TextPart("plain") { Text = "" },
            new TextPart("calendar") { Text = OutlookSvar },
        };
        var melding = new MimeMessage { Subject = "Accepted: Orientering", Body = alternativ };
        var innhold = MailService.FromWholeMessage(melding);
        Assert.NotNull(innhold.Calendar);
        Assert.Contains("PARTSTAT=ACCEPTED", innhold.Calendar);
    }

    [Theory]
    [InlineData(null, false)]
    [InlineData("<html><head><style>p{color:red}</style></head><body><div>&nbsp;</div></body></html>", false)]
    [InlineData("<p>Hei</p>", true)]
    [InlineData("<img src=\"cid:x\">", true)]
    public void Html_med_innhold(string? html, bool ventet)
    {
        Assert.Equal(ventet, Lesetekst.HarInnhold(html));
    }

    [Fact]
    public void Tom_epost_far_en_linje()
    {
        Assert.Equal("Denne e-posten har ingen tekst.", Lesetekst.Tom(new MessageBody()));
        var medVedlegg = new MessageBody { Attachments = new[] { new AttachmentInfo("faktura.pdf", 10, "application/pdf", "2") } };
        Assert.Contains("faktura.pdf", Lesetekst.Tom(medVedlegg));
    }
}
