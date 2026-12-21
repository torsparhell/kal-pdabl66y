using System.Text.Json.Serialization;

namespace Brev.Core;

/// <summary>Hvordan kontoen logger inn: vanlig IMAP med passord, eller Gmail med «Logg inn med Google».</summary>
[JsonConverter(typeof(AccountKindJsonConverter))]
public enum AccountKind
{
    Imap,
    Gmail,
}

/// <summary>Skriver kontotypen som «imap»/«gmail», slik iPhone- og Mac-utgaven gjør.</summary>
internal sealed class AccountKindJsonConverter : JsonConverter<AccountKind>
{
    public override AccountKind Read(ref System.Text.Json.Utf8JsonReader reader, Type typeToConvert, System.Text.Json.JsonSerializerOptions options)
    {
        var text = reader.TokenType == System.Text.Json.JsonTokenType.String ? reader.GetString() : null;
        return string.Equals(text, "gmail", StringComparison.OrdinalIgnoreCase) ? AccountKind.Gmail : AccountKind.Imap;
    }

    public override void Write(System.Text.Json.Utf8JsonWriter writer, AccountKind value, System.Text.Json.JsonSerializerOptions options) =>
        writer.WriteStringValue(value == AccountKind.Gmail ? "gmail" : "imap");
}

/// <summary>Spesialmappene Brev kjenner til.</summary>
public enum MailFolderKind
{
    Inbox,
    Sent,
    Drafts,
    Archive,
    Trash,
    Spam,
}

/// <summary>En e-postadresse med valgfritt navn.</summary>
public sealed record EmailAddress(string Name, string Address)
{
    /// <summary>Navnet hvis det finnes, ellers adressen.</summary>
    [JsonIgnore]
    public string Display => string.IsNullOrWhiteSpace(Name) ? Address : Name;
}

/// <summary>
/// En e-postkonto. Passord og Google-nøkler ligger ALDRI her – de ligger i <see cref="ISecretStore"/>.
/// Feltnavnene i JSON er de samme som i iPhone- og Mac-utgaven.
/// </summary>
public sealed record Account
{
    [JsonPropertyName("id")] public Guid Id { get; init; } = Guid.NewGuid();
    /// <summary>Navnet som står som avsender.</summary>
    [JsonPropertyName("displayName")] public string DisplayName { get; init; } = "";
    /// <summary>Kort navn i appen, f.eks. «Gmail».</summary>
    [JsonPropertyName("label")] public string Label { get; init; } = "";
    [JsonPropertyName("email")] public string Email { get; init; } = "";
    [JsonPropertyName("username")] public string Username { get; init; } = "";
    [JsonPropertyName("imapHost")] public string ImapHost { get; init; } = "";
    [JsonPropertyName("imapPort")] public int ImapPort { get; init; } = 993;
    [JsonPropertyName("smtpHost")] public string SmtpHost { get; init; } = "";
    [JsonPropertyName("smtpPort")] public int SmtpPort { get; init; } = 465;
    [JsonPropertyName("kind")] public AccountKind Kind { get; init; } = AccountKind.Imap;
    /// <summary>Signatur som settes inn nederst i nye e-poster og svar.</summary>
    [JsonPropertyName("signature")] public string? Signature { get; init; }
    /// <summary>Kontofargen (plass i fargelista, samme liste som iPhone og Mac). Vises som strek foran avsenderen.</summary>
    [JsonPropertyName("colorIndex")] public int ColorIndex { get; init; }
    /// <summary>
    /// Kontoen er hentet fra serveren (kontosynk, 16.12.2026): følger kontolista på iPhone og forsvinner her når
    /// den fjernes der. Gmail-kontoer som er hentet, logger inn med korte nøkler fra serveren. Bare i Windows-appen.
    /// </summary>
    [JsonPropertyName("fraServer")] public bool FraServer { get; init; }
    /// <summary>
    /// Skjul dubletter i innboksen (Tor 18.12.2026, som «hideInbox» på iPhone og Mac): e-post som også ligger i en
    /// annen konto (sparhell videresendes til Gmail), vises bare én gang. Det som bare finnes her, vises alltid.
    /// Arkiver, slett, lest og festet gjøres på alle kopiene. Følger kontosynken (brev_push_kontoer.skjul_innboks).
    /// </summary>
    [JsonPropertyName("hideInbox")] public bool? HideInbox { get; init; }

    /// <summary>Kontoen viser bare det som ikke ligger i en annen innboks (se <see cref="HideInbox"/>).</summary>
    [JsonIgnore] public bool SkjulerDubletter => HideInbox == true;

    /// <summary>Gmail legger sendt e-post i Sendt selv. Andre servere trenger at appen lagrer en kopi.</summary>
    [JsonIgnore] public bool ServerSavesSent => Kind == AccountKind.Gmail;

    /// <summary>Gmail logges inn med Google (OAuth). Andre kontoer bruker passord.</summary>
    [JsonIgnore] public bool UsesGoogleLogin => Kind == AccountKind.Gmail;

    /// <summary>Brukernavnet ved innlogging (e-postadressen hvis brukernavn ikke er fylt ut).</summary>
    [JsonIgnore] public string LoginName => string.IsNullOrWhiteSpace(Username) ? Email : Username;

