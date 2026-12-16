using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using Brev.Core;
using Microsoft.UI.Dispatching;

namespace Brev.Win.Services
{
    /// <summary>
    /// En melding til bobla nederst i hovedvinduet. <paramref name="Angre"/> gir knappen «Angre» (eller
    /// <paramref name="Knapp"/>), og bobla står i <paramref name="Sekunder"/> sekunder.
    /// </summary>
    public sealed record Varsel(string Tekst, Action? Angre = null, int Sekunder = 6, string? Knapp = null);

    /// <summary>
    /// Sending som i Spark og Gmail: Send lukker skrivevinduet med en gang, bobla «Sender · Angre» står i
    /// noen sekunder (Innstillinger → Generelt), og så sendes e-posten. Uten nett havner den i Utboks og
    /// prøves igjen hvert minutt. Andre feil åpner kladden igjen med feilen øverst.
    /// Alt her kjører på vindustråden.
    /// </summary>
    public static class Utsending
    {
        /// <summary>Står i stedet for teksten din når svaret bygges, og byttes ut etterpå (se <see cref="Bygg"/>).</summary>
        private const string Merke = "BREVEGENTEKST7F3A9C";

        private const string Skrift = "font-family: 'Segoe UI', -apple-system, Helvetica, Arial, sans-serif";

        private static readonly Dictionary<Guid, DispatcherQueueTimer> Venter = new Dictionary<Guid, DispatcherQueueTimer>();
        private static readonly HashSet<Guid> Sendes = new HashSet<Guid>();
        private static DispatcherQueue? _traad;
        private static DispatcherQueueTimer? _utboksKlokke;

        /// <summary>Meldinger til bobla i hovedvinduet.</summary>
        public static event Action<Varsel>? Varsle;

        /// <summary>Kladden skal åpnes i skrivevinduet igjen (Angre, eller sending som feilet).</summary>
        public static event Action<Kladd>? AapneKladd;

        /// <summary>Sending feilet av en annen grunn enn manglende nett (kladden er åpnet igjen).</summary>
        public static event Action<Kladd, Exception>? SendingFeilet;

        /// <summary>
        /// Starter Utboks-klokka. Det som var på vei ut da Brev ble avsluttet eller krasjet, legges i Utboks
        /// og sendes med en gang (du trykket jo Send).
        /// </summary>
        public static void Start(DispatcherQueue traad)
        {
            if (_traad != null)
            {
                return;
            }
            _traad = traad;
            _utboksKlokke = traad.CreateTimer();
            _utboksKlokke.Interval = TimeSpan.FromMinutes(1);
            _utboksKlokke.IsRepeating = true;
            _utboksKlokke.Tick += (_, _) => _ = ProvUtboksAsync();
            _utboksKlokke.Start();

            bool noe = false;
            foreach (Kladd k in KladdLager.Alle.Where(k => k.Status is KladdStatus.Venter or KladdStatus.Sender))
            {
                k.Status = KladdStatus.Utboks;
                KladdLager.Lagre(k, varsle: false);
                noe = true;
            }
            if (noe || KladdLager.Utboks.Count > 0)
            {
                _ = ProvUtboksAsync();
            }
        }

        /// <summary>Send er trykket: «Sender · Angre» i noen sekunder, så sendes e-posten.</summary>
        public static void Send(Kladd kladd)
        {
            if (Sendes.Contains(kladd.Id))
            {
                return; // Alt på vei ut
            }
            // Send trykket to ganger: den første klokka stoppes, ellers sendes e-posten to ganger
            // (og Angre stopper bare den siste)
            if (Venter.TryGetValue(kladd.Id, out DispatcherQueueTimer? gammel))
            {
                gammel.Stop();
                Venter.Remove(kladd.Id);
            }
            kladd.Status = KladdStatus.Venter;
            kladd.Apen = false;
            kladd.SendFeil = null;
            KladdLager.Lagre(kladd);

            int sekunder = Math.Clamp(Innstillinger.Felles.AngreSendingSekunder, 0, 60);
            if (_traad == null || sekunder == 0)
            {
                _ = SendNaaAsync(kladd);
                return;
            }

            DispatcherQueueTimer klokke = _traad.CreateTimer();
            klokke.Interval = TimeSpan.FromSeconds(sekunder);
            klokke.IsRepeating = false;
            klokke.Tick += (_, _) =>
            {
                klokke.Stop();
                Venter.Remove(kladd.Id);
                _ = SendNaaAsync(kladd);
            };
            Venter[kladd.Id] = klokke;
            klokke.Start();

            string emne = string.IsNullOrWhiteSpace(kladd.Emne) ? "" : " «" + kladd.Emne.Trim() + "»";
            Varsle?.Invoke(new Varsel("Sender" + emne, () => Angre(kladd), sekunder));
        }

