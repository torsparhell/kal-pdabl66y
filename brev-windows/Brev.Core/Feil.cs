using System.Net.Sockets;
using MailKit;
using MailKit.Net.Imap;
using MailKit.Net.Smtp;
using MailKit.Security;

namespace Brev.Core;

/// <summary>Hva slags feil det er, så appen kan velge riktig hjelp (f.eks. vise innloggingsknappen).</summary>
public enum MailErrorKind
{
    /// <summary>Ingen kontakt med serveren (nett, servernavn, port, tidsavbrudd).</summary>
    Network,
    /// <summary>Serveren godtok ikke brukernavn/passord.</summary>
    Authentication,
    /// <summary>Passordet er ikke lagret på denne maskinen.</summary>
    MissingPassword,
    /// <summary>Google-innloggingen mangler eller har gått ut.</summary>
    NeedsGoogleSignIn,
    /// <summary>Serverens sertifikat ble ikke godtatt.</summary>
    Certificate,
    /// <summary>Mappen finnes ikke.</summary>
    FolderMissing,
    /// <summary>E-posten finnes ikke lenger der appen trodde (flyttet eller slettet et annet sted).</summary>
    MessageMissing,
    /// <summary>Serveren avviste kommandoen.</summary>
    Server,
    /// <summary>E-posten kan ikke sendes slik den er (mangler mottaker o.l.).</summary>
    InvalidMessage,
    Unknown,
    /// <summary>
    /// Sendingen brøt etter at SMTP-serveren hadde begynt å ta imot innholdet (DATA/BDAT), uten at den svarte.
    /// E-posten KAN være sendt: sjekk Sendt før den prøves igjen, så den ikke kommer fram to ganger.
    /// </summary>
    MaybeSent,
}

/// <summary>
/// Feil fra e-postmotoren. <see cref="Exception.Message"/> er norsk, sier hva som skjedde og hva
/// brukeren kan gjøre, og kan vises direkte. Den tekniske feilen ligger i InnerException (til feilloggen).
/// </summary>
public sealed class MailException : Exception
{
    public MailErrorKind Kind { get; }
    public Guid? AccountId { get; }

    public MailException(MailErrorKind kind, string message, Guid? accountId = null, Exception? inner = null) : base(message, inner)
    {
        Kind = kind;
        AccountId = accountId;
    }
}

internal static class MailErrors
{
    /// <summary>Navnet kontoen omtales med i feilmeldinger.</summary>
    internal static string Navn(Account account) =>
        !string.IsNullOrWhiteSpace(account.Label) ? account.Label
        : !string.IsNullOrWhiteSpace(account.Email) ? account.Email
        : "kontoen";

    /// <summary>Forbindelsen er borte – verdt å koble til på nytt og prøve én gang til.</summary>
    internal static bool IsConnectionLoss(Exception ex) =>
        ex is ServiceNotConnectedException or ServiceNotAuthenticatedException or IOException or SocketException
            or ImapProtocolException or ObjectDisposedException;

    /// <summary>
    /// Kan e-posten ha kommet fram selv om sendingen feilet? Bare når serveren hadde sagt ja til å ta imot
    /// innholdet (<paramref name="dataStarted"/>: svar på DATA/BDAT) og så ikke svarte med en feilkode.
    /// Før det (tilkobling, innlogging, avsender, mottakere) har serveren ikke fått e-posten, og et nytt
    /// forsøk er trygt. En feilkode fra serveren (<see cref="SmtpCommandException"/>) betyr at den sa nei.
    /// </summary>
    internal static bool SendMayHaveReachedServer(Exception ex, bool dataStarted)
    {
        if (ex is MailException m) return m.Kind == MailErrorKind.MaybeSent;
        if (!dataStarted) return false;
        // Serveren svarte med en feilkode (f.eks. 554 på innholdet): den tok ikke imot e-posten
        if (ex is SmtpCommandException or ServiceNotAuthenticatedException) return false;
        // Tidsavbrudd, brudd, uventet svar eller ukjent feil midt i leveringen: heller sjekke Sendt
        // enn å risikere at e-posten sendes to ganger
        return true;
    }

