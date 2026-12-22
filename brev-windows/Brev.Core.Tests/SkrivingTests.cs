using System.Text;
using MimeKit;
using Xunit;

namespace Brev.Core.Tests;

public class SkrivingTests
{
    private static readonly Account Konto = new()
    {
        DisplayName = "Meg Selv",
        Label = "Jobb",
        Email = "meg@example.com",
        Username = "meg@example.com",
        ImapHost = "imap.example.com",
        SmtpHost = "smtp.example.com",
    };

    private static MessageSummary Original() => new()
    {
        AccountId = Konto.Id,
        Folder = "INBOX",
        Uid = 7,
        MessageId = "abc@example.org",
        References = new[] { "rot@example.org" },
        FromName = "Kari Nordmann",
        FromAddress = "kari@example.org",
        To = new[] { new EmailAddress("Meg Selv", "meg@example.com"), new EmailAddress("Ola", "ola@example.net") },
        Cc = new[] { new EmailAddress("", "per@example.net"), new EmailAddress("", "MEG@example.com") },
        Subject = "Sv: Møte",
        RawSubject = "SV: Re: ***SPAM*** Møte",
        Date = new DateTimeOffset(2026, 12, 5, 13, 5, 0, TimeSpan.Zero),
    };

    private static readonly MessageBody Innhold = new() { Text = "Hei\nPasser tirsdag?", Html = "<html><body><p>Hei</p><p>Passer tirsdag?</p></body></html>" };

    [Fact]
    public void Lang_dato_er_norsk_uansett_maskinens_spraak()
    {
        Assert.Equal("5. desember 2026 kl. 13:05", MessageComposer.LongDate(new DateTimeOffset(2026, 12, 5, 13, 5, 0, TimeSpan.Zero), TimeZoneInfo.Utc));
        Assert.Equal("17. mai 2026 kl. 08:00", MessageComposer.LongDate(new DateTimeOffset(2026, 5, 17, 10, 0, 0, TimeSpan.FromHours(2)), TimeZoneInfo.Utc));
    }

    [Fact]
    public void Svar_gaar_til_avsenderen_med_en_Sv_og_sitat()
    {
        var svar = MessageComposer.CreateReply(Konto, Original(), Innhold, replyAll: false, ownText: "Ja, det passer.", timeZone: TimeZoneInfo.Utc);

        Assert.Equal(new[] { "kari@example.org" }, svar.To.Select(a => a.Address));
        Assert.Empty(svar.Cc);
        Assert.Equal("Sv: Møte", svar.Subject);
        Assert.Equal("abc@example.org", svar.InReplyTo);
        Assert.Equal(new[] { "rot@example.org", "abc@example.org" }, svar.References);
        Assert.Equal("Ja, det passer.\n\n5. desember 2026 kl. 13:05 skrev Kari Nordmann:\n> Hei\n> Passer tirsdag?", svar.TextBody);
        Assert.NotNull(svar.HtmlBody);
        Assert.Contains("Ja, det passer.", svar.HtmlBody);
        Assert.Contains("<blockquote type=\"cite\"", svar.HtmlBody);
        Assert.Contains("<p>Passer tirsdag?</p>", svar.HtmlBody);
        Assert.DoesNotContain("<body", svar.HtmlBody);
    }

    [Fact]
    public void Svar_alle_tar_med_de_andre_men_ikke_deg_selv()
    {
        var svar = MessageComposer.CreateReply(Konto, Original(), Innhold, replyAll: true, timeZone: TimeZoneInfo.Utc);

        Assert.Equal(new[] { "kari@example.org" }, svar.To.Select(a => a.Address));
        Assert.Equal(new[] { "ola@example.net", "per@example.net" }, svar.Cc.Select(a => a.Address));
    }

    [Fact]
    public void Svar_paa_egen_epost_gaar_til_dem_du_sendte_til()
    {
        var egen = Original() with { FromName = "Meg Selv", FromAddress = "meg@example.com", To = new[] { new EmailAddress("Ola", "ola@example.net") } };

        var svar = MessageComposer.CreateReply(Konto, egen, null, replyAll: true);

        Assert.Equal(new[] { "ola@example.net" }, svar.To.Select(a => a.Address));
        Assert.Equal(new[] { "per@example.net" }, svar.Cc.Select(a => a.Address));
        Assert.Null(svar.HtmlBody);
    }

    [Fact]
    public void Reply_To_brukes_naar_den_finnes()
    {
        var medSvarTil = Original() with { ReplyTo = new[] { new EmailAddress("Liste", "liste@example.org") } };
        var svar = MessageComposer.CreateReply(Konto, medSvarTil, null, replyAll: false);
        Assert.Equal(new[] { "liste@example.org" }, svar.To.Select(a => a.Address));
    }

