using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Brev.Core;

namespace Brev.Win.Services
{
    /// <summary>
    /// Det ene stedet appen henter e-postmotoren fra: kontolista (%APPDATA%\Brev\kontoer.json),
    /// hemmelighetene (Windows' legitimasjonsbehandling), Google-innloggingen og <see cref="MailService"/>.
    /// </summary>
    public static class Epost
    {
        private static readonly object Laas = new object();
        private static bool _lastet;

        public static ISecretStore Hemmeligheter { get; } = new WindowsHemmeligheter();

        public static AccountStore Kontoer { get; } = new AccountStore(Appmapper.Data);

        public static GoogleAuth Google { get; } = new GoogleAuth(
            new GoogleClientConfig(ByggKonstanter.GoogleClientId, ByggKonstanter.GoogleClientSecret),
            Hemmeligheter);

        public static MailService Tjeneste { get; } = LagTjeneste();

        private static MailService LagTjeneste()
        {
            // Køen foran hver konto skriver i loggen når noe du trykket på gikk foran, eller en henting ble droppet
            MailService.Logg = Logg.Info;
            return new MailService(Hemmeligheter, Google);
        }

        /// <summary>Sendes når en konto er lagt til, endret eller fjernet. Kan komme fra en hvilken som helst tråd.</summary>
        public static event EventHandler? KontoerEndret;