        /// <summary>Angre i bobla: e-posten sendes ikke, og kladden åpnes igjen.</summary>
        public static void Angre(Kladd kladd)
        {
            if (Venter.TryGetValue(kladd.Id, out DispatcherQueueTimer? klokke))
            {
                klokke.Stop();
                Venter.Remove(kladd.Id);
            }
            else if (kladd.Status != KladdStatus.Utboks)
            {
                return; // Alt på vei – for sent å angre
            }
            kladd.Status = KladdStatus.Skriver;
            KladdLager.Lagre(kladd);
            AapneKladd?.Invoke(kladd);
        }

        /// <summary>Tar kladden ut av Utboks igjen (Fortsett å skrive), så den ikke sendes av seg selv.</summary>
        public static void TaUtAvUtboks(Kladd kladd)
        {
            if (Venter.TryGetValue(kladd.Id, out DispatcherQueueTimer? klokke))
            {
                klokke.Stop();
                Venter.Remove(kladd.Id);
            }
            if (kladd.Status != KladdStatus.Skriver && !Sendes.Contains(kladd.Id))
            {
                kladd.Status = KladdStatus.Skriver;
                KladdLager.Lagre(kladd);
            }
        }

        /// <summary>Er kladden på vei ut akkurat nå (kan ikke lenger åpnes for skriving)?</summary>
        public static bool SendesNaa(Kladd kladd) => Sendes.Contains(kladd.Id);

        /// <summary>Sender alt i Utboks (hvert minutt, og med «Send nå»).</summary>
        public static async Task ProvUtboksAsync()
        {
            foreach (Kladd k in KladdLager.Utboks.Where(k => k.Status == KladdStatus.Utboks).ToList())
            {
                // Lista ble laget før forrige sending: er denne sendt («Send nå»), forkastet eller tatt ut
                // av Utboks i mellomtiden, skal den ikke sendes (igjen)
                if (k.Status != KladdStatus.Utboks || KladdLager.Finn(k.Id) == null)
                {
                    continue;
                }
                await SendNaaAsync(k, stille: true);
            }
        }

        /// <summary>Sender kladden nå.</summary>
        /// <param name="stille">Fra Utboks-klokka: ingen ny boble når nettet fortsatt mangler.</param>
        public static async Task SendNaaAsync(Kladd kladd, bool stille = false)
        {
            // Sendt eller forkastet alt (f.eks. «Send nå» fra en meny som var åpen fra før)
            if (KladdLager.Finn(kladd.Id) == null || !Sendes.Add(kladd.Id))
            {
                return;
            }
            // «Send nå» mens «Sender · Angre» står: klokka skal ikke sende den én gang til
            if (Venter.TryGetValue(kladd.Id, out DispatcherQueueTimer? klokke))
            {
                klokke.Stop();
                Venter.Remove(kladd.Id);
            }
            KladdStatus foer = kladd.Status;
            try
            {
                Account? konto = Epost.Finn(kladd.KontoId);
                if (konto == null)
                {
                    kladd.Status = KladdStatus.Skriver;
                    kladd.SendFeil = "Kontoen e-posten skulle sendes fra, finnes ikke lenger i Brev. Velg en annen konto i Fra.";
                    KladdLager.Lagre(kladd);
                    AapneKladd?.Invoke(kladd);
                    return;
                }

                kladd.Status = KladdStatus.Sender;
                KladdLager.Lagre(kladd);

                OutgoingMessage melding = await ByggAsync(kladd, konto);
                SendOutcome svar = await Epost.Tjeneste.SendAsync(konto, melding);

                // Sendt: kladden trengs ikke lenger
                KladdLager.Slett(kladd);
                foreach (EmailAddress a in melding.To.Concat(melding.Cc).Concat(melding.Bcc))
                {
                    Adressebok.Legg(a.Name, a.Address, DateTimeOffset.Now);
                }
                SpillSendtLyd();
                if (!string.IsNullOrEmpty(svar.SentCopyWarning))
                {
                    Logg.Info("Sendt, men ikke lagret i Sendt.");
                    Varsle?.Invoke(new Varsel(svar.SentCopyWarning!, Sekunder: 12));
                }
                else
                {
                    Varsle?.Invoke(new Varsel(foer == KladdStatus.Utboks ? "Sendt fra Utboks" : "Sendt"));
                }

                if (kladd.ServerKladd != null)
                {
                    try
                    {
                        await Epost.Tjeneste.DeleteAsync(konto, kladd.ServerKladd);
                    }
                    catch (Exception feil)
                    {
                        Logg.Feil("Slette kladden på serveren etter sending", feil);
                    }
                }
            }
            catch (MailException feil) when (feil.Kind == MailErrorKind.Network)
            {
                Logg.Info("Sending uten nett – lagt i Utboks.");
                bool nyIUtboks = foer != KladdStatus.Utboks;
                kladd.Status = KladdStatus.Utboks;
                kladd.SendFeil = feil.Message;
                KladdLager.Lagre(kladd);
                if (nyIUtboks || !stille)
                {
                    Varsle?.Invoke(new Varsel("Ingen kontakt med e-postserveren. E-posten ligger i Utboks og sendes av seg selv når nettet er tilbake.", Sekunder: 12));
                }
            }
            catch (Exception feil)
            {
                if (feil is MailException epostfeil)
                {
                    Logg.Info("Sending feilet: " + epostfeil.Kind);
                }
                else
                {
                    Logg.Feil("Sende e-post", feil);
                }
                kladd.Status = KladdStatus.Skriver;
                kladd.SendFeil = feil is MailException ? feil.Message : "E-posten ble ikke sendt – " + feil.Message;
                KladdLager.Lagre(kladd);
                AapneKladd?.Invoke(kladd);
                SendingFeilet?.Invoke(kladd, feil);
            }
            finally
            {
                Sendes.Remove(kladd.Id);
            }
        }