    [Fact]
    public void Bilder_i_originalen_gjor_at_sitatet_blir_tekst()
    {
        var medBilde = new MessageBody { Text = "Se <bildet>", Html = "<p>Se <img src=\"cid:logo123\"></p>" };
        var svar = MessageComposer.CreateReply(Konto, Original(), medBilde, replyAll: false, timeZone: TimeZoneInfo.Utc);
        Assert.DoesNotContain("cid:", svar.HtmlBody);
        Assert.Contains("Se &lt;bildet&gt;", svar.HtmlBody);
    }

    [Fact]
    public void Videresending_har_en_Vs_og_hode_med_avsender_dato_og_emne()
    {
        var vedlegg = new[] { new OutgoingAttachment("notat.txt", "text/plain", Encoding.UTF8.GetBytes("abc")) };
        var videre = MessageComposer.CreateForward(Konto, Original(), Innhold, "Til orientering.", vedlegg, TimeZoneInfo.Utc);

        Assert.Equal("Vs: Møte", videre.Subject);
        Assert.Empty(videre.To);
        Assert.Null(videre.InReplyTo);
        Assert.Single(videre.Attachments);
        Assert.Equal(
            "Til orientering.\n\n---------- Videresendt e-post ----------\nFra: Kari Nordmann <kari@example.org>\n"
            + "Dato: 5. desember 2026 kl. 13:05\nEmne: Sv: Møte\n\nHei\nPasser tirsdag?",
            videre.TextBody);
        Assert.Contains("Videresendt e-post", videre.HtmlBody);
    }

    [Fact]
    public void Mime_for_svar_har_riktige_hoder()
    {
        var svar = MessageComposer.CreateReply(Konto, Original(), Innhold, replyAll: true, ownText: "Ja.", timeZone: TimeZoneInfo.Utc);
        var mime = MessageComposer.Build(svar, new DateTimeOffset(2026, 12, 6, 9, 0, 0, TimeSpan.Zero));

        Assert.Equal("meg@example.com", mime.From.Mailboxes.Single().Address);
        Assert.Equal("Meg Selv", mime.From.Mailboxes.Single().Name);
        Assert.Equal("kari@example.org", mime.To.Mailboxes.Single().Address);
        Assert.Equal(2, mime.Cc.Mailboxes.Count());
        Assert.Equal("Sv: Møte", mime.Subject);
        Assert.Equal("abc@example.org", mime.InReplyTo);
        Assert.Equal(new[] { "rot@example.org", "abc@example.org" }, mime.References.ToArray());
        Assert.Equal("<abc@example.org>", mime.Headers[HeaderId.InReplyTo]);
        Assert.False(string.IsNullOrEmpty(mime.MessageId));
        Assert.EndsWith("@example.com", mime.MessageId);

        var alternative = Assert.IsType<MultipartAlternative>(mime.Body);
        Assert.Equal(2, alternative.Count);
        Assert.Contains("> Passer tirsdag?", mime.TextBody);
        Assert.Contains("<blockquote", mime.HtmlBody);
    }

    [Fact]
    public void Mime_med_vedlegg_og_bare_tekst()
    {
        var melding = MessageComposer.CreateNew(Konto) with
        {
            To = new[] { new EmailAddress("Kari Nordmann", "kari@example.org") },
            Bcc = new[] { new EmailAddress("", "skjult@example.net") },
            Subject = "Rapport æøå",
            TextBody = "Se vedlegg.\nHilsen meg",
            Attachments = new[] { new OutgoingAttachment("rapport.pdf", "application/pdf", new byte[] { 1, 2, 3, 4 }) },
        };

        var mime = MessageComposer.Build(melding);

        Assert.Equal("Rapport æøå", mime.Subject);
        Assert.Null(mime.HtmlBody);
        Assert.Equal("Se vedlegg.\r\nHilsen meg", mime.TextBody);
        Assert.Equal("skjult@example.net", mime.Bcc.Mailboxes.Single().Address);
        Assert.Null(mime.InReplyTo);
        Assert.Empty(mime.References);

        var vedlegg = Assert.IsType<MimePart>(mime.Attachments.Single());
        Assert.Equal("rapport.pdf", vedlegg.FileName);
        Assert.Equal("application/pdf", vedlegg.ContentType.MimeType);

        // Det ferdige brevet kan leses tilbake igjen, og innholdet er likt
        using var stream = new MemoryStream();
        mime.WriteTo(stream);
        stream.Position = 0;
        var lest = MimeMessage.Load(stream);
        var innhold = MailService.FromWholeMessage(lest);
        Assert.Equal("Se vedlegg.\r\nHilsen meg", innhold.Text?.TrimEnd());
        var info = Assert.Single(innhold.Attachments);
        Assert.Equal("rapport.pdf", info.Name);
        Assert.Equal(4, info.Size);
        Assert.Equal("#0", info.PartId);
    }

