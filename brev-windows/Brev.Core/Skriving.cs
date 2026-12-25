using System.Net;
using System.Text;
using System.Text.RegularExpressions;
using MimeKit;
using MimeKit.Utils;

namespace Brev.Core;

/// <summary>Et vedlegg som skal sendes.</summary>
/// <param name="ContentId">
/// Satt når vedlegget er et bilde som står inni teksten (HTML-en peker på det med «cid:…»). Da sendes det
/// sammen med teksten, ikke som eget vedlegg.
/// </param>
public sealed record OutgoingAttachment(string FileName, string ContentType, byte[] Data, string? ContentId = null);

/// <summary>En e-post som skal sendes (eller er under skriving).</summary>
public sealed record OutgoingMessage
{
    public Guid AccountId { get; init; }
    public EmailAddress From { get; init; } = new("", "");
    public IReadOnlyList<EmailAddress> To { get; init; } = Array.Empty<EmailAddress>();
    public IReadOnlyList<EmailAddress> Cc { get; init; } = Array.Empty<EmailAddress>();
    public IReadOnlyList<EmailAddress> Bcc { get; init; } = Array.Empty<EmailAddress>();
    public string Subject { get; init; } = "";
    /// <summary>Ren tekst-utgaven (sendes alltid).</summary>
    public string TextBody { get; init; } = "";
    /// <summary>HTML-utgaven. null = e-posten sendes som ren tekst.</summary>
    public string? HtmlBody { get; init; }
    public IReadOnlyList<OutgoingAttachment> Attachments { get; init; } = Array.Empty<OutgoingAttachment>();
    /// <summary>Message-ID til e-posten det svares på (uten vinkelparenteser).</summary>
    public string? InReplyTo { get; init; }
    public IReadOnlyList<string> References { get; init; } = Array.Empty<string>();
    /// <summary>
    /// Fast Message-ID (uten vinkelparenteser) som brukes ved alle forsøk på å sende samme e-post, så Brev kan
    /// lete den opp i Sendt etter en sending som brøt. null = en ny lages når e-posten bygges.
    /// </summary>
    public string? MessageId { get; init; }
    /// <summary>«Viktig» i arket Sending: X-Priority 1 og Importance high, som iPhone/Mac.</summary>
    public bool Important { get; init; }
    /// <summary>Be om lesekvittering (Disposition-Notification-To til avsenderen).</summary>
    public bool ReadReceipt { get; init; }
    /// <summary>Egne hoder (f.eks. X-Brev-Fiken på bilag som sendes til Fiken, som iPhone/Mac).</summary>
    public IReadOnlyDictionary<string, string>? ExtraHeaders { get; init; }
}

/// <summary>Bygger nye e-poster, svar og videresendinger, og gjør dem om til MIME.</summary>
public static class MessageComposer
{
    public const string VideresendMerke = "---------- Videresendt e-post ----------";

    private const string Skrift = "font-family: 'Segoe UI', -apple-system, Helvetica, Arial, sans-serif";

    private static readonly string[] Måneder =
    {
        "januar", "februar", "mars", "april", "mai", "juni",
        "juli", "august", "september", "oktober", "november", "desember",
    };

    /// <summary>«5. desember 2026 kl. 13:05» – samme form som i iPhone-utgaven, uavhengig av maskinens språk.</summary>
    public static string LongDate(DateTimeOffset date, TimeZoneInfo? timeZone = null)
    {
        var local = TimeZoneInfo.ConvertTime(date, timeZone ?? TimeZoneInfo.Local);
        return $"{local.Day}. {Måneder[local.Month - 1]} {local.Year} kl. {local.Hour:00}:{local.Minute:00}";
    }

    /// <summary>En tom ny e-post fra kontoen.</summary>
    public static OutgoingMessage CreateNew(Account account) => new()
    {
        AccountId = account.Id,
        From = new EmailAddress(account.DisplayName, account.Email),
    };

