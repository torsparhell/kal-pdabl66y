using System.Text;
using MimeKit;
using Xunit;

namespace Brev.Core.Tests;

/// <summary>En kladd fra serveren skal kunne åpnes og lagres igjen uten at noe blir borte (25.12.2026).</summary>
public class KladdinnholdTests
{
    private static readonly byte[] Png = Convert.FromBase64String(
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==");

    private static MimeMessage FremOgTilbake(OutgoingMessage melding)
    {
        using var strom = new MemoryStream();
        MessageComposer.Build(melding, kladd: true).WriteTo(strom);
        strom.Position = 0;
        return MimeMessage.Load(strom);
    }

    [Fact]
    public void Blindkopi_svarhoder_html_bilder_og_vedlegg_folger_med()
    {
        var melding = new OutgoingMessage
        {
            From = new EmailAddress("Meg", "meg@example.com"),
            To = new[] { new EmailAddress("Kari", "kari@example.org") },
            Bcc = new[] { new EmailAddress("", "skjult@example.net") },
            Subject = "Sv: Møte",
            TextBody = "Hei",
            HtmlBody = "<div><b>Hei</b> <a href=\"https://example.org/a\">her</a><img src=\"cid:logo@x\"></div>",
            InReplyTo = "abc@example.org",
            References = new[] { "rot@example.org", "abc@example.org" },
            Important = true,
            ReadReceipt = true,
            ExtraHeaders = new Dictionary<string, string> { ["X-Brev-Prove"] = "ja" },
            Attachments = new[]
            {
                new OutgoingAttachment("logo.png", "image/png", Png, "logo@x"),
                new OutgoingAttachment("notat.txt", "text/plain", Encoding.UTF8.GetBytes("abc")),
            },
        };

        var lest = Kladdinnhold.Les(FremOgTilbake(melding));

        Assert.Equal("skjult@example.net", Assert.Single(lest.Bcc).Address);
        Assert.Equal("abc@example.org", lest.InReplyTo);
        Assert.Equal(new[] { "rot@example.org", "abc@example.org" }, lest.References);
        Assert.Equal(melding.HtmlBody, lest.Html!.Trim());
        Assert.True(lest.Important);
        Assert.True(lest.ReadReceipt);
        Assert.Equal("ja", lest.ExtraHeaders["X-Brev-Prove"]);
        Assert.Equal(2, lest.Attachments.Count);
        var bilde = lest.Attachments.Single(a => a.ContentId != null);
        Assert.Equal("logo@x", bilde.ContentId);
        Assert.Equal(Png, bilde.Data);
        Assert.Equal("abc", Encoding.UTF8.GetString(lest.Attachments.Single(a => a.FileName == "notat.txt").Data));
    }

    [Fact]
    public void Google_omdirigering_i_html_blir_ekte_lenke()
    {
        Assert.Equal("<a href=\"https://eksempel.no/a?x=1&amp;y=2\">her</a>", MessageComposer.UtenGoogleOmdirigeringHtml(
            "<a href=\"https://www.google.com/url?q=https://eksempel.no/a?x%3D1%26y%3D2&amp;source=gmail&amp;ust=12\">her</a>"));
    }

    [Fact]
    public void Html_blir_rtf_med_formatering_lenker_og_lister()
    {
        var rtf = HtmlTilRtf.Lag("<html><head><style>p{x:y}</style></head><body><p>Hei <b>Kåre</b> &amp; {co}</p>"
            + "<ul><li>en</li><li>to</li></ul><div>Se <a href=\"https://example.org/?a=1&amp;b=2\">siden</a></div></body></html>")!;

        Assert.StartsWith("{\\rtf1", rtf);
        Assert.Contains("{\\b K\\u229?re}", rtf);
        Assert.Contains("\\{co\\}", rtf);
        Assert.Equal(2, rtf.Split("\\pnlvlblt").Length - 1);
        Assert.Contains("HYPERLINK \"https://example.org/?a=1&b=2\"", rtf);
        Assert.DoesNotContain("x:y", rtf);
        // Klammene går opp (de som er skrevet med \ foran, teller ikke)
        var rene = rtf.Replace("\\{", "").Replace("\\}", "");
        Assert.Equal(rene.Count(c => c == '{'), rene.Count(c => c == '}'));
    }

    [Fact]
    public void Bilder_i_html_staar_i_rtf_med_storrelsen_de_vises_med()
    {
        var bilder = new Dictionary<string, RtfBilde> { ["logo@x"] = new(Png, "image/png", 120, 40) };
        var rtf = HtmlTilRtf.Lag("<div>A<img src=\"cid:logo@x\" width=\"120\">B</div>", bilder)!;
        Assert.Contains("\\pngblip", rtf);
        Assert.Contains("\\picwgoal1800\\pichgoal600 89504e47", rtf);
        Assert.Null(HtmlTilRtf.Lag("<div> </div>"));
        Assert.Equal((1, 1), Bildemaal.Les(Png));
    }
}