    [Fact]
    public void Uten_mottaker_eller_med_ugyldig_adresse_gis_en_forklaring()
    {
        var utenMottaker = MessageComposer.CreateNew(Konto) with { Subject = "Hei" };
        var feil = Assert.Throws<MailException>(() => MessageComposer.Build(utenMottaker));
        Assert.Equal(MailErrorKind.InvalidMessage, feil.Kind);
        Assert.Contains("mottaker", feil.Message);

        var ugyldig = utenMottaker with { To = new[] { new EmailAddress("", "ikke en adresse") } };
        feil = Assert.Throws<MailException>(() => MessageComposer.Build(ugyldig));
        Assert.Equal(MailErrorKind.InvalidMessage, feil.Kind);
    }

    [Fact]
    public void En_kladd_kan_mangle_mottaker_og_ha_en_halvskrevet_adresse()
    {
        var kladd = MessageComposer.CreateNew(Konto) with { Subject = "Hei" };
        Assert.Empty(MessageComposer.Build(kladd, kladd: true).To);

        var halv = kladd with { To = new[] { new EmailAddress("", "kari@"), new EmailAddress("", "ola nord"), new EmailAddress("", "per@example.no") } };
        var til = MessageComposer.Build(halv, kladd: true).To.Mailboxes.Select(m => m.Address).ToList();
        Assert.Contains("per@example.no", til);
        Assert.DoesNotContain("ola nord", til);
    }

    [Fact]
    public void Html_gjores_om_til_tekst_for_sitat()
    {
        var tekst = MessageComposer.HtmlToText("<html><head><style>p{color:red}</style></head><body><p>Hei &amp; hallo</p><div>Linje&nbsp;to<br>Linje tre</div></body></html>");
        Assert.Equal("Hei & hallo\nLinje to\nLinje tre", tekst);
    }

    [Fact]
    public void Samlet_innboks_sorteres_nyeste_forst_paa_tvers_av_kontoer()
    {
        var a = Guid.NewGuid();
        var b = Guid.NewGuid();
        MessageSummary M(Guid konto, uint uid, int dag) => new() { AccountId = konto, Uid = uid, Date = new DateTimeOffset(2026, 12, dag, 12, 0, 0, TimeSpan.Zero) };

        var flettet = MailService.Merge(new IReadOnlyList<MessageSummary>[]
        {
            new[] { M(a, 3, 10), M(a, 2, 5), M(a, 1, 1) },
            new[] { M(b, 9, 8), M(b, 8, 2) },
        });

        Assert.Equal(new[] { 10, 8, 5, 2, 1 }, flettet.Select(m => m.Date.Day));
        Assert.Equal(new[] { a, b, a, b, a }, flettet.Select(m => m.AccountId));
    }

    [Fact]
    public void GoogleOmdirigeringBlirEkteLenke()
    {
        string inn = "Se https://www.google.com/url?q=http://docs.google.com/document/d/abc%3Fx%3D1&source=gmail&ust=123&sa=E og https://www.google.com/url?q=https://eksempel.no/a&sa=E i dag";
        Assert.Equal("Se https://docs.google.com/document/d/abc?x=1 og https://eksempel.no/a i dag",
            MessageComposer.UtenGoogleOmdirigering(inn));
        Assert.Equal("Ingen lenker her", MessageComposer.UtenGoogleOmdirigering("Ingen lenker her"));
    }

    [Fact]
    public void Bilde_inni_teksten_sendes_sammen_med_teksten_ikke_som_vedlegg()
    {
        var melding = new OutgoingMessage
        {
            From = new EmailAddress("Tor", "tor@eksempel.no"),
            To = new[] { new EmailAddress("Kari", "kari@eksempel.no") },
            Subject = "Bilde",
            TextBody = "Se her",
            HtmlBody = "<div>Se her <img src=\"cid:abc@brev\"></div>",
            Attachments = new[]
            {
                new OutgoingAttachment("bilde.png", "image/png", new byte[] { 1, 2, 3 }, "abc@brev"),
                new OutgoingAttachment("tatt-ut.png", "image/png", new byte[] { 4 }, "borte@brev"),
                new OutgoingAttachment("notat.pdf", "application/pdf", new byte[] { 5 }),
            },
        };
        var mime = MessageComposer.Build(melding);
        var deler = mime.BodyParts.OfType<MimeKit.MimePart>().ToList();
        var bilde = deler.Single(d => d.ContentId == "abc@brev");
        Assert.False(bilde.IsAttachment);
        // Et bilde HTML-en ikke peker på (tatt ut av teksten), og vanlige filer, er vanlige vedlegg
        Assert.Equal(new[] { "notat.pdf", "tatt-ut.png" }, mime.Attachments.OfType<MimeKit.MimePart>().Select(a => a.FileName).OrderBy(n => n).ToArray());
        Assert.Contains("cid:abc@brev", mime.HtmlBody);
    }
}