    /// <summary>
    /// Et svar på <paramref name="original"/>. Emnet får nøyaktig én «Sv:», og originalen siteres under teksten.
    /// </summary>
    /// <param name="body">Innholdet i originalen (null = svar uten sitat).</param>
    /// <param name="replyAll">Ta med de andre mottakerne som kopi.</param>
    /// <param name="ownAddresses">Alle dine egne adresser, så du ikke svarer deg selv.</param>
    /// <param name="ownText">Teksten du har skrevet selv.</param>
    public static OutgoingMessage CreateReply(Account account, MessageSummary original, MessageBody? body, bool replyAll,
        IEnumerable<string>? ownAddresses = null, string ownText = "", TimeZoneInfo? timeZone = null)
    {
        var own = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { account.Email };
        if (ownAddresses != null) foreach (var a in ownAddresses) own.Add(a);

        var to = ReplyRecipients(original, own);
        var cc = replyAll ? OtherRecipients(original, own, to) : new List<EmailAddress>();

        var hode = $"{LongDate(original.Date, timeZone)} skrev {original.FromDisplay}:";
        var sitat = QuoteText(body);

        var references = original.References.Select(ThreadKey.Normalize).Where(r => r.Length > 0).ToList();
        var originalId = TrimId(original.MessageId);
        if (originalId != null && !references.Contains(originalId, StringComparer.OrdinalIgnoreCase)) references.Add(originalId);

        return new OutgoingMessage
        {
            AccountId = account.Id,
            From = new EmailAddress(account.DisplayName, account.Email),
            To = to,
            Cc = cc,
            Subject = Emne.Svar(original.RawSubject.Length > 0 ? original.RawSubject : original.Subject),
            TextBody = body == null ? ownText : ownText + "\n\n" + hode + "\n" + QuotePlain(sitat),
            HtmlBody = body == null ? null : ReplyHtml(ownText, hode, sitat, body.Html),
            InReplyTo = originalId,
            References = references,
        };
    }

    /// <summary>
    /// En videresending av <paramref name="original"/>. Emnet får nøyaktig én «Vs:». Vedleggene må appen
    /// hente (<see cref="MailService.DownloadAttachmentAsync"/>) og sende inn.
    /// </summary>
    public static OutgoingMessage CreateForward(Account account, MessageSummary original, MessageBody? body, string ownText = "",
        IEnumerable<OutgoingAttachment>? attachments = null, TimeZoneInfo? timeZone = null)
    {
        var emne = original.Subject.Length > 0 ? original.Subject : Emne.Ryddet(original.RawSubject);
        var hode = VideresendMerke + "\n"
            + $"Fra: {original.FromDisplay} <{original.FromAddress}>\n"
            + $"Dato: {LongDate(original.Date, timeZone)}\n"
            + $"Emne: {emne}";
        var tekst = QuoteText(body);

        string? html = null;
        if (body != null)
        {
            // HTML fra originalen brukes når den ikke peker på bilder vi ikke sender med
            var innhold = !string.IsNullOrWhiteSpace(body.Html) && !body.Html.Contains("cid:", StringComparison.OrdinalIgnoreCase)
                ? HtmlFragment(body.Html)
                : "<div>" + TextToHtml(tekst) + "</div>";
            html = $"<div style=\"{Skrift}\">" + TextToHtml(ownText) + "</div><br>"
                + $"<div style=\"{Skrift}; color: #6b7280\">" + TextToHtml(hode) + "</div><br>"
                + innhold;
        }

        return new OutgoingMessage
        {
            AccountId = account.Id,
            From = new EmailAddress(account.DisplayName, account.Email),
            Subject = Emne.Videresend(original.RawSubject.Length > 0 ? original.RawSubject : original.Subject),
            TextBody = ownText + "\n\n" + hode + "\n\n" + tekst,
            HtmlBody = html,
            Attachments = attachments?.ToList() ?? new List<OutgoingAttachment>(),
        };
    }

    // ---- Mottakere ----

    /// <summary>
    /// Hvem «Svar» går til. Svarer du på din egen e-post, går svaret til dem du sendte den til,
    /// ikke til deg selv – som i Mail og Gmail. Ellers Reply-To hvis den finnes, og så avsenderen.
    /// </summary>
    public static IReadOnlyList<EmailAddress> ReplyRecipients(MessageSummary original, ISet<string> ownAddresses)
    {
        if (ownAddresses.Contains(original.FromAddress))
        {
            var til = Unique(original.To, ownAddresses, new HashSet<string>(StringComparer.OrdinalIgnoreCase));
            if (til.Count > 0) return til;
        }
        var reply = original.ReplyTo.FirstOrDefault(a => !string.IsNullOrWhiteSpace(a.Address));
        if (reply != null) return new[] { reply };
        return string.IsNullOrWhiteSpace(original.FromAddress)
            ? Array.Empty<EmailAddress>()
            : new[] { new EmailAddress(original.FromName, original.FromAddress) };
    }