    /// <summary>Gjør en teknisk feil om til en norsk melding brukeren kan forstå.</summary>
    internal static Exception Translate(Exception ex, Account account, bool sending = false)
    {
        if (ex is MailException or OperationCanceledException) return ex;

        var navn = Navn(account);
        var server = sending ? account.SmtpHost : account.ImapHost;

        switch (ex)
        {
            case GoogleAuthException g:
                var kind = g.Kind switch
                {
                    GoogleAuthErrorKind.Network => MailErrorKind.Network,
                    GoogleAuthErrorKind.NeedsSignIn or GoogleAuthErrorKind.NotConfigured or GoogleAuthErrorKind.Cancelled => MailErrorKind.NeedsGoogleSignIn,
                    _ => MailErrorKind.Server,
                };
                return new MailException(kind, g.Message, account.Id, g);

            case AuthenticationException:
                return account.UsesGoogleLogin
                    ? new MailException(MailErrorKind.NeedsGoogleSignIn,
                        $"Google godtok ikke innloggingen for {navn}. Logg inn med Google på nytt for denne kontoen.", account.Id, ex)
                    : new MailException(MailErrorKind.Authentication,
                        $"Serveren godtok ikke brukernavnet eller passordet for {navn}. Sjekk dem under kontoen i Innstillinger.", account.Id, ex);

            case SslHandshakeException:
                // Oftest feil servernavn: sertifikatet gjelder et annet navn enn det som er skrevet inn
                return new MailException(MailErrorKind.Certificate,
                    $"Serveren {server} viste et sertifikat Brev ikke kunne godta. Servernavnet er trolig feil for {navn}: sjekk hva webhotellet eller e-postleverandøren kaller e-postserveren (ofte mail.<domenet> eller et navn hos webhotellet), og skriv det inn under «Servere».",
                    account.Id, ex);

            case SocketException sok when sok.SocketErrorCode is SocketError.HostNotFound or SocketError.NoData:
                return new MailException(MailErrorKind.Network,
                    $"Fant ikke serveren {server} ({navn}). Navnet kan være feil: sjekk hva webhotellet eller e-postleverandøren kaller e-postserveren, og skriv det inn under «Servere».",
                    account.Id, ex);

            case FolderNotFoundException f:
                return new MailException(MailErrorKind.FolderMissing,
                    $"Mappen «{f.FolderName}» finnes ikke hos {navn}. Oppdater mappelista og prøv igjen.", account.Id, ex);

            case MessageNotFoundException:
                return new MailException(MailErrorKind.MessageMissing,
                    "E-posten finnes ikke lenger i denne mappen. Den kan være flyttet eller slettet fra en annen enhet. Oppdater lista.",
                    account.Id, ex);

            case SmtpCommandException s:
                // Norsk forklaring og serverens feilkode (gjennomgang 21.12.2026: serverens engelske råtekst uten kode)
                return new MailException(MailErrorKind.Server,
                    $"Serveren til {navn} tok ikke imot e-posten (kode {(int)s.StatusCode}): {SmtpForklaring(s)} E-posten er ikke sendt.",
                    account.Id, ex);

            case ImapCommandException i:
                return new MailException(MailErrorKind.Server,
                    $"Serveren til {navn} avviste forespørselen: {Kort(string.IsNullOrWhiteSpace(i.ResponseText) ? i.Message : i.ResponseText)}. Prøv igjen om litt.",
                    account.Id, ex);

            case TimeoutException:
            case SocketException:
            case IOException:
            case ServiceNotConnectedException:
            case ServiceNotAuthenticatedException:
            case ProtocolException:
            case ObjectDisposedException:
                return new MailException(MailErrorKind.Network,
                    sending
                        ? $"Fikk ikke kontakt med {server} for å sende fra {navn}. Sjekk nettforbindelsen og prøv igjen."
                        : $"Fikk ikke kontakt med {server} ({navn}). Sjekk nettforbindelsen og prøv igjen.",
                    account.Id, ex);

            default:
                return new MailException(MailErrorKind.Unknown,
                    $"Noe uventet gikk galt hos {navn} ({ex.GetType().Name}). Prøv igjen. Feilen er lagret, så Claude finner den.",
                    account.Id, ex);
        }
    }

    /// <summary>Norsk forklaring på de vanlige SMTP-kodene; ukjente koder får serverens egen tekst.</summary>
    private static string SmtpForklaring(SmtpCommandException s) => (int)s.StatusCode switch
    {
        550 or 551 or 553 => s.ErrorCode == SmtpErrorCode.RecipientNotAccepted
            ? "en av mottakeradressene finnes ikke eller ble avvist. Sjekk mottakerne og prøv igjen."
            : "avsender eller mottaker ble avvist. Sjekk mottakerne og prøv igjen.",
        552 => "e-posten er for stor (ofte er grensa 25 MB). Ta ut store vedlegg og prøv igjen.",
        554 => "serveren avviste e-posten (ofte som mulig spam). Prøv igjen senere, eller send fra en annen konto.",
        421 or 450 or 451 or 452 => "serveren er opptatt akkurat nå. Prøv igjen om litt.",
        530 or 535 => "serveren godtok ikke innloggingen for sending. Sjekk passordet under kontoen i Innstillinger.",
        _ => "«" + Kort(s.Message) + "». Sjekk mottakerne og prøv igjen.",
    };

    /// <summary>Feilteksten fra serveren på én linje, uten punktum til slutt og ikke lenger enn nødvendig.</summary>
    private static string Kort(string? text)
    {
        var s = (text ?? "").ReplaceLineEndings(" ").Trim().TrimEnd('.');
        if (s.Length > 200) s = s[..200].TrimEnd();
        return s.Length == 0 ? "ukjent feil" : s;
    }
}
