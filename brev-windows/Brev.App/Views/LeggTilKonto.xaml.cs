using System;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Brev.Core;
using Brev.Win.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace Brev.Win.Views
{
    /// <summary>
    /// Skjemaet «Legg til e-postkonto»: Gmail (Logg inn med Google) eller annen e-post (IMAP med passord).
    /// «Legg til» prøver innloggingen mot serveren før kontoen lagres; feilen står under skjemaet.
    /// </summary>
    public sealed partial class LeggTilKonto : UserControl
    {
        private bool _fyllerUt;
        private bool _brukernavnEndret;
        private bool _serverEndret;
        private bool _opptatt;
        private CancellationTokenSource? _googleAvbryt;

        public LeggTilKonto()
        {
            InitializeComponent();
            if (!Epost.Google.IsConfigured)
            {
                GmailKnapp.IsEnabled = false;
                GmailUndertekst.Text = "Google-innlogging kommer i neste versjon. Til da: velg «Annen e-post» under og bruk et app-passord fra Google.";
            }
        }

        /// <summary>En konto er lagt til og lagret.</summary>
        public event EventHandler<Account>? KontoLagtTil;

        /// <summary>Skjul overskriften (når skjemaet står under en annen overskrift, som i Innstillinger).</summary>
        public bool VisOverskrift
        {
            get => Overskrift.Visibility == Visibility.Visible;
            set => Overskrift.Visibility = value ? Visibility.Visible : Visibility.Collapsed;
        }

        /// <summary>Tilbake til valget av kontotype, med tomme felt.</summary>
        public void Nullstill()
        {
            _googleAvbryt?.Cancel();
            _fyllerUt = true;
            EpostFelt.Text = "";
            PassordFelt.Password = "";
            NavnFelt.Text = "";
            BrukernavnFelt.Text = "";
            ImapServerFelt.Text = "";
            SmtpServerFelt.Text = "";
            ImapPortFelt.Text = "993";
            SmtpPortFelt.Text = "465";
            _fyllerUt = false;
            _brukernavnEndret = false;
            _serverEndret = false;
            ServerUtvider.IsExpanded = false;
            VisFeil(null);
            VisValgFeil(null);
            VisSteg(Valg);
        }

        private void VisSteg(FrameworkElement steg)
        {
            Valg.Visibility = steg == Valg ? Visibility.Visible : Visibility.Collapsed;
            ImapSkjema.Visibility = steg == ImapSkjema ? Visibility.Visible : Visibility.Collapsed;
            GoogleVenter.Visibility = steg == GoogleVenter ? Visibility.Visible : Visibility.Collapsed;
            GoogleRing.IsActive = steg == GoogleVenter;
        }

        private void Imap_Click(object sender, RoutedEventArgs e)
        {
            VisValgFeil(null);
            VisSteg(ImapSkjema);
            EpostFelt.Focus(FocusState.Programmatic);
        }

        private void Tilbake_Click(object sender, RoutedEventArgs e)
        {
            if (!_opptatt)
            {
                VisFeil(null);
                VisSteg(Valg);
            }
        }

        // ---- Utfylling ut fra adressen ----

        private void Epost_TextChanged(object sender, TextChangedEventArgs e)
        {
            if (_fyllerUt)
            {
                return;
            }
            string adresse = EpostFelt.Text.Trim();
            _fyllerUt = true;
            try
            {
                if (!_brukernavnEndret)
                {
                    BrukernavnFelt.Text = adresse;
                }
                if (!_serverEndret)
                {
                    (string imap, int imapPort, string smtp, int smtpPort) = Forslag(Domene(adresse));
                    ImapServerFelt.Text = imap;
                    ImapPortFelt.Text = imapPort.ToString();
                    SmtpServerFelt.Text = smtp;
                    SmtpPortFelt.Text = smtpPort.ToString();
                }
            }
            finally
            {
                _fyllerUt = false;
            }
        }

        private void Brukernavn_TextChanged(object sender, TextChangedEventArgs e)
        {
            if (!_fyllerUt)
            {
                _brukernavnEndret = true;
            }
        }

        private void Server_TextChanged(object sender, TextChangedEventArgs e)
        {
            if (!_fyllerUt)
            {
                _serverEndret = true;
            }
        }

        private static string Domene(string adresse)
        {
            int at = adresse.LastIndexOf('@');
            return at >= 0 && at < adresse.Length - 1 ? adresse.Substring(at + 1).ToLowerInvariant() : "";
        }

        /// <summary>Servere ut fra domenet: de kjente store, ellers imap./smtp. foran domenet.</summary>
        private static (string Imap, int ImapPort, string Smtp, int SmtpPort) Forslag(string domene)
        {
            switch (domene)
            {
                case "":
                    return ("", 993, "", 465);
                case "gmail.com":
                case "googlemail.com":
                    return ("imap.gmail.com", 993, "smtp.gmail.com", 465);
                case "outlook.com":
                case "hotmail.com":
                case "live.com":
                case "msn.com":
                    return ("outlook.office365.com", 993, "smtp-mail.outlook.com", 587);
                case "icloud.com":
                case "me.com":
                case "mac.com":
                    return ("imap.mail.me.com", 993, "smtp.mail.me.com", 587);
                default:
                    return ("imap." + domene, 993, "smtp." + domene, 465);
            }
        }

        // ---- Legg til (IMAP) ----

        private async void LeggTil_Click(object sender, RoutedEventArgs e)
        {
            if (_opptatt)
            {
                return;
            }

            string adresse = EpostFelt.Text.Trim();
            string passord = PassordFelt.Password;
            string imap = ImapServerFelt.Text.Trim();
            string smtp = SmtpServerFelt.Text.Trim();
            string brukernavn = BrukernavnFelt.Text.Trim();

            if (!adresse.Contains('@') || Domene(adresse).Length == 0)
            {
                VisFeil("Skriv inn hele e-postadressen, for eksempel navn@eksempel.no.");
                return;
            }
            if (passord.Length == 0)
            {
                VisFeil("Skriv inn passordet til e-postkontoen.");
                return;
            }
            if (imap.Length == 0 || smtp.Length == 0)
            {
                ServerUtvider.IsExpanded = true;
                VisFeil("Fyll inn begge serverne under «Servere».");
                return;
            }
            if (!int.TryParse(ImapPortFelt.Text.Trim(), out int imapPort) || imapPort <= 0 || imapPort > 65535
                || !int.TryParse(SmtpPortFelt.Text.Trim(), out int smtpPort) || smtpPort <= 0 || smtpPort > 65535)
            {
                ServerUtvider.IsExpanded = true;
                VisFeil("Portene må være tall, vanligvis 993 for IMAP og 465 eller 587 for SMTP.");
                return;
            }

            string domene = Domene(adresse);
            string navn = NavnFelt.Text.Trim();
            var konto = new Account
            {
                DisplayName = navn.Length > 0 ? navn : adresse.Substring(0, adresse.IndexOf('@')),
                Label = LedigEtikett(domene, adresse),
                Email = adresse,
                Username = brukernavn.Length > 0 ? brukernavn : adresse,
                ImapHost = imap,
                ImapPort = imapPort,
                SmtpHost = smtp,
                SmtpPort = smtpPort,
                Kind = AccountKind.Imap,
                ColorIndex = Epost.NesteFarge(),
            };

            SettOpptatt(true);
            VisFeil(null);
            try
            {
                Epost.Hemmeligheter.Set(SecretKeys.Password(konto.Id), passord);
                await Epost.Tjeneste.TestConnectionAsync(konto);
                await Epost.Tjeneste.DisconnectAsync(konto.Id);
                Epost.Lagre(konto);
                Logg.Info("Konto lagt til (IMAP).");
                Nullstill();
                KontoLagtTil?.Invoke(this, konto);
            }
            catch (Exception feil)
            {
                await GlemAsync(konto.Id);
                if (feil is MailException epostfeil)
                {
                    Logg.Info("Legg til konto: " + epostfeil.Kind);
                    VisFeil(epostfeil.Message);
                }
                else
                {
                    Logg.Feil("Legg til konto", feil);
                    VisFeil("Kontoen kunne ikke legges til: " + feil.Message);
                }
            }
            finally
            {
                SettOpptatt(false);
            }
        }

        private static async Task GlemAsync(Guid id)
        {
            try
            {
                Epost.Hemmeligheter.Delete(SecretKeys.Password(id));
                await Epost.Tjeneste.DisconnectAsync(id);
            }
            catch (Exception feil)
            {
                Logg.Feil("Rydde etter konto som ikke ble lagt til", feil);
            }
        }

        /// <summary>Kort navn på kontoen i appen: domenet, eller hele adressen når domenet alt er brukt.</summary>
        private static string LedigEtikett(string domene, string adresse)
        {
            bool brukt = Epost.Alle.Any(k => string.Equals(k.Label, domene, StringComparison.OrdinalIgnoreCase));
            return brukt ? adresse : domene;
        }

        private void SettOpptatt(bool opptatt)
        {
            _opptatt = opptatt;
            LeggTilKnapp.IsEnabled = !opptatt;
            TilbakeKnapp.IsEnabled = !opptatt;
            Opptatt.IsActive = opptatt;
            Opptatt.Visibility = opptatt ? Visibility.Visible : Visibility.Collapsed;
            LeggTilTekst.Text = opptatt ? "Prøver innloggingen" : "Legg til";
        }

        private void VisFeil(string? tekst)
        {
            Feiltekst.Text = tekst ?? "";
            Feiltekst.Visibility = string.IsNullOrEmpty(tekst) ? Visibility.Collapsed : Visibility.Visible;
        }

        private void VisValgFeil(string? tekst)
        {
            ValgFeil.Text = tekst ?? "";
            ValgFeil.Visibility = string.IsNullOrEmpty(tekst) ? Visibility.Collapsed : Visibility.Visible;
        }

        // ---- Gmail (Logg inn med Google) ----

        private async void Gmail_Click(object sender, RoutedEventArgs e)
        {
            if (!Epost.Google.IsConfigured || _opptatt)
            {
                return;
            }
            Account? konto = await LoggInnMedGoogleAsync(null);
            if (konto != null)
            {
                Nullstill();
                KontoLagtTil?.Invoke(this, konto);
            }
        }

        /// <summary>
        /// «Logg inn med Google» i nettleseren. Finnes Gmail-kontoen fra før, fornyes innloggingen for den;
        /// ellers lages en ny konto. Gir kontoen, eller null når innloggingen ikke ble fullført (feilen vises).
        /// </summary>
        private async Task<Account?> LoggInnMedGoogleAsync(string? forslag)
        {
            _googleAvbryt?.Cancel();
            var avbryt = new CancellationTokenSource();
            _googleAvbryt = avbryt;
            _opptatt = true;
            VisValgFeil(null);
            VisSteg(GoogleVenter);
            try
            {
                GoogleSignInResult svar = await Epost.Google.SignInAsync(Epost.AapneINettleserAsync, forslag, avbryt.Token);
                Account? finnes = Epost.Alle.FirstOrDefault(k =>
                    k.Kind == AccountKind.Gmail && string.Equals(k.Email, svar.Email, StringComparison.OrdinalIgnoreCase));
                Account konto = finnes ?? (Account.ForGmail(svar.Email, svar.Email.Split('@')[0]) with
                {
                    ColorIndex = Epost.NesteFarge(),
                    Label = Epost.Alle.Any(k => k.Label == "Gmail") ? svar.Email : "Gmail",
                });
                Epost.Google.Remember(konto.Id, svar);
                if (finnes != null)
                {
                    await Epost.Tjeneste.DisconnectAsync(konto.Id);
                }
                Epost.Lagre(konto);
                Logg.Info("Gmail-konto lagt til eller logget inn på nytt.");
                return konto;
            }
            catch (OperationCanceledException)
            {
                VisSteg(Valg);
                return null;
            }
            catch (GoogleAuthException feil)
            {
                VisSteg(Valg);
                if (feil.Kind != GoogleAuthErrorKind.Cancelled || !avbryt.IsCancellationRequested)
                {
                    VisValgFeil(feil.Message);
                }
                Logg.Info("Google-innlogging: " + feil.Kind);
                return null;
            }
            catch (Exception feil)
            {
                VisSteg(Valg);
                Logg.Feil("Google-innlogging", feil);
                VisValgFeil("Google-innloggingen gikk ikke: " + feil.Message);
                return null;
            }
            finally
            {
                _opptatt = false;
                if (ReferenceEquals(_googleAvbryt, avbryt))
                {
                    _googleAvbryt = null;
                }
                avbryt.Dispose();
            }
        }

        private void AvbrytGoogle_Click(object sender, RoutedEventArgs e) => _googleAvbryt?.Cancel();
    }
}