    /// <summary>Andre mottakere enn dem «Svar» går til og deg selv – kopi-feltet i «Svar alle».</summary>
    public static IReadOnlyList<EmailAddress> OtherRecipients(MessageSummary original, ISet<string> ownAddresses, IEnumerable<EmailAddress> replyTo)
    {
        var seen = new HashSet<string>(replyTo.Select(a => a.Address), StringComparer.OrdinalIgnoreCase);
        var source = ownAddresses.Contains(original.FromAddress) ? original.Cc : original.To.Concat(original.Cc);
        return Unique(source, ownAddresses, seen);
    }

    private static List<EmailAddress> Unique(IEnumerable<EmailAddress> source, ISet<string> own, HashSet<string> seen)
    {
        var result = new List<EmailAddress>();
        foreach (var a in source)
        {
            if (string.IsNullOrWhiteSpace(a.Address) || own.Contains(a.Address) || !seen.Add(a.Address)) continue;
            result.Add(a);
        }
        return result;
    }

    // ---- Sitat ----

    /// <summary>Teksten som siteres: ren tekst-utgaven, ellers HTML-en gjort om til tekst.</summary>
    public static string QuoteText(MessageBody? body)
    {
        if (body == null) return "";
        if (!string.IsNullOrWhiteSpace(body.Text)) return body.Text.ReplaceLineEndings("\n").Trim();
        if (!string.IsNullOrWhiteSpace(body.Html)) return HtmlToText(body.Html);
        return "";
    }

    private static readonly Regex GoogleOmdirigering = new(
        @"https?://(?:www\.)?google\.com/url\?(?:[^\s""<>]*?&)?q=([^&\s""<>]+)[^\s""<>]*",
        RegexOptions.CultureInvariant, TimeSpan.FromMilliseconds(200));

    /// <summary>
    /// Gmail-koblingen Claude lager kladder med, gjør lenker om til Google-viderekoblinger
    /// (www.google.com/url?q=&lt;lenke&gt;&amp;source=gmail…). Her blir de til den ekte adressen igjen
    /// (som ComposeContext.utenGoogleOmdirigering på iPhone/Mac, 18.12.2026).
    /// </summary>
    public static string UtenGoogleOmdirigering(string tekst)
    {
        if (string.IsNullOrEmpty(tekst) || !tekst.Contains("google.com/url?")) return tekst;
        try
        {
            return GoogleOmdirigering.Replace(tekst, m =>
            {
                string ekte = Uri.UnescapeDataString(m.Groups[1].Value);
                if (!ekte.StartsWith("http://", StringComparison.Ordinal) && !ekte.StartsWith("https://", StringComparison.Ordinal))
                    return m.Value;
                return ekte.StartsWith("http://docs.google.com", StringComparison.Ordinal) ? "https://" + ekte[7..] : ekte;
            });
        }
        catch (RegexMatchTimeoutException)
        {
            return tekst;
        }
    }

    private static readonly Regex GoogleOmdirigeringHtml = new(
        @"https?://(?:www\.)?google\.com/url\?(?:[^\s""'<>]*?(?:&amp;|&))?q=([^&\s""'<>]+)[^\s""'<>]*",
        RegexOptions.CultureInvariant, TimeSpan.FromMilliseconds(500));

    /// <summary>Som <see cref="UtenGoogleOmdirigering"/>, for HTML (adressen kodes igjen, og «&amp;amp;» skiller feltene).</summary>
    public static string UtenGoogleOmdirigeringHtml(string html)
    {
        if (string.IsNullOrEmpty(html) || !html.Contains("google.com/url?")) return html;
        try
        {
            return GoogleOmdirigeringHtml.Replace(html, m =>
            {
                var ekte = Uri.UnescapeDataString(m.Groups[1].Value);
                if (!ekte.StartsWith("http://", StringComparison.Ordinal) && !ekte.StartsWith("https://", StringComparison.Ordinal))
                    return m.Value;
                if (ekte.StartsWith("http://docs.google.com", StringComparison.Ordinal)) ekte = "https://" + ekte[7..];
                return WebUtility.HtmlEncode(ekte);
            });
        }
        catch (RegexMatchTimeoutException)
        {
            return html;
        }
    }

    /// <summary>Hver linje med «&gt; » foran (standard for sitat i ren tekst).</summary>
    public static string QuotePlain(string text) =>
        string.Join("\n", text.ReplaceLineEndings("\n").Split('\n').Select(l => "> " + l));