        // =====================================================================
        // Bygge e-posten
        // =====================================================================

        /// <summary>
        /// Gjør kladden om til en e-post: teksten din som HTML (fet, kursiv, lister, lenker) og ren tekst,
        /// signaturen, sitatet under (når det ikke er fjernet), vedleggene og svar-hodene (In-Reply-To/References).
        /// </summary>
        public static async Task<OutgoingMessage> ByggAsync(Kladd kladd, Account konto)
        {
            var vedlegg = new List<OutgoingAttachment>();
            foreach (KladdVedlegg v in kladd.Vedlegg)
            {
                string sti = KladdLager.VedleggsSti(kladd, v);
                if (!File.Exists(sti))
                {
                    throw new MailException(MailErrorKind.InvalidMessage,
                        "Vedlegget «" + v.Navn + "» finnes ikke lenger på PC-en. Fjern det og legg det ved på nytt.", konto.Id);
                }
                vedlegg.Add(new OutgoingAttachment(v.Navn, v.Type, await File.ReadAllBytesAsync(sti)));
            }
            return Bygg(kladd, konto, vedlegg);
        }

        /// <summary>Selve oppbyggingen (uten fillesing).</summary>
        public static OutgoingMessage Bygg(Kladd kladd, Account konto, IReadOnlyList<OutgoingAttachment> vedlegg)
        {
            string tekst = (kladd.Tekst ?? "").Replace("\r\n", "\n").Replace('\r', '\n').TrimEnd();
            string html = string.IsNullOrWhiteSpace(kladd.Html) ? MessageComposer.TextToHtml(tekst) : kladd.Html;
            IEnumerable<string> egne = Epost.Alle.Select(k => k.Email).Where(e => !string.IsNullOrWhiteSpace(e));

            MessageBody? sitat = null;
            if (!kladd.SitatFjernet && kladd.Original != null
                && (!string.IsNullOrWhiteSpace(kladd.OriginalHtml) || !string.IsNullOrWhiteSpace(kladd.OriginalTekst)))
            {
                sitat = new MessageBody { Html = kladd.OriginalHtml, Text = kladd.OriginalTekst };
            }

            OutgoingMessage melding;
            if (kladd.Original != null && kladd.Type is KladdType.Svar or KladdType.SvarAlle)
            {
                melding = MessageComposer.CreateReply(konto, kladd.Original, sitat, kladd.Type == KladdType.SvarAlle, egne, Merke);
            }
            else if (kladd.Original != null && kladd.Type == KladdType.Videresend && sitat != null)
            {
                melding = MessageComposer.CreateForward(konto, kladd.Original, sitat, Merke);
            }
            else
            {
                melding = MessageComposer.CreateNew(konto);
            }

            string tekstdel = string.IsNullOrEmpty(melding.TextBody) || !melding.TextBody.Contains(Merke, StringComparison.Ordinal)
                ? tekst
                : melding.TextBody.Replace(Merke, tekst);
            string htmldel = !string.IsNullOrEmpty(melding.HtmlBody) && melding.HtmlBody!.Contains(Merke, StringComparison.Ordinal)
                ? melding.HtmlBody.Replace(Merke, html)
                : "<div style=\"" + Skrift + "\">" + html + "</div>";

            return melding with
            {
                From = new EmailAddress(konto.DisplayName, konto.Email),
                To = kladd.Til.ToList(),
                Cc = kladd.Kopi.ToList(),
                Bcc = kladd.Blindkopi.ToList(),
                Subject = kladd.Emne.Trim(),
                TextBody = tekstdel,
                HtmlBody = htmldel,
                Attachments = vedlegg,
            };
        }

        // =====================================================================
        // Lyd
        // =====================================================================

        private const uint SND_ASYNC = 0x0001;
        private const uint SND_NODEFAULT = 0x0002;
        private const uint SND_ALIAS = 0x00010000;

        [DllImport("winmm.dll", CharSet = CharSet.Unicode, SetLastError = false)]
        private static extern bool PlaySound(string? pszSound, IntPtr hmod, uint fdwSound);

        /// <summary>Windows' egen varsellyd når e-posten faktisk er sendt (som Brev på iPhone og Mac).</summary>
        private static void SpillSendtLyd()
        {
            try
            {
                PlaySound("Notification.Default", IntPtr.Zero, SND_ALIAS | SND_ASYNC | SND_NODEFAULT);
            }
            catch (Exception feil)
            {
                Logg.Feil("Lyd ved sending", feil);
            }
        }
    }
}
