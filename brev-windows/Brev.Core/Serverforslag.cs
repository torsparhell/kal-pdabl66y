namespace Brev.Core;

/// <summary>Servere Brev foreslår ut fra e-postadressen i «Legg til konto».</summary>
/// <param name="Merknad">Kort forklaring når Brev ikke kan foreslå noe (f.eks. Proton), ellers null.</param>
public sealed record ServerForslag(string Imap, int ImapPort, string Smtp, int SmtpPort, string? Merknad = null);

/// <summary>
/// Forslag til IMAP- og SMTP-server. De store tilbyderne har faste navn; for alle andre domener
/// foreslås <c>mail.&lt;domene&gt;</c> for begge (Tor 13.12.2026: det er det webhotellene vanligvis bruker,
/// og imap./smtp. ga sertifikatfeil). Brukeren kan alltid rette det under «Servere».
/// </summary>
public static class Serverforslag
{
    public static ServerForslag For(string? epostEllerDomene)
    {
        var s = (epostEllerDomene ?? "").Trim().ToLowerInvariant();
        var at = s.LastIndexOf('@');
        var domene = at >= 0 ? s[(at + 1)..] : s;
        domene = domene.Trim().TrimEnd('.');

        switch (domene)
        {
            case "":
                return new ServerForslag("", 993, "", 465);
            case "gmail.com":
            case "googlemail.com":
                return new ServerForslag("imap.gmail.com", 993, "smtp.gmail.com", 465);
            case "outlook.com":
            case "hotmail.com":
            case "hotmail.no":
            case "live.com":
            case "live.no":
            case "msn.com":
                return new ServerForslag("outlook.office365.com", 993, "smtp-mail.outlook.com", 587);
            case "icloud.com":
            case "me.com":
            case "mac.com":
                return new ServerForslag("imap.mail.me.com", 993, "smtp.mail.me.com", 587);
            case "yahoo.com":
            case "yahoo.no":
            case "ymail.com":
                return new ServerForslag("imap.mail.yahoo.com", 993, "smtp.mail.yahoo.com", 465);
            case "proton.me":
            case "protonmail.com":
            case "protonmail.ch":
            case "pm.me":
                // Proton har ingen IMAP-server på nettet – bare Proton Mail Bridge på maskinen selv.
                return new ServerForslag("", 993, "", 465,
                    "Proton Mail virker bare gjennom programmet Proton Mail Bridge. Fyll inn serverne, portene og passordet Bridge viser.");
            default:
                return domene.Contains('.')
                    ? new ServerForslag("mail." + domene, 993, "mail." + domene, 465)
                    : new ServerForslag("", 993, "", 465);
        }
    }
}