    private static string ReplyHtml(string ownText, string hode, string sitat, string? originalHtml)
    {
        // HTML fra originalen brukes når den ikke peker på bilder vi ikke sender med.
        // Linjeskift som <br>, ikke «white-space: pre-wrap»: Outlook dropper den stilen når det siterer videre.
        var innhold = !string.IsNullOrWhiteSpace(originalHtml) && !originalHtml.Contains("cid:", StringComparison.OrdinalIgnoreCase)
            ? HtmlFragment(originalHtml)
            : "<div>" + TextToHtml(Regex.Replace(sitat, @"\n{3,}", "\n\n")) + "</div>";
        return $"<div style=\"{Skrift}\">" + TextToHtml(ownText) + "</div><br>"
            + "<div style=\"color: #6b7280\">" + WebUtility.HtmlEncode(hode) + "</div>"
            + "<blockquote type=\"cite\" style=\"margin: 6px 0 0 0; padding-left: 12px; border-left: 3px solid #34c759\">"
            + innhold + "</blockquote>";
    }

    /// <summary>Ren tekst som trygg HTML med &lt;br&gt; for linjeskift.</summary>
    public static string TextToHtml(string text) =>
        WebUtility.HtmlEncode(text.ReplaceLineEndings("\n")).Replace("\n", "<br>");

    /// <summary>Innholdet i &lt;body&gt; (eller hele HTML-en når den ikke har noen body), så den kan settes inn i et sitat.</summary>
    internal static string HtmlFragment(string html)
    {
        var m = Regex.Match(html, @"<body\b[^>]*>(.*?)</body\s*>", RegexOptions.IgnoreCase | RegexOptions.Singleline);
        var inner = m.Success ? m.Groups[1].Value : html;
        // Skript skal aldri følge med videre
        return Regex.Replace(inner, @"<script\b.*?</script\s*>", "", RegexOptions.IgnoreCase | RegexOptions.Singleline);
    }

    /// <summary>Enkel omgjøring fra HTML til tekst (til sitat i ren tekst-utgaven).</summary>
    public static string HtmlToText(string html)
    {
        var s = Regex.Replace(html, @"<(script|style|head)\b.*?</\1\s*>", "", RegexOptions.IgnoreCase | RegexOptions.Singleline);
        s = Regex.Replace(s, @"\s+", " ");
        s = Regex.Replace(s, @"<br\s*/?>", "\n", RegexOptions.IgnoreCase);
        s = Regex.Replace(s, @"</(p|div|tr|h[1-6]|li|blockquote|table)\s*>", "\n", RegexOptions.IgnoreCase);
        s = Regex.Replace(s, @"<[^>]+>", "");
        s = WebUtility.HtmlDecode(s).Replace(' ', ' ');
        s = string.Join("\n", s.Split('\n').Select(l => l.Trim()));
        s = Regex.Replace(s, @"\n{3,}", "\n\n");
        return s.Trim();
    }

    // ---- MIME ----

