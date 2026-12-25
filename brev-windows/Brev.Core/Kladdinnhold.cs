using MimeKit;

namespace Brev.Core;

/// <summary>
/// Hele innholdet i en kladd fra Kladd-mappa på serveren (laget på iPhone, Mac, i Gmail eller av Claude), så den kan
/// skrives videre på uten at noe blir borte: blindkopi, hvilken e-post den svarer på, HTML-en med bilder og vedleggene.
/// </summary>
public sealed record Kladdinnhold
{
    public IReadOnlyList<EmailAddress> To { get; init; } = Array.Empty<EmailAddress>();
    public IReadOnlyList<EmailAddress> Cc { get; init; } = Array.Empty<EmailAddress>();
    public IReadOnlyList<EmailAddress> Bcc { get; init; } = Array.Empty<EmailAddress>();
    public string? Html { get; init; }
    public string? Text { get; init; }
    /// <summary>Message-ID til e-posten kladden svarer på (uten vinkelparenteser).</summary>
    public string? InReplyTo { get; init; }
    public IReadOnlyList<string> References { get; init; } = Array.Empty<string>();
    public bool Important { get; init; }
    public bool ReadReceipt { get; init; }
    /// <summary>Brevs egne hoder (X-Brev-…).</summary>
    public IReadOnlyDictionary<string, string> ExtraHeaders { get; init; } = new Dictionary<string, string>();
    /// <summary>Vedleggene, og bildene som står inni teksten (de har ContentId).</summary>
    public IReadOnlyList<OutgoingAttachment> Attachments { get; init; } = Array.Empty<OutgoingAttachment>();

    /// <summary>Leser alt fra den hentede e-posten.</summary>
    public static Kladdinnhold Les(MimeMessage mime)
    {
        ArgumentNullException.ThrowIfNull(mime);
        var html = mime.HtmlBody;
        var tekst = mime.TextBody;
        var vedlegg = new List<OutgoingAttachment>();
        bool settHtml = false, settTekst = false;
        foreach (var del in mime.BodyParts)
        {
            if (del is TextPart tp && !tp.IsAttachment && string.IsNullOrWhiteSpace(tp.FileName))
            {
                if (tp.IsHtml)
                {
                    // Apple Mail deler teksten i flere HTML-deler når det står vedlegg imellom: alle skal med
                    if (settHtml && html != null) html += tp.Text;
                    settHtml = true;
                    continue;
                }
                if (tp.IsPlain)
                {
                    if (settTekst && html == null && tekst != null) tekst += "\n" + tp.Text;
                    settTekst = true;
                    continue;
                }
            }
            if (del is MessagePart melding)
            {
                using var ut = new MemoryStream();
                melding.Message?.WriteTo(ut);
                vedlegg.Add(new OutgoingAttachment("Videresendt e-post.eml", "message/rfc822", ut.ToArray()));
                continue;
            }
            if (del is not MimePart part) continue;
            using var minne = new MemoryStream();
            part.Content?.DecodeTo(minne);
            var cid = (part.ContentId ?? "").Trim().Trim('<', '>').Trim();
            var iTeksten = cid.Length > 0 && part.ContentType.IsMimeType("image", "*")
                && html != null && html.Contains("cid:" + cid, StringComparison.Ordinal);
            var navn = (part.FileName ?? "").Trim();
            if (navn.Length == 0) navn = iTeksten ? "Bilde" : "Vedlegg";
            vedlegg.Add(new OutgoingAttachment(navn, part.ContentType.MimeType, minne.ToArray(), iTeksten ? cid : null));
        }

        var viktig = (mime.Headers["X-Priority"] ?? "").TrimStart().StartsWith('1')
            || string.Equals((mime.Headers["Importance"] ?? "").Trim(), "high", StringComparison.OrdinalIgnoreCase);
        var egne = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (var h in mime.Headers)
        {
            if (h.Field.StartsWith("X-Brev-", StringComparison.OrdinalIgnoreCase)) egne[h.Field] = h.Value.Trim();
        }
        return new Kladdinnhold
        {
            To = Adresser(mime.To),
            Cc = Adresser(mime.Cc),
            Bcc = Adresser(mime.Bcc),
            Html = string.IsNullOrWhiteSpace(html) ? null : MessageComposer.UtenGoogleOmdirigeringHtml(html),
            Text = tekst,
            InReplyTo = string.IsNullOrWhiteSpace(mime.InReplyTo) ? null : mime.InReplyTo.Trim().Trim('<', '>').Trim(),
            References = mime.References.ToList(),
            Important = viktig,
            ReadReceipt = !string.IsNullOrWhiteSpace(mime.Headers["Disposition-Notification-To"]),
            ExtraHeaders = egne,
            Attachments = vedlegg,
        };
    }

    private static IReadOnlyList<EmailAddress> Adresser(InternetAddressList liste) =>
        liste.Mailboxes.Where(m => !string.IsNullOrWhiteSpace(m.Address)).Select(m => new EmailAddress((m.Name ?? "").Trim(), m.Address)).ToList();
}