    /// <summary>Ny Gmail-konto med Googles faste servere.</summary>
    public static Account ForGmail(string email, string displayName) => new()
    {
        DisplayName = displayName,
        Label = "Gmail",
        Email = email,
        Username = email,
        ImapHost = "imap.gmail.com",
        ImapPort = 993,
        SmtpHost = "smtp.gmail.com",
        SmtpPort = 465,
        Kind = AccountKind.Gmail,
    };
}

/// <summary>Én e-post i en liste (bare hodet – selve innholdet hentes ved behov).</summary>
public sealed record MessageSummary
{
    public Guid AccountId { get; init; }
    /// <summary>Hele mappenavnet på serveren («INBOX», «[Gmail]/Sent Mail» …).</summary>
    public string Folder { get; init; } = "INBOX";
    public uint Uid { get; init; }
    /// <summary>Mappens UIDVALIDITY da lista ble hentet (0 = ukjent).</summary>
    public uint UidValidity { get; init; }
    /// <summary>Message-ID uten vinkelparenteser.</summary>
    public string? MessageId { get; init; }
    public string? InReplyTo { get; init; }
    public IReadOnlyList<string> References { get; init; } = Array.Empty<string>();
    /// <summary>Samme nøkkel for alle e-poster i samme samtale (se <see cref="ThreadKey"/>).</summary>
    public string ThreadKey { get; init; } = "";
    public string FromName { get; init; } = "";
    public string FromAddress { get; init; } = "";
    public IReadOnlyList<EmailAddress> To { get; init; } = Array.Empty<EmailAddress>();
    public IReadOnlyList<EmailAddress> Cc { get; init; } = Array.Empty<EmailAddress>();
    public IReadOnlyList<EmailAddress> ReplyTo { get; init; } = Array.Empty<EmailAddress>();
    /// <summary>Emnet ryddet for visning: uten spam-merke og med høyst én «Sv:»/«Vs:». Kan være tomt.</summary>
    public string Subject { get; init; } = "";
    /// <summary>Emnet nøyaktig slik det står i e-posten.</summary>
    public string RawSubject { get; init; } = "";
    public string Preview { get; init; } = "";
    public DateTimeOffset Date { get; init; }
    public bool IsRead { get; init; }
    public bool IsFlagged { get; init; }
    /// <summary>Kladd (\Draft). Gmails «All Mail» har også kladdene – de skal aldri stå som kort i en samtale.</summary>
    public bool IsDraft { get; init; }
    public bool HasAttachments { get; init; }

    /// <summary>Entydig ID i appen (konto + mappe + UID).</summary>
    public string Id => $"{AccountId:D}-{Folder}-{Uid}";

    /// <summary>Avsenderens navn, eller adressen når navnet mangler.</summary>
    public string FromDisplay => string.IsNullOrWhiteSpace(FromName) ? FromAddress : FromName;
}

/// <summary>Et vedlegg i en e-post (innholdet hentes først når det trengs).</summary>
/// <param name="PartId">Brukes i <see cref="MailService.DownloadAttachmentAsync"/>.</param>
public sealed record AttachmentInfo(string Name, long Size, string ContentType, string PartId);

/// <summary>Et bilde som står inne i teksten (vises via «cid:»-lenker i HTML-en).</summary>
public sealed record InlineImage(string ContentId, string ContentType, byte[] Data);

/// <summary>Innholdet i én e-post.</summary>
public sealed record MessageBody
{
    public string? Html { get; init; }
    public string? Text { get; init; }
    public IReadOnlyList<AttachmentInfo> Attachments { get; init; } = Array.Empty<AttachmentInfo>();
    /// <summary>Bilder i teksten, slått opp på Content-ID (uten vinkelparenteser).</summary>
    public IReadOnlyDictionary<string, InlineImage> InlineImages { get; init; } =
        new Dictionary<string, InlineImage>();
    /// <summary>
    /// Kalenderdelen (text/calendar eller .ics) som tekst, når e-posten er en møteinvitasjon eller et møtesvar.
    /// Leseren viser en norsk linje om den (se <see cref="Kalender"/>).
    /// </summary>
    public string? Calendar { get; init; }
}

/// <summary>Et gjøremål i Gjøreliste laget fra en e-post (fra brev_oppgaver_for_epost).</summary>
public sealed record EpostGjoremal(string Id, string Tittel, bool Ferdig, bool Stroket, string? Notat, string? Frist, int? Poeng)
{
    public bool Apent => !Ferdig && !Stroket;
}

/// <summary>Et utkast Claude har laget (brev_claude_utkast): finnes i Kladd hos kontoen, med emne og mottaker.</summary>
public sealed record ClaudeUtkastRad(Guid Id, string Konto, string Til, string Emne, string Grunn)
{
    /// <summary>Er denne kladden utkastet? Samme regel som iPhone/Mac: kontoen, emnet og én av mottakerne.</summary>
    public bool Passer(string kontoEpost, MessageSummary kladd) =>
        string.Equals(Konto.Trim(), kontoEpost.Trim(), StringComparison.OrdinalIgnoreCase)
        && string.Equals((kladd.Subject.Length > 0 ? kladd.Subject : kladd.RawSubject).Trim(), Emne.Trim(), StringComparison.OrdinalIgnoreCase)
        && kladd.To.Any(a => string.Equals(a.Address, Til.Trim(), StringComparison.OrdinalIgnoreCase));
}
