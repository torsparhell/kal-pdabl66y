using System;
using System.IO;
using System.Net.Http;
using System.Net.Sockets;
using System.Text.Json;
using System.Threading.Tasks;

namespace Felles.Core;

/// <summary>En feil med norsk melding som kan vises rett til Tor.</summary>
public class NorskFeil : Exception
{
    public NorskFeil(string melding, Exception? indre = null) : base(melding, indre) { }
}

/// <summary>
/// Norsk tekst og kort kode for en feil, til feilbanneret. Rå systemtekst (ofte engelsk) vises aldri; den står i loggen
/// og i app_feil, så Claude finner den.
/// </summary>
public static class Feiltekst
{
    public static string Norsk(Exception? feil)
    {
        switch (feil)
        {
            case null:
                return "Noe gikk galt. Feilen er lagret, så Claude finner den.";
            case AggregateException { InnerExceptions.Count: 1 } samlet:
                return Norsk(samlet.InnerExceptions[0]);
            case NorskFeil or SupabaseFeil:
                return feil.Message;
            case HttpRequestException { StatusCode: not null } http:
                return (int)http.StatusCode.Value switch
                {
                    401 or 403 => "Tjenesten godtok ikke innloggingen. Logg inn på nytt og prøv igjen.",
                    404 => "Tjenesten fant ikke det appen spurte etter.",
                    408 or 504 => "Tjenesten svarte ikke i tide. Prøv igjen om litt.",
                    429 => "Tjenesten har fått for mange forespørsler. Prøv igjen om et minutt.",
                    >= 500 => "Tjenesten har en feil hos seg selv akkurat nå. Prøv igjen om litt.",
                    _ => "Tjenesten sa nei til forespørselen. Prøv igjen.",
                };
            case HttpRequestException or SocketException:
                return "Fikk ikke kontakt med tjenesten. Sjekk nettforbindelsen og prøv igjen.";
            case TaskCanceledException or TimeoutException:
                return "Det tok for lang tid. Sjekk nettforbindelsen og prøv igjen.";
            case OperationCanceledException:
                return "Det ble avbrutt før det var ferdig.";
            case UnauthorizedAccessException:
                return "Windows ga ikke appen lov til å bruke fila eller mappa.";
            case FileNotFoundException or DirectoryNotFoundException:
                return "Fila finnes ikke lenger der appen ventet den.";
            case IOException:
                return "Fila er i bruk eller kunne ikke leses. Lukk programmet som har den åpen og prøv igjen.";
            case JsonException:
                return "Fikk et svar appen ikke forsto.";
            default:
                return "Noe uventet gikk galt (" + feil.GetType().Name + "). Feilen er lagret, så Claude finner den.";
        }
    }

    /// <summary>Kort, stabil feilkode: «HTTP 403», «Uten nett · SocketException (HostNotFound)» eller typen feil.</summary>
    public static string Kode(Exception? feil)
    {
        switch (feil)
        {
            case null:
                return "Ukjent";
            case AggregateException { InnerExceptions.Count: 1 } samlet:
                return Kode(samlet.InnerExceptions[0]);
            case SupabaseFeil { Status: int status }:
                return "HTTP " + status;
            case SupabaseFeil s:
                Exception? indre = s.InnerException is HttpRequestException { InnerException: not null } h ? h.InnerException : s.InnerException;
                return (s.UtenNett ? "Uten nett" : "Innlogging") + (indre == null ? "" : " · " + Kode(indre));
            case NorskFeil { InnerException: not null } n:
                return Kode(n.InnerException);
            case SocketException sokkel:
                return nameof(SocketException) + " (" + sokkel.SocketErrorCode + ")";
            case HttpRequestException { StatusCode: not null } http:
                return "HTTP " + (int)http.StatusCode.Value;
            case System.Runtime.InteropServices.COMException com:
                return nameof(System.Runtime.InteropServices.COMException) + " (0x" + com.HResult.ToString("X8") + ")";
            default:
                return feil.GetType().Name;
        }
    }
}