        /// <summary>Leser kontolista første gang. Trygt å kalle flere ganger.</summary>
        public static void LastInn()
        {
            lock (Laas)
            {
                if (_lastet)
                {
                    return;
                }
                _lastet = true;
            }
            try
            {
                Kontoer.Load();
                if (Kontoer.LoadWarning != null)
                {
                    // Fila var ødelagt: Tor må legge til kontoene på nytt, så det skal synes
                    Logg.Info(Kontoer.LoadWarning);
                    Views.Feilbanner.Vis("Kontolista", "Uleselig fil", Kontoer.LoadWarning);
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Lese kontolista", feil);
                Views.Feilbanner.Vis("Kontolista", Views.Feilbanner.Kode(feil),
                    "Kontolista kunne ikke leses fra disken (" + Feiltekst.Norsk(feil) + "). Kontoene er ikke borte – prøv igjen, eller start Brev på nytt.",
                    LesKontolistaPaaNytt, feil);
            }
        }

        /// <summary>«Prøv igjen» i banneret når kontolista ikke kunne leses.</summary>
        private static Task LesKontolistaPaaNytt()
        {
            Kontoer.Load(); // Kaster når det fortsatt ikke går – da viser banneret den nye feilen
            if (Kontoer.LoadWarning != null)
            {
                Views.Feilbanner.Vis("Kontolista", "Uleselig fil", Kontoer.LoadWarning);
            }
            KontoerEndret?.Invoke(null, EventArgs.Empty);
            return Task.CompletedTask;
        }

        public static IReadOnlyList<Account> Alle => Kontoer.Accounts;

        /// <summary>Passordene som gjaldt før du begynte å prøve nye (til kontosynken).</summary>
        public static Passordforsok PassordForsok { get; } = new Passordforsok(Hemmeligheter);

        public static Account? Finn(Guid id) => Kontoer.Find(id);

        /// <summary>Neste ledige kontofarge (samme rekkefølge som på iPhone og Mac).</summary>
        public static int NesteFarge()
        {
            var brukt = new HashSet<int>(Alle.Select(k => k.ColorIndex));
            for (int i = 0; i < Farger.Kontofarger.Length; i++)
            {
                if (!brukt.Contains(i))
                {
                    return i;
                }
            }
            return Alle.Count % Farger.Kontofarger.Length;
        }

        /// <summary>Lagrer en ny eller endret konto og sier fra til resten av appen.</summary>
        public static void Lagre(Account konto)
        {
            Kontoer.Upsert(konto);
            KontoerEndret?.Invoke(null, EventArgs.Empty);
        }

        /// <summary>Fjerner kontoen fra Brev: fra lista, passordet og Google-innloggingen. Ingenting slettes på serveren.</summary>
        public static async Task FjernAsync(Guid id)
        {
            await GlemKontoenAsync(id);
            Kontoer.Remove(id);
            KontoerEndret?.Invoke(null, EventArgs.Empty);
        }

        /// <summary>Kobler fra og sletter passordet og Google-innloggingen til en konto som fjernes (felles for begge veiene).</summary>
        private static async Task GlemKontoenAsync(Guid id)
        {
            try
            {
                await Tjeneste.DisconnectAsync(id);
            }
            catch (Exception feil)
            {
                Logg.Feil("Koble fra kontoen som fjernes", feil);
            }
            try
            {
                Hemmeligheter.Delete(SecretKeys.Password(id));
                Hemmeligheter.Delete(SecretKeys.GammeltServerpassord(id));
                PassordForsok.Glem(id);
                Google.Forget(id);
            }
            catch (Exception feil)
            {
                Logg.Feil("Slette hemmelighetene til kontoen", feil);
            }
        }

        /// <summary>
        /// Kontosynk: bytter ut hele kontolista med den sammenslåtte fra serveren. Kontoene i <paramref name="fjernet"/>
        /// mister passord og Google-innlogging her og kobles fra. Ingenting slettes på e-postserverne.
        /// </summary>
        public static async Task ByttUtAlleAsync(IReadOnlyList<Account> kontoer, IReadOnlyList<Guid> fjernet)
        {
            foreach (Guid id in fjernet)
            {
                await GlemKontoenAsync(id);
            }
            Kontoer.ReplaceAll(kontoer);
            KontoerEndret?.Invoke(null, EventArgs.Empty);
        }

        /// <summary>
        /// «Logg inn med Google» på nytt for en Gmail-konto som har mistet innloggingen. Gir null når det gikk,
        /// ellers en norsk tekst som kan vises (tom tekst når brukeren selv avbrøt).
        /// </summary>
        public static async Task<string?> LoggInnPaaNyttAsync(Account konto)
        {
            try
            {
                GoogleSignInResult svar = await Google.SignInAsync(AapneINettleserAsync, konto.Email);
                if (!string.Equals(svar.Email, konto.Email, StringComparison.OrdinalIgnoreCase))
                {
                    return "Du logget inn som " + svar.Email + ", men kontoen er " + konto.Email + ". Prøv igjen med riktig Google-konto.";
                }
                Google.Remember(konto.Id, svar);
                await Tjeneste.DisconnectAsync(konto.Id);
                KontoerEndret?.Invoke(null, EventArgs.Empty);
                return null;
            }
            catch (GoogleAuthException feil) when (feil.Kind == GoogleAuthErrorKind.Cancelled)
            {
                return "";
            }
            catch (GoogleAuthException feil)
            {
                return Feiltekst.Norsk(feil);
            }
            catch (Exception feil)
            {
                Logg.Feil("Logge inn med Google på nytt", feil);
                return "Google-innloggingen gikk ikke: " + Feiltekst.Norsk(feil);
            }
        }

        /// <summary>
        /// Lagrer et nytt passord for en IMAP-konto og prøver det mot serveren. Gir null når det virker,
        /// ellers en norsk tekst som kan vises. Passordet blir lagret uansett, så det kan prøves igjen senere.
        /// </summary>
        public static async Task<string?> ByttPassordAsync(Account konto, string passord)
        {
            try
            {
                PassordForsok.Prov(konto.Id, Hemmeligheter.Get(SecretKeys.Password(konto.Id)), passord);
                Hemmeligheter.Set(SecretKeys.Password(konto.Id), passord);
                await Tjeneste.DisconnectAsync(konto.Id);
                await Tjeneste.TestConnectionAsync(konto);
                if (PassordForsok.Virket(konto.Id) is string forrige && konto.FraServer)
                {
                    // Kontosynken henter det gamle passordet hvert kvarter til det er byttet på iPhone også
                    SecretKeys.HuskGammelt(Hemmeligheter, konto.Id, forrige);
                }
                KontoerEndret?.Invoke(null, EventArgs.Empty);
                return null;
            }
            catch (MailException feil)
            {
                return Feiltekst.Norsk(feil);
            }
            catch (Exception feil)
            {
                Logg.Feil("Bytte passord", feil);
                return "Passordet kunne ikke lagres – " + Feiltekst.Norsk(feil);
            }
        }

        /// <summary>Chrome finnes via «App Paths» i registeret, så ShellExecute finner chrome.exe uten full sti.</summary>
        private static bool AapneIChrome(Uri adresse)
        {
            try
            {
                // Med ShellExecute kan Process.Start gi null når Chrome alt kjører – lenken åpnes likevel
                using var prosess = System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo("chrome.exe")
                {
                    UseShellExecute = true,
                    Arguments = "\"" + adresse.AbsoluteUri + "\"",
                });
                return true;
            }
            catch (Exception)
            {
                return false; // Chrome er ikke installert
            }
        }

        /// <summary>Navnet kontoen vises med i appen.</summary>
        public static string Navn(Account konto) =>
            !string.IsNullOrWhiteSpace(konto.Label) ? konto.Label
            : !string.IsNullOrWhiteSpace(konto.Email) ? konto.Email
            : "Konto";

        /// <summary>
        /// Åpner en adresse. Nettsider åpnes i Chrome (Tor 20.12.2026 valgte Chrome i stedet for en innebygd
        /// nettleser – der er han logget inn); finnes ikke Chrome, brukes standardnettleseren.
        /// </summary>
        public static async Task AapneINettleserAsync(Uri adresse)
        {
            if ((adresse.Scheme == Uri.UriSchemeHttp || adresse.Scheme == Uri.UriSchemeHttps) && AapneIChrome(adresse))
            {
                return;
            }
            try
            {
                bool ok = await global::Windows.System.Launcher.LaunchUriAsync(adresse);
                if (!ok)
                {
                    Logg.Info("Windows åpnet ikke lenken (" + adresse.Scheme + ").");
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Åpne lenke i nettleseren", feil);
            }
        }
    }
}