    /// <summary>
    /// Gjør e-posten om til MIME: ren tekst + HTML som alternativer, vedlegg, og In-Reply-To/References for svar.
    /// </summary>
    /// <exception cref="MailException">E-posten mangler avsender eller mottaker.</exception>
    /// <param name="kladd">En kladd kan mangle mottaker, og en adresse som ikke er skrevet ferdig, hoppes over.</param>
    public static MimeMessage Build(OutgoingMessage message, DateTimeOffset? date = null, bool kladd = false)
    {
        ArgumentNullException.ThrowIfNull(message);
        if (string.IsNullOrWhiteSpace(message.From.Address))
            throw new MailException(MailErrorKind.InvalidMessage, "E-posten mangler avsenderadresse. Sjekk e-postadressen på kontoen i Innstillinger.", message.AccountId);
        if (!kladd && message.To.Count + message.Cc.Count + message.Bcc.Count == 0)
            throw new MailException(MailErrorKind.InvalidMessage, "E-posten har ingen mottaker. Skriv inn minst én adresse i Til-feltet.", message.AccountId);

        var mime = new MimeMessage();
        mime.From.Add(ToMailbox(message.From, message.AccountId));
        void Mottakere(InternetAddressList liste, IEnumerable<EmailAddress> adresser)
        {
            foreach (var a in adresser)
            {
                try { liste.Add(ToMailbox(a, message.AccountId)); }
                catch (MailException) when (kladd) { /* ikke skrevet ferdig ennå */ }
            }
        }
        Mottakere(mime.To, message.To);
        Mottakere(mime.Cc, message.Cc);
        Mottakere(mime.Bcc, message.Bcc);
        mime.Subject = message.Subject ?? "";
        mime.Date = date ?? DateTimeOffset.Now;

        mime.MessageId = TrimId(message.MessageId) ?? NewMessageId(message.From.Address);

        var replyId = TrimId(message.InReplyTo);
        if (replyId != null)
        {
            try { mime.InReplyTo = replyId; }
            catch (ArgumentException) { mime.Headers.Replace(HeaderId.InReplyTo, "<" + replyId + ">"); }
        }
        foreach (var r in message.References)
        {
            var id = TrimId(r);
            if (id != null) mime.References.Add(id);
        }

        var builder = new BodyBuilder { TextBody = (message.TextBody ?? "").ReplaceLineEndings("\r\n") };
        if (!string.IsNullOrEmpty(message.HtmlBody)) builder.HtmlBody = message.HtmlBody;
        foreach (var attachment in message.Attachments)
        {
            if (!ContentType.TryParse(attachment.ContentType, out var type) || type == null)
                type = new ContentType("application", "octet-stream");
            var navn = string.IsNullOrWhiteSpace(attachment.FileName) ? "vedlegg" : attachment.FileName;
            // Bilde inni teksten: følger HTML-en (multipart/related) og vises der «cid:…» står
            if (!string.IsNullOrWhiteSpace(attachment.ContentId) && !string.IsNullOrEmpty(message.HtmlBody)
                && message.HtmlBody.Contains("cid:" + attachment.ContentId, StringComparison.Ordinal))
            {
                var bilde = builder.LinkedResources.Add(navn, attachment.Data, type);
                bilde.ContentId = attachment.ContentId;
                continue;
            }
            builder.Attachments.Add(navn, attachment.Data, type);
        }
        mime.Body = builder.ToMessageBody();
        if (message.ExtraHeaders != null)
        {
            foreach (var hode in message.ExtraHeaders)
            {
                // Bare egne X-hoder med trygge tegn (aldri linjeskift)
                if (hode.Key.StartsWith("X-", StringComparison.OrdinalIgnoreCase) && hode.Key.All(c => char.IsLetterOrDigit(c) || c == '-'))
                    mime.Headers.Replace(hode.Key, hode.Value.Replace("\r", " ").Replace("\n", " "));
            }
        }
        if (message.Important)
        {
            mime.Headers.Replace("X-Priority", "1");
            mime.Headers.Replace("Importance", "high");
        }
        if (message.ReadReceipt)
        {
            mime.Headers.Replace("Disposition-Notification-To", ToMailbox(message.From, message.AccountId).ToString(true));
        }
        return mime;
    }

    /// <summary>
    /// Hele e-posten som rå MIME-tekst uten Bcc-hodet (til «Send senere», der serveren sender den – brev_planlagt.raw).
    /// Blindkopiene står bare i konvolutten (mottakerlista), aldri i selve e-posten.
    /// </summary>
    public static string BuildRaw(OutgoingMessage message)
    {
        MimeMessage mime = Build(message);
        // Vanlig sending gjør dette selv: æøå kodes, og ingen linje blir lengre enn e-posttjenerne tar imot. Uten det
        // gikk «Send senere» ut som rå tekst på én lang linje (25.12.2026)
        mime.Prepare(EncodingConstraint.SevenBit);
        FormatOptions valg = FormatOptions.Default.Clone();
        valg.HiddenHeaders.Add(HeaderId.Bcc);
        using var minne = new MemoryStream();
        mime.WriteTo(valg, minne);
        return System.Text.Encoding.UTF8.GetString(minne.ToArray());
    }

    /// <summary>En ny, unik Message-ID (uten vinkelparenteser) med domenet til avsenderadressen.</summary>
    public static string NewMessageId(string? fromAddress)
    {
        var address = (fromAddress ?? "").Trim();
        var at = address.LastIndexOf('@');
        var domain = at >= 0 && at < address.Length - 1 ? address[(at + 1)..] : "localhost";
        return MimeUtils.GenerateMessageId(domain);
    }

    private static MailboxAddress ToMailbox(EmailAddress address, Guid accountId)
    {
        var text = (address.Address ?? "").Trim();
        if (text.Length == 0 || !text.Contains('@') || text.Any(char.IsWhiteSpace))
            throw Ugyldig();
        try { return new MailboxAddress(string.IsNullOrWhiteSpace(address.Name) ? null : address.Name.Trim(), text); }
        catch (ParseException) { throw Ugyldig(); } // for eksempel «kari@»

        MailException Ugyldig() => new(MailErrorKind.InvalidMessage,
            $"«{text}» er ikke en gyldig e-postadresse. Rett adressen og prøv igjen.", accountId);
    }

    /// <summary>Message-ID uten vinkelparenteser, eller null når den er tom.</summary>
    private static string? TrimId(string? id)
    {
        if (string.IsNullOrWhiteSpace(id)) return null;
        var s = id.Trim().Trim('<', '>').Trim();
        return s.Length == 0 ? null : s;
    }
}
