using System;
using System.IO;
using System.Net.Http;
using System.Net.Sockets;
using System.Text.Json;
using System.Threading.Tasks;
using Brev.Core;

namespace Brev.Win.Services
{
    /// <summary>
    /// Norsk tekst for en feil, til feilbanneret (gjennomgang 21.12.2026: rå, ofte engelsk systemtekst fra
    /// unntak skal ikke vises Tor). E-postfeil (<see cref="MailException"/>) er alt norske. Den tekniske
    /// teksten står fortsatt i loggen og i app_feil (via «Kopier feilteksten»), så Claude finner den.
    /// </summary>
    public static class Feiltekst
    {
        public static string Norsk(Exception? feil)
        {
            if (feil == null)
            {
                return "Noe gikk galt. Feilen er lagret, så Claude finner den.";
            }
            if (feil is AggregateException samlet && samlet.InnerExceptions.Count == 1)
            {
                return Norsk(samlet.InnerExceptions[0]);
            }
            switch (feil)
            {
                case FeilTalemodell modell:
                    return modell.Message;
                case MailException epost:
                    return epost.Message;
                case KontosynkException synk:
                    return synk.Message;
                case GoogleAuthException google:
                    return google.Message;
                case HttpRequestException http when http.StatusCode != null:
                    int kode = (int)http.StatusCode;
                    return kode switch
                    {
                        401 or 403 => "Tjenesten godtok ikke innloggingen. Logg inn på nytt og prøv igjen.",
                        404 => "Tjenesten fant ikke det Brev spurte etter.",
                        408 or 504 => "Tjenesten svarte ikke i tide. Prøv igjen om litt.",
                        429 => "Tjenesten har fått for mange forespørsler. Prøv igjen om et minutt.",
                        >= 500 => "Tjenesten har en feil hos seg selv akkurat nå. Prøv igjen om litt.",
                        _ => "Tjenesten sa nei til forespørselen. Prøv igjen.",
                    };
                case HttpRequestException:
                case SocketException:
                    return "Fikk ikke kontakt med tjenesten. Sjekk nettforbindelsen og prøv igjen.";
                case TaskCanceledException:
                case TimeoutException:
                    return "Det tok for lang tid. Sjekk nettforbindelsen og prøv igjen.";
                case OperationCanceledException:
                    return "Det ble avbrutt før det var ferdig.";
                case UnauthorizedAccessException:
                    return "Windows ga ikke Brev lov til å bruke fila eller mappa.";
                case FileNotFoundException:
                case DirectoryNotFoundException:
                    return "Fila finnes ikke lenger der Brev ventet den.";
                case IOException:
                    return "Fila er i bruk eller kunne ikke leses. Lukk programmet som har den åpen og prøv igjen.";
                case JsonException:
                    return "Fikk et svar Brev ikke forsto.";
                case System.ComponentModel.Win32Exception:
                    return "Windows fant ikke noe program som kan åpne dette.";
                default:
                    return "Noe uventet gikk galt (" + feil.GetType().Name + "). Feilen er lagret, så Claude finner den.";
            }
        }
    }
}
